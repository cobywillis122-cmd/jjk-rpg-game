--!strict
--[[
	Stats - the four core stat definitions (GDD §3.2).
	Everything here is read-only data the scripter drives. Rescindable builds;
	points earned from training + rank-ups.
]]

local Stats = {
	-- Order used for iteration / serialization. Keep stable.
	ORDER = { "Physique", "CursedEnergyCapacity", "TechniquePower", "Reflex" } :: { string },

	-- Per-level multipliers/flat values applied when a point is spent.
	LEVEL_SCALING = {
		Physique = { HPPerPoint = 10, MeleeDamagePerPoint = 1, KnockbackResistPerPoint = 0.01 },
		CursedEnergyCapacity = { MaxCEPerPoint = 25, RegenPerPoint = 0.5 },
		TechniquePower = { DamageScalePerPoint = 0.02 },
		Reflex = { DodgeSpeedPerPoint = 0.02, CastSpeedPerPoint = 0.02, CritChancePerPoint = 0.005 },
	},

	-- Initial values at Grade 4 spawn.
	BASE = {
		Physique = 10,
		CursedEnergyCapacity = 10,
		TechniquePower = 1,
		Reflex = 5,
	},

	-- Respec cost to redistribute spent points (per point of the "rewrite"
	-- item — GDD §3.2: no permanent mis-builds).
	RespecCurrencyCost = 50,
}

return Stats
