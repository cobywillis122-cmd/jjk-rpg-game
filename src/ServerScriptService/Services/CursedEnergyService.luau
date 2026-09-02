--!strict
--[[
    CursedEnergyService (Server)
    ---------------------------
    Owns CE state per player (GDD §4.1, MVP #6): ceiling, regen, "cursed flow"
    acceleration, and spend/gain. CE is the fuel for techniques, healing, domain.

    Gameplay wiring (gameplay scripter):
     - Ceiling is derived from the CursedEnergyCapacity stat (CombatMath.MaxCe).
     - Constant slow regen, accelerated by "cursed flow" after landing hits /
       dodging (AddFlow).
     - TrySpend / Gain are the single authoritative spend/gain paths.
     - Heal consumes a fraction of max CE to restore player HP (via CombatService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CursedEnergy = require(ReplicatedStorage.Shared.Config.CursedEnergy)
local CombatMath = require(ReplicatedStorage.Shared.Gameplay.CombatMath)

local Service = Knit.CreateService({
    Name = "CursedEnergyService",
    Client = {
        CeChanged = Knit.CreateSignal(),
        GetCe = nil,
        -- Heal(player) -> { success, healed }
        Heal = nil,
    }
})

local ceState = {} :: { [number]: { Current: number, Max: number, FlowUntil: number } }

function Service:KnitInit()
    self.PlayerDataService = Knit.GetService("PlayerDataService")
    self.CombatService = Knit.GetService("CombatService")
end

function Service:KnitStart()
    RunService.Heartbeat:Connect(function(dt)
        for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
            self:RegenPlayer(player, dt)
        end
    end)
    print("[CursedEnergyService] Ready")
end

function Service:GetState(player: Player)
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile then
        return nil
    end
    local state = ceState[player.UserId]
    if not state then
        state = { Current = profile.Ce.Current, Max = profile.Ce.Max, FlowUntil = 0 }
        ceState[player.UserId] = state
    end
    -- Keep ceiling synced with the Capacity stat (gameplay-scripter tie-in).
    state.Max = CombatMath.MaxCe(profile.Stats)
    state.Current = math.min(state.Current, state.Max)
    profile.Ce.Max = state.Max
    return state
end

function Service:RegenPlayer(player: Player, dt: number)
    local state = self:GetState(player)
    if not state then
        return
    end

    local regen = CursedEnergy.BaseRegen
    if os.clock() < state.FlowUntil then
        regen += CursedEnergy.FlowRegenPerHit
    end

    local before = state.Current
    state.Current = math.min(state.Max, state.Current + regen * dt)
    if state.Current ~= before then
        self.Client.CeChanged:Fire(player, state.Current, state.Max)
    end
end

-- Landing a hit / dodging starts "cursed flow" (accelerated regen for a window).
function Service:AddFlow(player: Player, kind: string?)
    local state = self:GetState(player)
    if not state then
        return
    end
    state.FlowUntil = os.clock() + CursedEnergy.FlowRegenWindow
    _ = kind
end

function Service:TrySpend(player: Player, amount: number): boolean
    local state = self:GetState(player)
    if not state then
        return false
    end
    if state.Current < amount then
        return false
    end
    state.Current -= amount
    self.Client.CeChanged:Fire(player, state.Current, state.Max)
    return true
end

function Service:Gain(player: Player, amount: number)
    local state = self:GetState(player)
    if state then
        state.Current = math.min(state.Max, state.Current + amount)
        self.Client.CeChanged:Fire(player, state.Current, state.Max)
    end
end

-- CE-fuelled healing. Consumes a fraction of max CE; restores player HP.
function Service:HealPlayer(player: Player): boolean
    local state = self:GetState(player)
    if not state then
        return false
    end
    local cost = math.floor(state.Max * CursedEnergy.HealCeCost)
    if state.Current < cost then
        return false
    end
    state.Current -= cost
    self.Client.CeChanged:Fire(player, state.Current, state.Max)

    if self.CombatService then
        local profile = self.PlayerDataService:GetProfile(player)
        local stats = profile and profile.Stats or {}
        local maxHp = CombatMath.MaxHealth(stats)
        self.CombatService:HealPlayer(player, cost * CursedEnergy.HealPerCeUnit, maxHp)
    end
    return true
end

function Service.Client:Heal(player): any
    return { success = self.Super:HealPlayer(player) }
end

function Service.Client:GetCe(player): any
    local state = self.Super:GetState(player)
    return if state then { state.Current, state.Max } else { 0, 0 }
end

print("[CursedEnergyService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.GetCe = Service.Client.GetCe
Service.Client.Heal = Service.Client.Heal

return Service
