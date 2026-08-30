--!strict
--[[
    CursedDomain - GameConfig

    Single source of truth for high-level tuning constants and shared instance
    locations used across both server and client.

    This is ARCHITECTURE SCAFFOLDING only. The gameplay scripter owns the actual
    tuning values; edit freely as mechanics land. Values below are directional
    defaults drawn from the GDD (§2, §3, §4) — tune with real playtests.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Stats = {
    Physique: number,               -- HP, melee damage, knockback resist
    CursedEnergyCapacity: number,   -- max CE & CE regen (fuel for techniques)
    TechniquePower: number,         -- damage/heal scaling of Cursed Techniques
    Reflex: number,                 -- dodge speed, casting speed, crit chance
}

local GameConfig = {
    -- Location helpers ----------------------------------------------------
    Packages = ReplicatedStorage:WaitForChild("Packages"),
    Shared = ReplicatedStorage:WaitForChild("Shared"),

    -- Core loop timing (per session rhythm, GDD §2.2) ----------------------
    DefaultPlayerSpawn = CFrame.new(0, 50, 0),
    RespawnTime = 5,

    -- Combo / CE gates (GDD §4.2) ------------------------------------------
    MaxComboMultiplier = 5.0,

    -- Feature toggles (flip these off to disable a system while WIP) -------
    EnableTraining = true,
    EnableHunting = true,
    EnableGrades = true,
    EnableBlackFlash = true,
}

return GameConfig
