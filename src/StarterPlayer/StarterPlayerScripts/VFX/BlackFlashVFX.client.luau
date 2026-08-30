--!strict
--[[
    BlackFlashVFX — THE feel hero (GDD §8.3, §4.3). Fires on CombatEvent with
    BlackFlash=true. Composes:
      - Screen fracture: jagged crack lines radiating from the impact point
        (Drawing API, cheap, drawn per-frame only while active).
      - Palette inversion: a client-local ColorCorrection that snaps to a
        grayscale/high-contrast "inverted" grade for a few frames, then decays.
      - Center flash + impact core glow to punch the moment.
    The CameraController already delivers the freeze-frame (HitStop) + hard
    shake on Black Flash — this layer handles the screen-space spectacle.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Knit = require(ReplicatedStorage.Packages.Knit)
local VFX = require(script.Parent.VFXCommon)
local AtmosphereCfg = require(ReplicatedStorage.Shared.Config.Atmosphere)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "BlackFlashOverlay"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = true
screen.DisplayOrder = 999
screen.Parent = player:WaitForChild("PlayerGui")

-- Palette-inversion grade (client-local, only this player sees it).
local invertCC = Instance.new("ColorCorrectionEffect")
invertCC.Name = "BlackFlashInvert"
invertCC.Enabled = false
invertCC.Parent = Lighting

-- Center impact flash (full-screen white-violet pulse).
local flash = Instance.new("Frame")
flash.Name = "ImpactFlash"
flash.AnchorPoint = Vector2.new(0.5, 0.5)
flash.Position = UDim2.new(0.5, 0, 0.5, 0)
flash.Size = UDim2.new(1, 0, 1, 0)
flash.BackgroundColor3 = Color3.fromRGB(255, 250, 255)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.ZIndex = 50
flash.Parent = screen

-- Active crack lines + their age. Each fracture is a chain of simple 2-point
-- Drawing lines (From/To — fully supported API), so we never depend on the
-- multi-point SetPoint extension.
local fractures = {} :: { { Segs: { { From: Vector2, To: Vector2 } }, Age: number, Life: number, Angle: number } }

local flashTime = os.clock()
local invertUntil = 0.0
local frameLines = {} :: { Drawing }

local function newFracture(center: Vector2, rng: Random)
    -- A jagged crack: several angled segments radiating from off-centre.
    local a = rng:NextNumber(0, math.pi * 2)
    local len = rng:NextNumber(80, 260)
    local segs = rng:NextInteger(2, 4)
    local points = {}
    for i = 0, segs do
        local t = i / segs
        table.insert(points, Vector2.new(
            center.X + math.cos(a + (math.sin(a * 3 + i) * 0.35)) * len * t,
            center.Y + math.sin(a + (math.cos(a * 2 + i) * 0.3)) * len * t
        ))
    end
    local segments = {}
    for i = 1, #points - 1 do
        segments[i] = { From = points[i], To = points[i + 1] }
    end
    return { Segs = segments, Age = 0, Life = AtmosphereCfg.BlackFlash.FractureDecay, Angle = a }
end

local function triggerBlackFlash()
    flashTime = os.clock()

    -- Palette-inversion: grayscale + bright, then fade back.
    invertUntil = os.clock() + AtmosphereCfg.BlackFlash.InvertDuration
    invertCC.Enabled = true
    invertCC.Saturation = -0.95
    invertCC.Contrast = 0.7
    invertCC.Brightness = 0.5
    invertCC.TintColor = Color3.new(1, 1, 1)

    -- Fracture cracks from the screen centre.
    local rng = Random.new()
    local res = workspace.CurrentCamera ~= nil
    local center = if res then workspace.CurrentCamera.ViewportSize / 2 else Vector2.new(500, 300)
    local n = AtmosphereCfg.BlackFlash.FractureLines
    for _ = 1, n do
        table.insert(fractures, newFracture(center, rng))
    end
    while #fractures > 60 do
        table.remove(fractures, 1)
    end

    -- Screen flash pulse.
    flash.BackgroundTransparency = 0.15
    -- World-space core pop at the player's chest (the origin of the flash).
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        VFX:BurstSparks(hrp.CFrame * CFrame.new(0, 2, 0), VFX:GetBudget().ImpactSparkCount * 3,
            Color3.fromRGB(255, 230, 255), 18)
        VFX:Glow(hrp.CFrame, Color3.fromRGB(240, 210, 255), 20, 5, 0.5)
    end
end

RunService.RenderStepped:Connect(function(dt)
    local now = os.clock()

    -- Impact flash decay.
    local ft = now - flashTime
    if ft < 0.2 then
        flash.BackgroundTransparency = 0.15 + (0.85) * (ft / 0.2)
    elseif flash.BackgroundTransparency < 1 then
        flash.BackgroundTransparency = 1
    end

    -- Invert grade decay.
    if invertCC.Enabled then
        if now >= invertUntil then
            local f = (now - invertUntil) / 0.4
            invertCC.Saturation = math.max(-0.08, -0.95 + f)
            invertCC.Contrast = math.max(0.18, 0.7 - f)
            invertCC.Brightness = math.max(0.02, 0.5 - f * 1.2)
            if invertCC.Saturation <= -0.08 then
                invertCC.Enabled = false
                invertCC.Contrast = 0.18
                invertCC.Brightness = 0.02
            end
        end
    end

    -- Step + draw fractures (each segment = a simple 2-point Drawing line).
    local active = {}
    local newLines = {} :: { Drawing }
    for _, f in fractures do
        f.Age += dt
        if f.Age >= f.Life then
            continue
        end
        local lifeFrac = f.Age / f.Life
        local jitter = (1 - lifeFrac) * 14
        local thickness = (3.5 * (1 - lifeFrac)) + 1
        local transparency = 1 - lifeFrac
        for _, seg in f.Segs do
            local jx = math.sin(f.Age * 30 + f.Angle) * jitter
            local jy = math.cos(f.Age * 26 + f.Angle * 2) * jitter * 0.6
            local d = Drawing.new("Line")
            d.Color = Color3.fromRGB(235, 220, 255)
            d.Thickness = thickness
            d.Transparency = transparency
            d.From = seg.From + Vector2.new(jx, jy)
            d.To = seg.To + Vector2.new(jx, jy)
            d.Visible = true
            table.insert(newLines, d)
        end
        table.insert(active, f)
    end
    -- Remove this frame's old cracks, keep the new ones for the next frame.
    for _, d in frameLines do
        d:Remove()
    end
    frameLines = newLines
    fractures = active
end)

-- Draw cleanup on leave / respawn.
player:GetPropertyChangedSignal("Character"):Connect(function()
    for _, d in frameLines do
        d:Remove()
    end
    frameLines = {}
    fractures = {}
end)

Knit.OnStart():andThen(function()
    local CombatService = Knit.GetService("CombatService")
    CombatService.CombatEvent:Connect(function(result: any)
        if result.BlackFlash then
            triggerBlackFlash()
        end
    end)
end):catch(function() end)

return nil
