--!strict
--[[
    CombatService (Server)
    -----------------------
    Owns the combat loop (GDD §4, MVP #2/#4/#6): move pipeline, damage
    application, "Flowing Combo" multiplier, BLACK FLASH timing, player HP, and
    the Counter/Parry window.

    Gameplay wiring (gameplay scripter):
     - ExecuteMove: authoritative pipeline — validate -> pay CE -> acquire target
       -> compute damage (CombatMath) -> land hit -> combo + CE flow + mastery.
     - Combo multiplier ("Flowing Combo", §4.2): +ComboStep per landed hit, capped
       at GameConfig.MaxComboMultiplier, decays after a combo timeout.
     - Black Flash (§4.3): a rhythm SKILL-SHOT. Requesting a move that lands on
       (just after) the PREVIOUS move's impact beat — within
       CursedEnergy.BlackFlash.TightWindow — triggers a Black Flash (huge damage +
       CE burst + camera hit-stop via CombatEvent). Server-authoritative, tunable,
       entirely skill-based, not purchasable.
     - Counter/Parry: using Counter opens a parry window that negates incoming
       damage and reflects it back.
     - Player HP is combat-owned here (derived from Physique).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CursedEnergy = require(ReplicatedStorage.Shared.Config.CursedEnergy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Stats = require(ReplicatedStorage.Shared.Config.Stats)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatMath = require(ReplicatedStorage.Shared.Gameplay.CombatMath)

local Service = Knit.CreateService({
    Name = "CombatService",
    Client = {
        RequestMove = nil,
        CombatEvent = Knit.CreateSignal(),
        GetComboInfo = nil,
        GetHealth = nil,
        HealthChanged = Knit.CreateSignal(),
        -- Parry(player) -> used by client to request a counter (alt path).
        RequestParry = nil,
    }
})

-- Per-kind move lockout (seconds) so inputs can't machine-gun.
local MOVE_LOCKOUT = {
    Light = 0.35,
    Heavy = 0.8,
    Skill1 = 1.0,
    Skill2 = 0.7,
    Counter = 0.5,
}

-- Seconds from a move's request until its IMPACT BEAT (the "perfect frame" a
-- Black Flash must be chained onto). Tuned so Light-at-max-spam lands right at
-- the edge of the Black Flash window, making it a real rhythm/timing skill-shot.
local IMPACT_DELAY = {
    Light = 0.25,
    Heavy = 0.6,
    Skill1 = 0.45,
    Skill2 = 0.32,
    Counter = 0.3,
}

-- Combo state per user.
local combo = {} :: { [number]: { Multiplier: number, LastHitAt: number, Count: number } }
-- The previous move's impact BEAT (server clock) per user — Black Flash target.
local impactBeat = {} :: { [number]: number }
-- Player health per user.
local health = {} :: { [number]: { Current: number, Max: number } }
-- Parry window per user (server clock until which damage is negated).
local parryUntil = {} :: { [number]: number }

function Service:KnitInit()
    self.CursedEnergyService = Knit.GetService("CursedEnergyService")
    self.CursedTechniqueService = Knit.GetService("CursedTechniqueService")
    self.HuntingService = Knit.GetService("HuntingService")
    self.PlayerDataService = Knit.GetService("PlayerDataService")
end

function Service:KnitStart()
    -- DIAGNOSTIC: confirm every dependency was wired up by KnitInit.
    print(string.format(
        "[CombatService] DIAG: CursedEnergyService=%s CursedTechniqueService=%s HuntingService=%s PlayerDataService=%s",
        tostring(self.CursedEnergyService),
        tostring(self.CursedTechniqueService),
        tostring(self.HuntingService),
        tostring(self.PlayerDataService)
    ))
    if not self.CursedEnergyService then
        warn("[CombatService] DIAG: CursedEnergyService is NIL — GetService failed / service not started")
    end
    if not self.CursedTechniqueService then
        warn("[CombatService] DIAG: CursedTechniqueService is NIL — GetService failed / service not started")
    end
    if not self.HuntingService then
        warn("[CombatService] DIAG: HuntingService is NIL — GetService failed / service not started")
    end
    if not self.PlayerDataService then
        warn("[CombatService] DIAG: PlayerDataService is NIL — GetService failed / service not started")
    end
    -- Combo decays after a period of no landed hits.
    RunService.Heartbeat:Connect(function()
        local now = os.clock()
        for userId, c in combo do
            if now - c.LastHitAt > 3.5 then
                -- decay combo toward 1
                c.Multiplier = math.max(1.0, c.Multiplier - 0.2)
                c.Count = if c.Multiplier <= 1.0 then 0 else c.Count
            end
        end
    end)
    print("[CombatService] Ready")
end

-- ---------------------------------------------------------------------------
-- Health
-- ---------------------------------------------------------------------------
function Service:GetHealthState(player: Player)
    local userId = player.UserId
    local profile = self.PlayerDataService:GetProfile(player)
    local profileStats = profile and profile.Stats or Stats.BASE
    local state = health[userId]
    if not state then
        state = { Current = CombatMath.MaxHealth(profileStats), Max = CombatMath.MaxHealth(profileStats) }
        health[userId] = state
    end
    state.Max = CombatMath.MaxHealth(profileStats)
    state.Current = math.min(state.Current, state.Max)
    return state
end

function Service:DamagePlayer(player: Player, amount: number)
    local now = os.clock()
    -- Parry window negates and reflects.
    if (parryUntil[player.UserId] or 0) > now then
        parryUntil[player.UserId] = 0
        self:GrantParryReward(player)
        return
    end
    local state = self:GetHealthState(player)
    state.Current = math.max(0, state.Current - amount)
    self.Client.HealthChanged:Fire(player, state.Current, state.Max)
    if state.Current <= 0 then
        -- Knocked out: reset HP (MVP respawn-on-spot).
        task.delay(3, function()
            local s = health[player.UserId]
            if s then
                s.Current = s.Max
                self.Client.HealthChanged:Fire(player, s.Current, s.Max)
                local char = player.Character
                if char and char:FindFirstChild("HumanoidRootPart") then
                    char.HumanoidRootPart.CFrame = CFrame.new(char.HumanoidRootPart.Position + Vector3.new(0, 3, 0))
                end
            end
        end)
    end
end

function Service:HealPlayer(player: Player, amount: number, maxHp: number)
    local state = self:GetHealthState(player)
    state.Max = maxHp
    state.Current = math.min(state.Max, state.Current + amount)
    self.Client.HealthChanged:Fire(player, state.Current, state.Max)
end

function Service:GrantParryReward(player: Player)
    -- Successful parry: CE burst + counter damage on the nearest spirit.
    local victim = self.HuntingService and self.HuntingService:GetNearestSpirit(player, 25)
    if victim and self.HuntingService then
        self.HuntingService:ApplySpiritDamage(player, victim, 15)
    end
    if self.CursedEnergyService then
        self.CursedEnergyService:Gain(player, 20)
        self.CursedEnergyService:AddFlow(player)
    end
    local info = self:GetCombo(player)
    self.Client.CombatEvent:Fire(player, {
        MoveId = "Counter", DamageDealt = 15, CeSpent = 0, BlackFlash = false,
        HitLanded = true, ComboMultiplier = info.Multiplier, IsCrit = false, Counter = true,
    })
end

-- Reward for killing a spirit (hunting-loop feel driver).
function Service:RewardKill(player: Player, tier: number)
    local gain = 10 + tier * 8
    if self.CursedEnergyService then
        self.CursedEnergyService:Gain(player, gain)
        self.CursedEnergyService:AddFlow(player)
    end
    local profile = self.PlayerDataService:GetProfile(player)
    if profile then
        -- small technique mastery from hunting.
        for tech in profile.OwnedTechniques do
            self.CursedTechniqueService:AddMastery(player, tech, 2)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Combo
-- ---------------------------------------------------------------------------
function Service:GetCombo(player: Player)
    local c = combo[player.UserId]
    if not c then
        c = { Multiplier = 1.0, LastHitAt = 0, Count = 0 }
        combo[player.UserId] = c
    end
    return c
end

-- Returns true when a move request lands on (just after) the previous move's
-- IMPACT BEAT — the ultra-tight Black Flash skill-shot window (~0.1s, §4.3).
-- The player must chain inputs to the rhythm of their own attack's impact frame.
function Service:IsBlackFlashWindow(impactDelta: number): boolean
    if not (CursedEnergy.BlackFlash.Enabled and GameConfig.EnableBlackFlash) then
        return false
    end
    return impactDelta > 0 and impactDelta <= CursedEnergy.BlackFlash.TightWindow
end

-- ---------------------------------------------------------------------------
-- Move pipeline
-- ---------------------------------------------------------------------------
function Service:ExecuteMove(player: Player, moveId: string): Types.MoveResult
    local result: Types.MoveResult = {
        MoveId = moveId,
        DamageDealt = 0,
        CeSpent = 0,
        BlackFlash = false,
        HitLanded = false,
        ComboMultiplier = 1.0,
        IsCrit = false,
    }

    -- DIAGNOSTIC: wrap the entire pipeline in pcall so any unexpected nil
    -- dereference / error is caught and printed instead of silently absorbed by
    -- Knit's RemoteFunction handler. On error we surface the traceback and return
    -- an empty result rather than throwing away the request.
    local ok, err = pcall(function()
        local profile = self.PlayerDataService and self.PlayerDataService:GetProfile(player)
        if not profile then
            print(string.format("[CombatService] ExecuteMove FAIL: profile nil for userId=%d (moveId=%s)", player.UserId, moveId))
            return
        end

        -- Which technique does the player have active? MVP: the starting one.
        local techId = "Curse_Fist"
        if not self.CursedTechniqueService then
            print("[CombatService] ExecuteMove FAIL: CursedTechniqueService is NIL (KnitInit did not wire it)")
            return
        end
        local technique = self.CursedTechniqueService:GetTechniqueMoves(techId)
        if not technique then
            print(string.format("[CombatService] ExecuteMove FAIL: technique nil for techId=%s (userId=%d, moveId=%s)", techId, player.UserId, moveId))
            return
        end
        local moves = technique.Moves
        local move = moves and moves[moveId]
        if not move then
            print(string.format("[CombatService] ExecuteMove FAIL: move nil for moveId=%s under techId=%s (userId=%d)", moveId, techId, player.UserId))
            return
        end

        -- Move lockout (rate limiter) + Black Flash timing, evaluated together.
        local lockout = MOVE_LOCKOUT[moveId] or 0.4
        local now = os.clock()
        local c = self:GetCombo(player)

        -- Black Flash skill-shot: this move request landing right on the PREVIOUS
        -- move's impact beat (< TightWindow after it) triggers a Black Flash.
        local deltaFromBeat = now - (impactBeat[player.UserId] or 0)
        local isBlackFlash = self:IsBlackFlashWindow(deltaFromBeat)
        result.BlackFlash = isBlackFlash
        -- Advance the beat to THIS move's impact frame (used by the next request).
        impactBeat[player.UserId] = now + (IMPACT_DELAY[moveId] or 0.3)

        if now - c.LastHitAt < lockout and c.Count > 0 then
            print(string.format("[CombatService] ExecuteMove LOCKED OUT: userId=%d moveId=%s (elapsed=%.2fs < lockout=%.2fs, count=%d)", player.UserId, moveId, now - c.LastHitAt, lockout, c.Count))
            return
        end

        -- Pay CE cost server-side (authoritative).
        if not self.CursedEnergyService then
            print("[CombatService] ExecuteMove FAIL: CursedEnergyService is NIL (KnitInit did not wire it)")
            return
        end
        if not self.CursedEnergyService:TrySpend(player, move.CeCost) then
            print(string.format("[CombatService] ExecuteMove FAIL: TrySpend returned false (userId=%d, moveId=%s, ceCost=%s)", player.UserId, moveId, tostring(move.CeCost)))
            return
        end

        result.CeSpent = move.CeCost

        -- Counter opens a parry window instead of dealing direct damage.
        if moveId == "Counter" then
            parryUntil[player.UserId] = now + 0.6
            result.HitLanded = true
            self.Client.CombatEvent:Fire(player, result)
            print(string.format("[CombatService] ExecuteMove OK (Counter): userId=%d", player.UserId))
            return
        end

        -- Acquire a target spirit (HuntingService). Whiff if none in range/in front.
        local target = self.HuntingService:GetNearestSpirit(player, 22)
        if not target then
            -- Still count as a swing (CE spent) but no damage.
            result.ComboMultiplier = c.Multiplier
            self.Client.CombatEvent:Fire(player, result)
            print(string.format("[CombatService] ExecuteMove OK (whiff no target): userId=%d moveId=%s (CE spent=%s)", player.UserId, moveId, tostring(result.CeSpent)))
            return
        end

        -- Mastery scaling.
        local mastery = profile.Mastery[techId] or 0
        local masteryCurve = technique.MasteryCurve or { 0 }

        -- Award mastery on a landed hit.
        self.CursedTechniqueService:AddMastery(player, techId, if isBlackFlash then 4 else 2)

        -- Crit roll from Reflex.
        local isCrit = math.random() < CombatMath.CritChance(profile.Stats)
        result.IsCrit = isCrit

        -- Advance combo multiplier before damage (chaining builds "Flowing Combo").
        if c.Count == 0 then
            c.Multiplier = 1.0
        end
        c.Count += 1
        c.Multiplier = math.min(GameConfig.MaxComboMultiplier, c.Multiplier + 0.1)
        c.LastHitAt = now
        result.ComboMultiplier = c.Multiplier

        -- Compute final damage.
        local damage = CombatMath.ComputeDamage(
            profile.Stats, move, moveId,
            mastery, masteryCurve, c.Multiplier, isCrit, isBlackFlash
        )
        result.DamageDealt = damage

        -- Land the hit on the spirit (server authority).
        if self.HuntingService then
            self.HuntingService:ApplySpiritDamage(player, target, damage)
        end
        result.HitLanded = true

        -- Black Flash bonus: instant CE burst + accelerated flow. Normal hits also
        -- feed cursed flow (rewards active, aggressive play — GDD §4.1).
        if isBlackFlash then
            self.CursedEnergyService:Gain(player, CursedEnergy.BlackFlash.CeBurst)
        end
        self.CursedEnergyService:AddFlow(player)

        self.Client.CombatEvent:Fire(player, result)
        print(string.format("[CombatService] ExecuteMove OK: userId=%d moveId=%s dmg=%s hitLanded=%s bf=%s", player.UserId, moveId, tostring(damage), tostring(result.HitLanded), tostring(isBlackFlash)))
    end)

    if not ok then
        warn(string.format("[CombatService] ExecuteMove ERROR (userId=%d, moveId=%s): %s\n%s", player.UserId, moveId, tostring(err), debug.traceback()))
    end

    return result
end

function Service:RequestParryServer(player: Player): { any }
    local result = self:ExecuteMove(player, "Counter")
    return result
end

-- ---------------------------------------------------------------------------
-- Client-facing
-- ---------------------------------------------------------------------------
function Service.Client:RequestMove(player, moveId: string): any
    print(string.format("[CombatService] RequestMove called by userId=%d with moveId=%s", player and player.UserId or -1, tostring(moveId)))
    return self.Super:ExecuteMove(player, moveId)
end

function Service.Client:RequestParry(player): any
    return self.Super:RequestParryServer(player)
end

function Service.Client:GetComboInfo(player): any
    local c = self.Super:GetCombo(player)
    return { multiplier = c.Multiplier, count = c.Count }
end

function Service.Client:GetHealth(player): any
    local s = self.Super:GetHealthState(player)
    return if s then { s.Current, s.Max } else { 100, 100 }
end

print("[CombatService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.RequestMove = Service.Client.RequestMove
Service.Client.GetComboInfo = Service.Client.GetComboInfo
Service.Client.GetHealth = Service.Client.GetHealth
Service.Client.RequestParry = Service.Client.RequestParry

return Service
