--!strict
--[[
    CursedTechniqueService (Server)
    -----------------------------
    Owns Cursed Technique acquisition + mastery (GDD §5, MVP #2).

    Gameplay wiring (gameplay scripter):
     - Grants the starting technique on awaken (Curse_Fist).
     - AddMastery grows a technique's mastery and emits MasteryChanged when the
       stage advances (Acquire -> UnlockMoveset -> Master -> Awaken).
     - Authoritative moveset data comes from Shared.Config.Techniques.
     - AddMasteryPoints (client) lets players spend banked technique points to
       accelerate mastery (GDD §3.3) — a spent point = +1 mastery chunk.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Techniques = require(ReplicatedStorage.Shared.Config.Techniques)
local CombatMath = require(ReplicatedStorage.Shared.Gameplay.CombatMath)

local Service = Knit.CreateService({
    Name = "CursedTechniqueService",
    Client = {
        GrantStartingTechnique = nil,
        GetOwnedTechniques = nil,
        -- GetMastery(player, techniqueId) -> { mastery, stageIndex, stageName }
        GetMastery = nil,
        -- AddMasteryPoints(player, techniqueId, points) -> { success, ... }
        AddMasteryPoints = nil,
        -- Fired to player when their mastery level changes.
        MasteryChanged = Knit.CreateSignal(),
    }
})

function Service:KnitInit()
    self.PlayerDataService = Knit.GetService("PlayerDataService")
end

function Service:KnitStart()
    print("[CursedTechniqueService] Ready")
end

-- Grants the MVP starting technique.
function Service:GrantStartingServer(player: Player): { any }
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile then
        return { success = false, reason = "ProfileNotFound" }
    end
    local techId = "Curse_Fist"
    if profile.OwnedTechniques[techId] then
        return { success = false, reason = "AlreadyOwned" }
    end
    profile.OwnedTechniques[techId] = true
    profile.Mastery[techId] = 0
    return { success = true, techniqueId = techId }
end

function Service.Client:GrantStartingTechnique(player): any
    return self.Super:GrantStartingServer(player)
end

-- Returns { mastery, stageIndex, stageName } for an owned technique.
function Service:GetMasteryInfo(player: Player, techniqueId: string): { any }?
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile or not profile.OwnedTechniques[techniqueId] then
        return nil
    end
    local tech = Techniques.CATALOG[techniqueId]
    local mastery = profile.Mastery[techniqueId] or 0
    local stage = CombatMath.MasteryStage(mastery, tech and tech.MasteryCurve or { 0 })
    return {
        mastery = mastery,
        stageIndex = stage.Index,
        stageName = stage.Name,
        curve = tech and tech.MasteryCurve or { 0 },
    }
end

-- Adds mastery to a technique the player owns; fires on stage advance.
function Service:AddMastery(player: Player, techniqueId: string, amount: number)
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile or not profile.OwnedTechniques[techniqueId] then
        return
    end
    local before = CombatMath.MasteryStage(profile.Mastery[techniqueId] or 0, Techniques.CATALOG[techniqueId].MasteryCurve).Index
    profile.Mastery[techniqueId] = (profile.Mastery[techniqueId] or 0) + amount
    local after = CombatMath.MasteryStage(profile.Mastery[techniqueId], Techniques.CATALOG[techniqueId].MasteryCurve).Index
    self.Client.MasteryChanged:Fire(player, self:GetMasteryInfo(player, techniqueId))
    if after > before then
        -- Stage-up: mastery bonus already flows into damage via CombatMath.
        print(`[CursedTechniqueService] {player.Name} advanced {techniqueId} to stage {after}`)
        self.Client.MasteryChanged:Fire(player, self:GetMasteryInfo(player, techniqueId))
    end
end

-- Spend banked technique points to advance mastery (earned, not paid — GDD §5).
function Service:AddMasteryPointsServer(player: Player, techniqueId: string, points: number): { any }
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile or not profile.OwnedTechniques[techniqueId] then
        return { success = false, reason = "NotOwned" }
    end
    points = math.floor(points or 1)
    if points < 1 or profile.TechniquePoints < points then
        return { success = false, reason = "NotEnoughPoints" }
    end
    profile.TechniquePoints -= points
    self:AddMastery(player, techniqueId, points)
    return { success = true, techniquePointsLeft = profile.TechniquePoints, info = self:GetMasteryInfo(player, techniqueId) }
end

function Service.Client:AddMasteryPoints(player, techniqueId: string, points: number): any
    return self.Super:AddMasteryPointsServer(player, techniqueId, points)
end

-- Returns the authoritative moveset for a technique.
function Service:GetTechniqueMoves(techniqueId: string)
    return Techniques.CATALOG[techniqueId]
end

function Service.Client:GetMastery(player, techniqueId: string): any
    return self.Super:GetMasteryInfo(player, techniqueId) or { mastery = 0, stageIndex = 0, stageName = "Acquire" }
end

function Service.Client:GetOwnedTechniques(player): any
    local profile = self.Super.PlayerDataService:GetProfile(player)
    return (profile and profile.OwnedTechniques) or {}
end

print("[CursedTechniqueService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.GrantStartingTechnique = Service.Client.GrantStartingTechnique
Service.Client.GetOwnedTechniques = Service.Client.GetOwnedTechniques
Service.Client.GetMastery = Service.Client.GetMastery
Service.Client.AddMasteryPoints = Service.Client.AddMasteryPoints

return Service
