--!strict
--[[
	Grades - the rank ladder & promotion gates (GDD §3.1).

	MVP ships the Grade 4 -> Grade 3 climb with ONE promotion trial. Higher
	grades are defined here as data so the ladder can extend without code change.
]]

local Grades = {
	ORDER = { "Grade4", "Grade3", "Grade2", "Grade1", "SemiSpecial", "Special" } :: { string },

	BY_ID = {
		Grade4 = {
			Name = "Grade 4",        -- novice, tutorial
			UnlockFlavor = "You awaken as a sorcerer.",
			Gate = "Tutorial + first Cursed Technique", -- MVP: granted at spawn
			TrialId = nil,
		},
		Grade3 = {
			Name = "Grade 3",        -- field sorcerer
			UnlockFlavor = "Proven against a mid cursed spirit.",
			Gate = "Promotion trial vs. a mid cursed spirit",
			TrialId = "TrialGrade3", -- MVP scope: the one promotion trial
		},
		Grade2 = {
			Name = "Grade 2",        -- seasoned
			UnlockFlavor = "Seasoned by combat.",
			Gate = "Trial + technique rank milestone",
			TrialId = "TrialGrade2",
		},
		Grade1 = {
			Name = "Grade 1",        -- elite
			UnlockFlavor = "Elite among sorcerers.",
			Gate = "Trial + boss kill requirement",
			TrialId = "TrialGrade1",
		},
		SemiSpecial = {
			Name = "Semi-Special Grade",
			UnlockFlavor = "Nearly apex.",
			Gate = "Trial + ranked PvP placement",
			TrialId = "TrialSemiSpecial",
		},
		Special = {
			Name = "Special Grade",
			UnlockFlavor = "The apex. The endgame begins.",
			Gate = "Special Grade Ascension Trial (hard)",
			TrialId = "TrialSpecial",
		},
	},

	-- Index of the MVP start grade within ORDER.
	START_INDEX = 1, -- Grade4
}

return Grades
