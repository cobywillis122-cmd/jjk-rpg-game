--!strict
--[[
    Types - shared type definitions used across services, controllers, and data
    serialization. Kept in one place so server & client agree on shapes.
]]

export type PlayerProfile = {
    Stats: {
        Physique: number,
        CursedEnergyCapacity: number,
        TechniquePower: number,
        Reflex: number,
    },
    StatPoints: number,
    TechniquePoints: number,
    OwnedTechniques: { [string]: boolean },
    Mastery: { [string]: number },
    GradeIndex: number,
    Training: {
        SessionsUsedToday: number,
        LastResetDay: string,
    },
    Ce: {
        Current: number,
        Max: number,
    },
}

export type CombatContext = {
    Player: Player,
    CurrentCe: number,
    MaxCe: number,
    ComboMultiplier: number,
    BlackFlashReady: boolean,
}

export type MoveResult = {
    MoveId: string,
    DamageDealt: number,
    CeSpent: number,
    BlackFlash: boolean,
    HitLanded: boolean,
    ComboMultiplier: number,
    IsCrit: boolean,
}

return { typeOf = "CursedDomain.Types" }
