--!strict
--[[
    PlayerDataService (Server)
    -------------------------
    Owns the per-player profile lifecycle and persistence (DataStore).

    Gameplay wiring (gameplay scripter):
     - DefaultProfile seeds StatPoints + derived CE stat.
     - Loading deep-merges saved data over defaults (forward-compatible).
     - SpendStatPoint is the single client-visible path to allocate unspent
       stat points into the four core stats (GDD §3.2, rescindable builds).
     - MaxCe is derived from the CursedEnergyCapacity stat via CombatMath.

    All data shapes live in Shared.Types.PlayerProfile.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Types = require(ReplicatedStorage.Shared.Types)
local Stats = require(ReplicatedStorage.Shared.Config.Stats)
local Grades = require(ReplicatedStorage.Shared.Config.Grades)
local CombatMath = require(ReplicatedStorage.Shared.Gameplay.CombatMath)

local Service = Knit.CreateService({
    Name = "PlayerDataService",
    Client = {
        -- SpendStatPoint(player, statName) -> { success, statName, newValue, statPointsLeft }
        SpendStatPoint = nil,
        -- GetProfileSummary(player) -> { stats, statPoints, techniquePoints, gradeIndex }
        GetProfileSummary = nil,
    }
})

-- Live in-memory profiles keyed by userId.
local profiles = {} :: { [number]: Types.PlayerProfile }

local STORE_NAME = "PlayerData_v1"
-- Wrap DataStore setup in pcall: in Studio without API access (or any other
-- DataStore failure) this must NOT crash the module — we fall back to an
-- in-memory-only profile store so the game still boots and plays.
local dataStore: DataStore? = nil
local dsOk, storeOrErr = pcall(function()
    return DataStoreService:GetDataStore(STORE_NAME)
end)
if dsOk then
    dataStore = storeOrErr
    print("[PlayerDataService] DataStore connected")
else
    warn(`[PlayerDataService] DataStore unavailable: {tostring(storeOrErr)} — running in-memory only (no persistence)`)
end

function Service:KnitInit()
    Players.PlayerRemoving:Connect(function(player)
        self:SavePlayer(player)
    end)
end

function Service:KnitStart()
    for _, player in ipairs(Players:GetPlayers()) do
        self:LoadPlayer(player)
    end
    Players.PlayerAdded:Connect(function(player)
        self:LoadPlayer(player)
    end)
    print("[PlayerDataService] Ready")
end

local function defaultProfile(): Types.PlayerProfile
    return {
        Stats = {
            Physique = Stats.BASE.Physique,
            CursedEnergyCapacity = Stats.BASE.CursedEnergyCapacity,
            TechniquePower = Stats.BASE.TechniquePower,
            Reflex = Stats.BASE.Reflex,
        },
        StatPoints = 0,
        TechniquePoints = 0,
        OwnedTechniques = {},
        Mastery = {},
        GradeIndex = Grades.START_INDEX,
        Training = {
            SessionsUsedToday = 0,
            LastResetDay = os.date("%Y-%m-%d"),
        },
        Ce = {
            Current = CombatMath.MaxCe(Stats.BASE),
            Max = CombatMath.MaxCe(Stats.BASE),
        },
    }
end

-- Recompute the CE ceiling from the live (possibly just-allocated) stat.
function Service:RefreshCeFromStats(player: Player)
    local profile = self:GetProfile(player)
    if not profile then
        return
    end
    local max = CombatMath.MaxCe(profile.Stats)
    profile.Ce.Max = max
    profile.Ce.Current = math.min(profile.Ce.Current, max)
end

-- Safe deep-merge of saved data over defaults (forward compatibility).
local function deepMerge(default: any, saved: any): any
    if type(saved) ~= "table" or type(default) ~= "table" then
        return if saved == nil then default else saved
    end
    local out = {}
    for k, v in default do
        out[k] = deepMerge(v, saved[k])
    end
    for k, v in saved do
        if out[k] == nil then
            out[k] = v
        end
    end
    return out
end

-- Returns the live profile table for a player (nil until loaded).
function Service:GetProfile(player: Player): Types.PlayerProfile?
    return profiles[player.UserId]
end

function Service:LoadPlayer(player: Player)
    local key = tostring(player.UserId)
    local success, data = false, nil
    if dataStore then
        success, data = pcall(function()
            return dataStore:GetAsync(key)
        end)
    end

    if success and data then
        profiles[player.UserId] = deepMerge(defaultProfile(), data) :: Types.PlayerProfile
    else
        warn(`[PlayerDataService] No/invalid data for {player.Name}, using default`)
        profiles[player.UserId] = defaultProfile()
    end
    return profiles[player.UserId]
end

function Service:SavePlayer(player: Player)
    local profile = profiles[player.UserId]
    if not profile then
        return
    end
    -- In-memory-only mode: nothing to persist, keep the profile cached.
    if not dataStore then
        return
    end
    local key = tostring(player.UserId)
    local ok = pcall(function()
        dataStore:SetAsync(key, profile)
    end)
    if ok then
        profiles[player.UserId] = nil
    else
        warn(`[PlayerDataService] Save failed for {player.Name}; data kept in memory`)
    end
end

-- Server-side allocation (client calls through the RemoteFunction).
function Service:SpendStatPointServer(player: Player, statName: string): { any }
    local profile = self:GetProfile(player)
    if not profile then
        return { success = false, reason = "ProfileNotFound" }
    end
    if Stats.ORDER ~= {} and not table.find(Stats.ORDER, statName) then
        return { success = false, reason = "InvalidStat", statName = statName }
    end
    if profile.StatPoints <= 0 then
        return { success = false, reason = "NoStatPoints" }
    end

    profile.StatPoints -= 1
    profile.Stats[statName] = (profile.Stats[statName] or 0) + 1

    -- If capacity rose, reflect it immediately.
    if statName == "CursedEnergyCapacity" then
        self:RefreshCeFromStats(player)
    end

    return {
        success = true,
        statName = statName,
        newValue = profile.Stats[statName],
        statPointsLeft = profile.StatPoints,
    }
end

function Service.Client:SpendStatPoint(player, statName: string): any
    return self.Super:SpendStatPointServer(player, statName)
end

function Service.Client:GetProfileSummary(player): any
    local profile = self.Super:GetProfile(player)
    if not profile then
        return nil
    end
    return {
        stats = profile.Stats,
        statPoints = profile.StatPoints,
        techniquePoints = profile.TechniquePoints,
        gradeIndex = profile.GradeIndex,
    }
end

print("[PlayerDataService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.SpendStatPoint = Service.Client.SpendStatPoint
Service.Client.GetProfileSummary = Service.Client.GetProfileSummary

return Service
