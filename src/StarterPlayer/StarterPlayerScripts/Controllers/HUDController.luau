--!strict
--[[
    HUDController (Client)
    ----------------------
    Drives the Basic HUD (MVP #7) that the UI/UX layer builds in StarterGui:
    Health bar, CE bar, Combo meter, Grade badge, and the Black Flash flash.

    PRESENTATION vs CONTROL:
     - The visual ScreenGui ("BasicHUD") is built in src/StarterGui (UI/CombatHUD).
     - This controller owns the LIVE DATA DRIVING: it looks the elements up by the
       same names/contract and pushes service signals into them.

    ELEMENT CONTRACT (must match UI/CombatHUD):
     BasicHUD/HealthBar/Fill      -> setFill(fraction)
     BasicHUD/CeBar/Fill          -> setFill(fraction)
     BasicHUD/ComboMeter          -> Text + TextColor3 (multiplier)
     BasicHUD/GradeLabel          -> Text (grade name)
     BasicHUD/BlackFlashFlash     -> shown briefly on Black Flash
    The technique tray is fully static (data-driven costs come from config) and
    built by the UI layer, so no live wiring is needed here.

    Wires to (gameplay scripter services):
     - CombatService.HealthChanged / CombatEvent / GetHealth
     - CursedEnergyService.CeChanged / GetCe
     - GradeService.GradeChanged / GetCurrentGrade
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local Controller = Knit.CreateController({
    Name = "HUDController",
})

local hpFill: Frame?
local ceFill: Frame?
local comboLabel: TextLabel?
local flashOverlay: Frame?
local gradeLabel: TextLabel?

-- Set a left-anchored width-fill to a 0..1 fraction (bar's "Fill" child).
local function setFill(fill: Frame?, fraction: number)
    if fill then
        fill.Size = UDim2.new(math.clamp(fraction, 0, 1), 0, 1, 0)
    end
end

-- Recursive descendant search (elements may be nested under decorative frames).
local function findDeep(parent: Instance, name: string): Instance?
    for _, child in ipairs(parent:GetChildren()) do
        if child.Name == name then
            return child
        end
    end
    for _, child in ipairs(parent:GetChildren()) do
        local found = findDeep(child, name)
        if found then
            return found
        end
    end
    return nil
end

-- Like WaitForChild but searches descendants, with a timeout.
local function waitDeep(parent: Instance, name: string, timeout: number): Instance?
    local elapsed = 0
    while elapsed < timeout do
        local found = findDeep(parent, name)
        if found then
            return found
        end
        task.wait(0.1)
        elapsed += 0.1
    end
    return nil
end

-- Resolve the BasicHUD elements built by src/StarterGui/UI/CombatHUD.
local function acquireElements(playerGui: PlayerGui)
    local hud = playerGui:WaitForChild("BasicHUD", 10)
    if not hud then
        warn("[HUDController] BasicHUD not found in PlayerGui; HUD not driven.")
        return false
    end
    local hp = waitDeep(hud, "HealthBar", 5)
    local ce = waitDeep(hud, "CeBar", 5)
    comboLabel = waitDeep(hud, "ComboMeter", 5)
    flashOverlay = waitDeep(hud, "BlackFlashFlash", 5)
    gradeLabel = waitDeep(hud, "GradeLabel", 5)

    if hp then
        hpFill = hp:FindFirstChild("Fill")
    end
    if ce then
        ceFill = ce:FindFirstChild("Fill")
    end
    return true
end

-- Connect all live service signals to the HUD elements.
local function wireServices()
    local CombatService = Knit.GetService("CombatService")

    CombatService.HealthChanged:Connect(function(current, max)
        if max and max > 0 then
            setFill(hpFill, current / max)
        end
    end)

    CombatService.CombatEvent:Connect(function(result: any)
        if comboLabel and result then
            local mult = result.ComboMultiplier or 1.0
            comboLabel.Text = "x" .. string.format("%.1f", mult)
            if result.BlackFlash then
                comboLabel.TextColor3 = Color3.new(1, 0.4, 0.6)
            elseif mult >= 2.5 then
                comboLabel.TextColor3 = Color3.fromRGB(255, 200, 70)
            else
                comboLabel.TextColor3 = Color3.fromRGB(234, 230, 255)
            end
        end
        if result and result.BlackFlash and flashOverlay then
            flashOverlay.BackgroundTransparency = 0.2
            task.delay(0.15, function()
                flashOverlay.BackgroundTransparency = 1
            end)
        end
    end)

    local CursedEnergyService = Knit.GetService("CursedEnergyService")
    CursedEnergyService.CeChanged:Connect(function(current, max)
        if max and max > 0 then
            setFill(ceFill, current / max)
        end
    end)

    local GradeService = Knit.GetService("GradeService")
    GradeService.GradeChanged:Connect(function(index, name)
        if gradeLabel then
            gradeLabel.Text = name
        end
    end)

    -- Seed initial values.
    CombatService:GetHealth():andThen(function(v)
        if v then
            setFill(hpFill, v[1] / v[2])
        end
    end):catch(function() end)

    CursedEnergyService:GetCe():andThen(function(v)
        if v then
            setFill(ceFill, v[1] / v[2])
        end
    end):catch(function() end)

    GradeService:GetCurrentGrade():andThen(function(idx)
        if gradeLabel then
            local Grades = require(ReplicatedStorage.Shared.Config.Grades)
            local name = Grades.BY_ID[Grades.ORDER[idx]] and Grades.BY_ID[Grades.ORDER[idx]].Name or "Grade 4"
            gradeLabel.Text = name
        end
    end):catch(function() end)
end

function Controller:KnitStart()
    local player = Players.LocalPlayer
    if not player then
        return
    end
    local playerGui = player:WaitForChild("PlayerGui")

    -- The UI layer (UIRoot.client in StarterGui) builds BasicHUD. Wait for it,
    -- then wire. Non-blocking so Knit start isn't held up.
    task.spawn(function()
        local ok = acquireElements(playerGui)
        if ok then
            wireServices()
            print("[HUDController] Ready (driving StarterGui HUD)")
        end
    end)
end

return Controller
