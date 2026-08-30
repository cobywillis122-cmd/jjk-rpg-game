--!strict
--[[
    CombatMath (Shared)
    --------------------
    Pure damage/stat math so the SERVER (authoritative damage) and the CLIENT
    (displayed bars/predicted numbers) always agree. There is no game state here —
    just formulas driven by the Config modules.

    Owned by the gameplay scripter. GDD §3.2 (stats), §4.1 (CE), §4.2 (moves),
    §4.3 (Black Flash).
]]

local Stats = require(script.Parent.Parent.Config.Stats)
local CursedEnergy = require(script.Parent.Parent.Config.CursedEnergy)
local Techniques = require(script.Parent.Parent.Config.Techniques)

local BASE_HP = 100
local BASE_MAX_CE = 100

local MOVE_KINDS = {
    Light = true,
    Heavy = true,
    Counter = true,
} :: { [string]: boolean }
-- Skill moves are Technique-Power driven and ignore flat Physique melee bonus.
local function isMelee(moveId: string): boolean
    return if MOVE_KINDS[moveId] then true else false
end

-- Maximum health derived from the Physique stat.
function MaxHealth(stats: { Physique: number }): number
    local physique = stats.Physique or Stats.BASE.Physique
    local scaling = Stats.LEVEL_SCALING.Physique
    local points = math.max(0, physique - Stats.BASE.Physique)
    return BASE_HP + points * scaling.HPPerPoint
end

-- Maximum CE derived from the CursedEnergyCapacity stat.
function MaxCe(stats: { CursedEnergyCapacity: number }): number
    local cap = stats.CursedEnergyCapacity or Stats.BASE.CursedEnergyCapacity
    local scaling = Stats.LEVEL_SCALING.CursedEnergyCapacity
    local points = math.max(0, cap - Stats.BASE.CursedEnergyCapacity)
    return BASE_MAX_CE + points * scaling.MaxCEPerPoint
end

-- Crit chance from the Reflex stat (0..1).
function CritChance(stats: { Reflex: number }): number
    local reflex = stats.Reflex or Stats.BASE.Reflex
    local scaling = Stats.LEVEL_SCALING.Reflex
    local points = math.max(0, reflex - Stats.BASE.Reflex)
    return math.min(0.5, points * scaling.CritChancePerPoint)
end

-- Mastery stage for a technique given its curve {Acquire, Unlock, Master, Awaken}.
-- Returns the index 0..3 and the name.
function MasteryStage(mastery: number, curve: { number }): { Index: number, Name: string }
    local STAGE_NAMES = { "Acquire", "UnlockMoveset", "Master", "Awaken" }
    local index = 0
    for i, threshold in ipairs(curve or { 0 }) do
        if mastery >= threshold then
            index = i - 1
        end
    end
    return { Index = index, Name = STAGE_NAMES[index + 1] or "Acquire" }
end

-- Damage scale gained from the current mastery stage.
function MasteryDamageScale(mastery: number, curve: { number }): number
    local stage = MasteryStage(mastery, curve).Index
    local bonus = Techniques.MASTERY_BONUS
    if stage >= 3 and bonus.Awaken then
        return bonus.Awaken.DamageScale
    elseif stage >= 2 and bonus.Master then
        return bonus.Master.DamageScale
    elseif stage >= 1 and bonus.UnlockMoveset then
        return bonus.UnlockMoveset.DamageScale
    end
    return 0
end

-- Computes final damage for a move. Pure function (testable).
--   stats       - the player's Stats table
--   move        - raw move def from Techniques.CATALOG[..].Moves[moveId]
--   moveId      - "Light"|"Heavy"|"Skill1"|"Skill2"|"Counter"
--   mastery     - mastery points in the technique (drives scaling)
--   masteryCurve- the technique's MasteryCurve
--   comboMult   - current "Flowing Combo" multiplier (>=1)
--   isCrit      - rolled by the caller
--   isBlackFlash- landed within the tight window
function ComputeDamage(
    stats: {
        Physique: number,
        TechniquePower: number,
    },
    move: { BaseDamage: number },
    moveId: string,
    mastery: number,
    masteryCurve: { number },
    comboMult: number,
    isCrit: boolean,
    isBlackFlash: boolean
): number
    local base = move.BaseDamage or 0

    if isMelee(moveId) then
        -- Physique adds flat melee damage on top of the move's base.
        local physique = stats.Physique or Stats.BASE.Physique
        local points = math.max(0, physique - Stats.BASE.Physique)
        local meleePerPoint = Stats.LEVEL_SCALING.Physique.MeleeDamagePerPoint
        base += points * meleePerPoint
    else
        -- Technique moves scale hard with Technique Power instead.
        local tp = stats.TechniquePower or 1
        base += tp
    end

    -- Technique Power scales ALL moves (attribute of the technique's power).
    local tpMult = 1 + (stats.TechniquePower or 1) * Stats.LEVEL_SCALING.TechniquePower.DamageScalePerPoint

    -- Mastery of the specific technique adds a bonus.
    local masteryMult = 1 + MasteryDamageScale(mastery, masteryCurve)

    local damage = base * tpMult * masteryMult * comboMult

    if isCrit then
        damage *= 1.5
    end
    if isBlackFlash then
        damage *= CursedEnergy.BlackFlash.DamageMultiplier
    end

    return math.max(0, math.floor(damage + 0.5))
end

return {
    MaxHealth = MaxHealth,
    MaxCe = MaxCe,
    CritChance = CritChance,
    MasteryStage = MasteryStage,
    MasteryDamageScale = MasteryDamageScale,
    ComputeDamage = ComputeDamage,
}
