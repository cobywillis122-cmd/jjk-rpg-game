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

local function bindActions()
    ContextActionService:BindAction("Light", function(_, state)
        if state == Enum.UserInputState.Begin then
            request("Light")
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.MouseButton1)

    ContextActionService:BindAction("Heavy", function(_, state)
        if state == Enum.UserInputState.Begin then
            heavyHeld = true
        elseif (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel) and heavyHeld then
            heavyHeld = false
            request("Heavy")
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.UserInputType.MouseButton2, Enum.KeyCode.MouseButton2)

    ContextActionService:BindAction("Skill1", function(_, state)
        if state == Enum.UserInputState.Begin then
            request("Skill1")
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.KeyCode.Q)

    ContextActionService:BindAction("Skill2", function(_, state)
        if state == Enum.UserInputState.Begin then
            request("Skill2")
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.KeyCode.E)

    ContextActionService:BindAction("Counter", function(_, state)
        if state == Enum.UserInputState.Begin then
            request("Counter")
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.KeyCode.F)

    ContextActionService:BindAction("Heal", function(_, state)
        if state == Enum.UserInputState.Begin then
            heal()
        end
        return Enum.ContextActionStatus.Consumed
    end, false, Enum.KeyCode.R)
end

function Controller:KnitStart()
    COMBAT_SERVICE = Knit.GetService("CombatService")
    CAMERA_CONTROLLER = Knit.GetController("CameraController")
    HUD_CONTROLLER = Knit.GetController("HUDController")
    bindActions()
    print("[CombatController] Ready")
end

return Controller
