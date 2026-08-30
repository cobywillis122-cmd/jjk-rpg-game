--!strict
--[[
	Training - the bounded daily training station (GDD §2.2, §3.2, MVP #3).

	Proves the TIME-RESPECTING loop: limited daily training -> stat + technique
	points. No infinite grind, no cooldown torture. Cap is per-player per-day
	and resets (implementation detail owned by TrainingService).
]]

local Training = {
	-- Daily session cap per player. After this many training sessions the
	-- station stops granting points until reset.
	MaxSessionsPerDay = 4,

	-- Rewards per completed session.
	StatPointsPerSession = 1,
	TechniquePointsPerSession = 3,

	-- Seconds for one full training interaction (a filler while real
	-- trainer gameplay is implemented by the scripter).
	SessionDuration = 45,

	-- Currency / resource requirements (stub).
	LocationName = "TrainingStation",
}

return Training
