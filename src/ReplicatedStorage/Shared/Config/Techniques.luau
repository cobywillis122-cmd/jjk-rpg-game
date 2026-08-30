--!strict
--[[
	Techniques - Cursed Technique definitions & the mastery track (GDD §5).

	MVP scope: ONE full technique with a complete moveset (light/heavy/skills/
	counter) to prove combat feel (§4.2). This module defines the DATA CONTRACT
	the moveset service consumes; the scripter fills in real move balancing.

	Mastery arc per technique: Acquire -> Unlock base moveset -> Master -> Awaken.
	No power gacha (GDD §7): techniques are earned, never rolled.
]]

local Techniques = {
	-- All techniques defined for the MVP prototype stub.
	CATALOG = {
		-- The MVP flagship technique (a "cursed strike" lineage root).
		["Curse_Fist"] = {
			Id = "Curse_Fist",
			DisplayName = "Cursed Fist",
			Lineage = "Strike",
			MasteryCurve = { 0, 100, 250, 500 }, -- [Acquire, UnlockMoveset, Master, Awaken]
			Moves = {
				Light = { Name = "Cursed Strike", CeCost = 5, BaseDamage = 8 },
				Heavy = { Name = "Cursed Burst", CeCost = 15, BaseDamage = 20 },
				Skill1 = { Name = "Void Shard", CeCost = 25, BaseDamage = 30 },
				Skill2 = { Name = "Surge Lunge", CeCost = 20, BaseDamage = 12 },
				Counter = { Name = "Parry", CeCost = 10, BaseDamage = 0 },
			},
		},
	},

	-- Mastery bonuses applied at each stage (stub).
	MASTERY_BONUS = {
		UnlockMoveset = { DamageScale = 0.05 },
		Master = { DamageScale = 0.12, RegenBonus = 1.0 },
		Awaken = { DamageScale = 0.25, AuraColor = Color3.fromRGB(150, 90, 255) },
	},
}

return Techniques
