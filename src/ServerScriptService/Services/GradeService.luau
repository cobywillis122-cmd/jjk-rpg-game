--!strict
--[[
    GradeService (Server)
    ---------------------
    Owns the grade ladder (GDD §3.1) and promotion trials (MVP #5).

    Gameplay wiring (gameplay scripter):
     - RequestPromotion(player): for Grade 4 -> Grade 3, spawns the trial
       (a "Grim" mid cursed spirit via HuntingService:SpawnTrialSpirit). When the
       spirit is defeated, its onDefeated callback calls Promote.
     - Promote applies the next grade + a stat-point reward, then fires
       GradeChanged to all clients.
     - Higher grades are data-defined (extend seamlessly, no code change).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Grades = require(ReplicatedStorage.Shared.Config.Grades)

local Service = Knit.CreateService({
    Name = "GradeService",
    Client = {
        GetCurrentGrade = nil,
        RequestPromotion = nil,
        GradeChanged = Knit.CreateSignal(),
    }
})

-- Trial in-flight per user (prevents stacking duplicates).
local trials = {} :: { [number]: any }

function Service:KnitInit()
    self.PlayerDataService = Knit.GetService("PlayerDataService")
    self.HuntingService = Knit.GetService("HuntingService")
end

function Service:KnitStart()
    print("[GradeService] Ready")
end

-- Server-authoritative promotion. Called by trial completion.
function Service:Promote(player: Player)
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile then
        return false, "ProfileNotFound"
    end

    local nextIndex = profile.GradeIndex + 1
    local nextId = Grades.ORDER[nextIndex]
    if not nextId then
        return false, "MaxGrade"
    end

    profile.GradeIndex = nextIndex
    local grade = Grades.BY_ID[nextId]

    -- Grade reward: +2 stat points and a title/aura hook (feel driver).
    profile.StatPoints = (profile.StatPoints or 0) + 2

    trials[player.UserId] = nil
    self.Client.GradeChanged:FireAll(nextIndex, grade.Name)
    return true, grade.Name
end

-- Client-facing: request to attempt the promotion trial for the current grade.
function Service:RequestPromotionServer(player: Player): { any }
    local profile = self.PlayerDataService:GetProfile(player)
    if not profile then
        return { success = false, reason = "ProfileNotFound" }
    end

    local current = Grades.BY_ID[Grades.ORDER[profile.GradeIndex]]
    local trialId = current and current.TrialId
    if not trialId then
        return { success = false, reason = "NoTrialAtGrade" }
    end

    if trials[player.UserId] then
        return { success = false, reason = "TrialInProgress" }
    end

    -- MVP: Grade 4 -> 3 = fight a mid "Grim" cursed spirit.
    local spirit = self.HuntingService:SpawnTrialSpirit(player, "Grim", function()
        local ok, gradeName = self:Promote(player)
        if ok then
            print(`[GradeService] {player.Name} promoted to {gradeName}`)
        end
    end)

    trials[player.UserId] = spirit
    return { success = true, trialId = trialId, targetType = "Grim" }
end

function Service.Client:RequestPromotion(player): any
    return self.Super:RequestPromotionServer(player)
end

function Service.Client:GetCurrentGrade(player): number
    local profile = self.Super.PlayerDataService:GetProfile(player)
    return if profile then profile.GradeIndex else Grades.START_INDEX
end

print("[GradeService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.GetCurrentGrade = Service.Client.GetCurrentGrade
Service.Client.RequestPromotion = Service.Client.RequestPromotion

return Service
