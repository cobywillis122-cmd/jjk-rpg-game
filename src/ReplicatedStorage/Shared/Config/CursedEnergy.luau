--!strict
--[[
	CursedEnergy - the CE system & Black Flash (GDD §4.1, §4.3, MVP #6).

	CE is the core resource: fuel for techniques/heal/domain. Regen is slow &
	constant, but landing hits and dodging ("cursed flow") accelerates it.

	Black Flash: landing a hit within an ultra-tight window (~0.1s of impact
	frame) triggers a massive damage spike + CE burst. Skill-based, not
	purchasable. THE feel hero.
]]

local CursedEnergy = {
	-- Baseline regen per second (CE/s).
	BaseRegen = 4.0,

	-- Bonus CE regen from landing hits / dodging ("cursed flow").
	FlowRegenPerHit = 2.0,
	FlowRegenPerDodge = 1.5,
	FlowRegenWindow = 3.0, -- seconds the flow bonus persists

	-- Cost to heal with CE (fraction of current max).
	HealCeCost = 0.15,
	HealPerCeUnit = 1.0,  -- HP restored per CE unit spent (tune)

	-- Black Flash (GDD §4.3).
	BlackFlash = {
		Enabled = true,
		TightWindow = 0.1,          -- seconds, impact-frame timing window
		DamageMultiplier = 5.0,     -- massive spike
		CeBurst = 60.0,             -- instant CE refund
		ScreenFractureDuration = 0.4,
	},
}

return CursedEnergy
