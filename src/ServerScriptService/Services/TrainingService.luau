--!strict
--[[
	TrainingService (Server)
	-------------------------
	Owns the bounded daily training station (GDD §2.2, §3.2, MVP #3).

	Gameplay wiring (gameplay scripter):
	 - Bounded: a per-day cap (Training.MaxSessionsPerDay) that auto-resets.
	 - Each completed session grants BOTH a stat point (allocate via
	   PlayerDataService:SpendStatPoint) and technique points (spend via
	   CursedTechniqueService:AddMasteryPoints).
	 - Proves the TIME-RESPECTING loop: limited daily training -> stat +
	   technique points with no grind walls or cooldown torture.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Training = require(ReplicatedStorage.Shared.Config.Training)

local Service = Knit.CreateService({
	Name = "TrainingService",
	Client = {
		GetSessionsRemaining = nil,
		CompleteTrainingSession = nil,
		TrainingUpdated = Knit.CreateSignal(),
	}
})

function Service:KnitInit()
	self.PlayerDataService = Knit.GetService("PlayerDataService")
end

function Service:KnitStart()
	print("[TrainingService] Ready")
end

function Service:EnsureDailyReset(player: Player)
	local profile = self.PlayerDataService:GetProfile(player)
	if not profile then
		return
	end
	local today = os.date("%Y-%m-%d")
	if profile.Training.LastResetDay ~= today then
		profile.Training.SessionsUsedToday = 0
		profile.Training.LastResetDay = today
	end
end

function Service:GetSessionsRemaining(player: Player)
	local profile = self.PlayerDataService:GetProfile(player)
	if not profile then
		return 0
	end
	self:EnsureDailyReset(player)
	return math.max(0, Training.MaxSessionsPerDay - profile.Training.SessionsUsedToday)
end

function Service:CompleteSessionServer(player: Player): { any }
	local profile = self.PlayerDataService:GetProfile(player)
	if not profile then
		return { success = false, reason = "ProfileNotFound" }
	end

	self:EnsureDailyReset(player)
	if profile.Training.SessionsUsedToday >= Training.MaxSessionsPerDay then
		return { success = false, reason = "DailyCapReached" }
	end

	profile.Training.SessionsUsedToday += 1
	profile.TechniquePoints += Training.TechniquePointsPerSession
	profile.StatPoints += Training.StatPointsPerSession

	local remaining = self:GetSessionsRemaining(player)
	self.Client.TrainingUpdated:Fire(player, remaining)

	return {
		success = true,
		remaining = remaining,
		rewards = {
			StatPoints = Training.StatPointsPerSession,
			TechniquePoints = Training.TechniquePointsPerSession,
		},
	}
end

function Service.Client:CompleteTrainingSession(player): any
	return self.Super:CompleteSessionServer(player)
end

function Service.Client:GetSessionsRemaining(player): number
	local profile = self.Super.PlayerDataService:GetProfile(player)
	if not profile then
		return 0
	end
	self.Super:EnsureDailyReset(player)
	return math.max(0, Training.MaxSessionsPerDay - profile.Training.SessionsUsedToday)
end

print("[TrainingService] Loaded")

-- Knit 1.7 Client remote methods (set after Service methods defined)
Service.Client.GetSessionsRemaining = Service.Client.GetSessionsRemaining
Service.Client.CompleteTrainingSession = Service.Client.CompleteTrainingSession

return Service
