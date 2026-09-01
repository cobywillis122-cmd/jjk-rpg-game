--!strict
--[[
    CombatController (Client)
    --------------------------
    Maps raw user input to the technique moveset (GDD §4.2) and funnels moves to
    CombatService:RequestMove (server-authoritative). It also drives the camera
    hit-stop/shake on heavy/Black Flash impacts via CameraController.
    Bindings (MVP, keyboard+mouse):
     - Left Click            -> Light (Cursed Strike)
     - Right Click (hold)    -> Heavy charge, release to swing (Cursed Burst)
     - Q                     -> Skill1 (Void Shard)
     - E                     -> Skill2 (Surge Lunge)
     - F                     -> Counter / Parry
     - R                     -> Heal (CE-fuelled, via CursedEnergyService)
    Client never decides damage/costs — every move routes to the server.
]]
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Knit = require(game:GetService("ReplicatedStorage").Packages.Knit)
local Controller = Knit.CreateController({
    Name = "CombatController",
})
local player = Players.LocalPlayer
local mouse = player and player:GetMouse()
local COMBAT_SERVICE
local HUD_CONTROLLER
local CAMERA_CONTROLLER
-- Heavy charge: while held, we mark intent; release swings. (Server computes
-- the real damage; client only decides WHEN to request the move.)
local heavyHeld = false
local function request(moveId: string)
    if not COMBAT_SERVICE then
        warn(`[CombatController] request skipped: CombatService not resolved yet`)
        return
    end
    COMBAT_SERVICE:RequestMove(moveId):catch(function(err)
        warn(`[CombatController] RequestMove failed: {tostring(err)}`)
    end)
end
local function heal()
    local CursedEnergyService = Knit.GetService("CursedEnergyService")
    CursedEnergyService:Heal():catch(function(err)
        warn(`[CombatController] Heal failed: {tostring(err)}`)
    end)
end
-- Binds ONE action defensively. A single bad bind must never take down the rest
-- of the action bindings. (Root cause found: the old bindActions passed
-- Enum.KeyCode.MouseButton1/2 — which DO NOT EXIST in Enum.KeyCode (mouse
-- buttons are Enum.UserInputType, not KeyCode) — so they were nil and made
-- BindAction throw, aborting bindActions() BEFORE any binding existed. Every
-- combat key — LMB/RMB/Q/E/F/R — was dead as a result.)
local function bind(name: string, createTouch: boolean, ...inputs: any)
    local function handler(_, state)
        if state == Enum.UserInputState.Begin then
            if name == "Light" then
                request("Light")
            elseif name == "Heavy" then
                heavyHeld = true
            elseif name == "Skill1" then
                request("Skill1")
            elseif name == "Skill2" then
                request("Skill2")
            elseif name == "Counter" then
                request("Counter")
            elseif name == "Heal" then
                heal()
            end
        elseif (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel)
            and name == "Heavy" and heavyHeld then
            heavyHeld = false
            request("Heavy")
        end
        return Enum.ContextActionStatus.Consumed
    end
    local ok, err = pcall(function()
        ContextActionService:BindAction(name, handler, createTouch, ...inputs)
    end)
    print(`[CombatController] bind {name} -> {if ok then "OK" else "FAIL: " .. tostring(err)}`)
end

local function bindActions()
    -- LMB/RMB are UserInputType values. Passing only the correct types here.
    bind("Light", false, Enum.UserInputType.MouseButton1)
    bind("Heavy", false, Enum.UserInputType.MouseButton2)
    bind("Skill1", false, Enum.KeyCode.Q)
    bind("Skill2", false, Enum.KeyCode.E)
    bind("Counter", false, Enum.KeyCode.F)
    bind("Heal", false, Enum.KeyCode.R)
end

function Controller:KnitStart()
    print("[CombatController] KnitStart firing")
    local ok, err = pcall(function()
        COMBAT_SERVICE = Knit.GetService("CombatService")
        CAMERA_CONTROLLER = Knit.GetController("CameraController")
        HUD_CONTROLLER = Knit.GetController("HUDController")
        bindActions()
        print("[CombatController] Ready — combat bindings registered")
    end)
    if not ok then
        warn(`[CombatController] KnitStart errored: {tostring(err)}`)
    end
end
return Controller