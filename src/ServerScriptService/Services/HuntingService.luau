--!strict
--[[
    HuntingService (Server)
    ------------------------
    Owns cursed-spirit hunting zones, spirit spawning, NPC AI, and the boss
    fight (GDD §4.5, §6, MVP #4).

    Gameplay wiring (gameplay scripter):
     - SPIRIT_TYPES registry with readable telegraphed tells (fair PvE, §4.5).
     - SpawnZone(player, zoneId) loads a zone and starts spawning spirits.
     - Runtime-generated spirit models (Parts) — we do NOT touch environment
       art; spirits are created under a runtime "CursedSpirits" folder.
     - Spirit AI: chase -> telegraph (bright flash + pause) -> attack on a
       cooldown. Boss has a phase change below 50% HP.
     - ApplySpiritDamage lets CombatService land hits; defeat fires ZoneUpdated
       and (for trials) invokes the onDefeated callback owned by GradeService.
     - SpawnTrialSpirit is the promotion-trial hook GradeService builds on.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Knit = require(ReplicatedStorage.Packages.Knit)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Service = Knit.CreateService({
    Name = "HuntingService",
    Client = {
        SpawnZone = nil,
        ZoneUpdated = Knit.CreateSignal(),
        -- GetZoneState(player) -> { spiritCount, bossActive, cleared }
        GetZoneState = nil,
    }
})

-- Registry of MVP spirit types (2-3 normal + 1 boss). Tells are the telegraph.
local SPIRIT_TYPES = {
    { Id = "Shade",  Tier = 1, MaxHp = 50,  Damage = 6,  AttackCooldown = 2.5, Color = Color3.fromRGB(90, 40, 120),
      Size = Vector3.new(1.5, 2, 1.5) },
    { Id = "Wraith", Tier = 1, MaxHp = 65,  Damage = 8,  AttackCooldown = 2.8, Color = Color3.fromRGB(70, 60, 160),
      Size = Vector3.new(1.8, 2.2, 1.8) },
    { Id = "Grim",   Tier = 2, MaxHp = 110, Damage = 12, AttackCooldown = 3.0, Color = Color3.fromRGB(50, 110, 90),
      Size = Vector3.new(2, 2.4, 2) },
    { Id = "MiniBoss", Tier = 3, MaxHp = 400, Damage = 20, AttackCooldown = 3.2,
      Color = Color3.fromRGB(150, 60, 200), Size = Vector3.new(2.6, 3, 2.6), IsBoss = true },
}

-- Heal/tell colors for telegraphs.
local TELL_COLOR = Color3.fromRGB(255, 255, 255)
local PHASE_COLOR = Color3.fromRGB(255, 80, 80)

-- liveSpirits[model] = { model, def, hp, maxHp, zoneOwner, onDefeated?, phase, nextAttackAt, lastPos }
local liveSpirits = {} :: { [Model]: any }
-- zone[userId] = { center, spirits = {}, cleared, bossUp }
local zones = {} :: { [number]: any }

function Service:KnitInit()
    self.PlayerDataService = Knit.GetService("PlayerDataService")
    self.CombatService = Knit.GetService("CombatService")
    self.GradeService = Knit.GetService("GradeService")
end

function Service:KnitStart()
    -- Run one AI tick per heartbeat (server-authoritative NPC behavior).
    RunService.Heartbeat:Connect(function(dt)
        self:TickSpirits(dt)
    end)
    print("[HuntingService] Ready")
end

function Service:GetSpiritTypes(): any
    return SPIRIT_TYPES
end

-- ---------------------------------------------------------------------------
-- Spirit model construction (runtime art only; environment art untouched).
-- ---------------------------------------------------------------------------
local function buildSpiritModel(def: any, position: Vector3): Model
    local model = Instance.new("Model")
    model.Name = "Spirit_" .. def.Id

    local base = Instance.new("Part")
    base.Name = "Base"
    base.Shape = Enum.PartType.Block
    base.Size = def.Size
    base.Position = position
    base.Anchored = false
    base.CanCollide = true
    base.Material = Enum.Material.Neon
    base.BrickColor = BrickColor.new(def.Color)
    base.Parent = model

    local aura = Instance.new("Part")
    aura.Name = "Aura"
    aura.Shape = Enum.PartType.Ball
    aura.Size = def.Size * 1.4
    aura.Transparency = 0.4
    aura.Anchored = false
    aura.CanCollide = false
    aura.Material = Enum.Material.ForceField
    aura.Color = def.Color
    aura.Parent = model

    model.PrimaryPart = base

    -- Technical-artist telegraph hooks (client VFX reads these replicated attrs).
    model:SetAttribute("SpiritId", def.Id)
    model:SetAttribute("SpiritTier", def.Tier)
    model:SetAttribute("SpiritColor", def.Color)
    model:SetAttribute("Telegraph", false)
    model:SetAttribute("TelegraphColor", def.Color)
    return model
end

-- ---------------------------------------------------------------------------
-- Spawning / lifecycle
-- ---------------------------------------------------------------------------
function Service:CreateSpirit(def: any, position: Vector3, zoneOwner: Player?, onDefeated: ((spirit: any) -> ())?)
    local model = buildSpiritModel(def, position)
    local folder = Workspace:FindFirstChild("CursedSpirits")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "CursedSpirits"
        folder.Parent = Workspace
    end
    model.Parent = folder

    local spirit = {
        Model = model,
        Def = def,
        Hp = def.MaxHp,
        MaxHp = def.MaxHp,
        ZoneOwner = zoneOwner,
        OnDefeated = onDefeated,
        Phase = if def.IsBoss then 1 else 0,
        NextAttackAt = 0,
    }
    liveSpirits[model] = spirit
    return spirit
end

function Service:SpawnZoneServer(player: Player, zoneId: string): { any }
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile then
        return { success = false, reason = "ProfileNotFound" }
    end

    local char = player.Character
    local center = if char and char:FindFirstChild("HumanoidRootPart") then char.HumanoidRootPart.Position else Vector3.new(0, 0, 0)

    local zone = {
        Center = center,
        Spirits = {},
        Cleared = false,
        BossUp = false,
        Count = 0,
    }

    -- Spawn 3 normal spirits around the center.
    local placements = {
        Vector3.new(center.X + 12, center.Y, center.Z + 12),
        Vector3.new(center.X - 14, center.Y, center.Z + 10),
        Vector3.new(center.X + 14, center.Y, center.Z - 12),
    }
    local typeIds = { "Shade", "Wraith", "Grim" }
    local spiritDefFor = {}
    for _, t in SPIRIT_TYPES do
        spiritDefFor[t.Id] = t
    end
    for i, pos in ipairs(placements) do
        local def = spiritDefFor[typeIds[i]] or SPIRIT_TYPES[1]
        local spirit = self:CreateSpirit(def, pos, player)
        table.insert(zone.Spirits, spirit)
        zone.Count += 1
    end

    zones[player.UserId] = zone
    self.Client.ZoneUpdated:Fire(player, zoneId, zone.Count)
    return { success = true, zoneId = zoneId, spiritCount = zone.Count }
end

function Service.Client:SpawnZone(player, zoneId: string): any
    return self.Super:SpawnZoneServer(player, zoneId)
end

-- Hook used by GradeService for the promotion trial (defeat -> Promote).
function Service:SpawnTrialSpirit(player: Player, typeId: string, onDefeated: ((spirit: any) -> ())?)
    local def = nil
    for _, t in SPIRIT_TYPES do
        if t.Id == typeId then
            def = t
        end
    end
    def = def or SPIRIT_TYPES[3]
    local char = player.Character
    local pos = if char and char:FindFirstChild("HumanoidRootPart") then char.HumanoidRootPart.Position + Vector3.new(6, 0, 6)
        else Vector3.new(0, 5, 0)
    local spirit = self:CreateSpirit(def, pos, player, onDefeated)
    return spirit
end

-- CombatService calls this to land damage on a spirit.
function Service:ApplySpiritDamage(player: Player, model: Model, amount: number): { any }
    local spirit = liveSpirits[model]
    if not spirit or spirit.Hp <= 0 then
        return { defeated = false, hp = 0 }
    end
    spirit.Hp = math.max(0, spirit.Hp - amount)
    spirit.Model:SetAttribute("Hp", spirit.Hp)

    -- Boss phase change: below half HP it enrages (phase 2) — readable tell.
    if spirit.Def.IsBoss and spirit.Phase == 1 and spirit.Hp <= spirit.MaxHp * 0.5 then
        spirit.Phase = 2
        self:FlashSpirit(spirit, PHASE_COLOR, 1.0)
    end

    if spirit.Hp <= 0 then
        return self:DefeatSpirit(player, spirit)
    end
    return { defeated = false, hp = spirit.Hp }
end

function Service:DefeatSpirit(player: Player, spirit: any): { any }
    spirit.Hp = 0
    liveSpirits[spirit.Model] = nil

    -- CE + technique mastery reward on kill (feel/loop tie-in).
    local def = spirit.Def
    if self.CombatService then
        self.CombatService:RewardKill(player, def.Tier)
    end

    local defeated = false
    if spirit.OnDefeated then
        spirit.OnDefeated(spirit)
        defeated = true
    end

    spirit.Model:Destroy()

    local zone = zones[player.UserId]
    if zone then
        local idx = nil
        for i, s in ipairs(zone.Spirits) do
            if s == spirit then
                idx = i
            end
        end
        if idx then
            table.remove(zone.Spirits, idx)
            zone.Count -= 1
        end

        -- Boss spawns once the first wave is cleared (MVP: after 2 kills).
        if not zone.BossUp and not zone.Cleared and zone.Count <= 1 then
            zone.Cleared = true
            zone.BossUp = true
            local boss = self:CreateSpirit(SPIRIT_TYPES[4], zone.Center + Vector3.new(0, 2, 10), player)
            table.insert(zone.Spirits, boss)
            zone.Count += 1
            self.Client.ZoneUpdated:Fire(player, "HuntingZone", zone.Count)
        end
    end

    self.Client.ZoneUpdated:Fire(player, "SpiritDefeated", 1)
    return { defeated = true, rewardTier = def.Tier }
end

-- Give the player combat CE + mastery flow on a kill (handled by CombatService:
--RewardKill; kept here as documentation of the hunting reward contract).

-- Flash a spirit to its tell/phase color (idle restores target color).
-- Also broadcasts a replicated "Telegraph" attribute so client VFX can drive a
-- readable glow tell (GDD §4.5 / §8.5) without duplicating server logic.
function Service:FlashSpirit(spirit: any, color: Color3, duration: number)
    local base = spirit.Model.PrimaryPart
    if base then
        base.Color = color
        spirit.Model:SetAttribute("Telegraph", true)
        spirit.Model:SetAttribute("TelegraphColor", color)
        task.delay(duration or 0.5, function()
            if base.Parent then
                base.Color = spirit.Def.Color
                spirit.Model:SetAttribute("Telegraph", false)
            end
        end)
    end
end

-- ---------------------------------------------------------------------------
-- AI tick
-- ---------------------------------------------------------------------------
function Service:TickSpirits(dt: number)
    for model, spirit in liveSpirits do
        local def = spirit.Def
        local part = model.PrimaryPart
        if not part or not part.Parent then
            liveSpirits[model] = nil
            continue
        end

        -- Find the nearest live player as the prey.
        local prey, preyDist = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            local char = p.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp then
                local d = (hrp.Position - part.Position).Magnitude
                if d < preyDist then
                    preyDist = d
                    prey = hrp
                end
            end
        end

        if prey then
            local dir = (prey.Position - part.Position)
            local flat = Vector3.new(dir.X, 0, dir.Z)
            if flat.Magnitude > 0.01 then
                part.CFrame = CFrame.lookAt(part.Position, part.Position + flat)
            end

            local now = os.clock()
            if preyDist < 22 and now >= spirit.NextAttackAt then
                -- Telegraph (readable tell), then strike.
                self:FlashSpirit(spirit, TELL_COLOR, 0.5)
                spirit.NextAttackAt = now + def.AttackCooldown

                task.delay(0.5, function()
                    local p = part.Parent
                    if not p then
                        return
                    end
                    local owner = spirit.ZoneOwner
                    if self.CombatService and owner then
                        local dmg = def.Damage
                        if spirit.Phase == 2 then
                            dmg = dmg * 1.5 -- enraged boss
                        end
                        self.CombatService:DamagePlayer(owner, dmg)
                    end
                end)
            elseif preyDist > 30 then
                -- drift back toward zone center if it wanders, else approach prey.
                local owner = spirit.ZoneOwner
                local zone = owner and zones[owner.UserId]
                if zone then
                    part.CFrame = CFrame.lookAt(part.Position, zone.Center)
                end
            end
        end
    end
end

function Service.Client:GetZoneState(player): any
    local zone = zones[player.UserId]
    if not zone then
        return { spiritCount = 0, bossActive = false, cleared = false }
    end
    return { spiritCount = zone.Count, bossActive = zone.BossUp, cleared = zone.Cleared and zone.Count == 0 }
end

-- CombatService asks for the nearest alive spirit to a player within range.
function Service:GetNearestSpirit(player: Player, range: number)
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end
    local best, bestDist = nil, range
    for model, spirit in liveSpirits do
        local part = model.PrimaryPart
        if part and spirit.Hp > 0 and spirit.ZoneOwner == player then
            local d = (part.Position - hrp.Position).Magnitude
            local forward = hrp.CFrame.LookVector
            local toTarget = (part.Position - hrp.Position)
            -- Must be in front of the player (FOV check ~90deg) to be hittable.
            local inFront = toTarget.Unit:Dot(forward) > 0.1
            if inFront and d < bestDist then
                bestDist = d
                best = model
            end
        end
    end
    return best
end

print("[HuntingService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.SpawnZone = Service.Client.SpawnZone
Service.Client.GetZoneState = Service.Client.GetZoneState

return Service
