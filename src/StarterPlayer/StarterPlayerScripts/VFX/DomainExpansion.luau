--!strict
--[[
    DomainExpansion — the spectacle capstone VFX framework (GDD §8.4).

    A reusable client Module that "paints the world over" with a player's domain
    for a few seconds using three stacked layers, all client-local (so each
    player sees only their own domain):
      1. Shader overlay : a client-local ColorCorrection grade that lifts to a
         violet/colored "domain grade", holds, then recedes (the re-paint feel).
      2. Particle field : a large swirling/rising particle volume at the domain
         center (colour + density from budget).
      3. Lighting shift : brightness/contrast bump + a screen-edge vignette glow
         so the whole view reads as "this world is now yours".

    Public API for the gameplay scripter:
        local Domain = require(...VFX.DomainExpansion)
        Domain.Play(focusPlayer, color)   -- focusPlayer = whose camera anchors it
        Domain.Stop()
        Domain.IsActive()

    A demo preview runs automatically every Domain.DemoEvery seconds (set to 0 to
    disable) so the lead / artists can see it without a full domain mechanic yet.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local AtmosphereCfg = require(ReplicatedStorage.Shared.Config.Atmosphere)
local VFX = require(script.Parent.VFXCommon)

local Domain = {}

Domain.DemoEvery = 30 -- seconds between auto-preview (0 = off). MVP stretch flag.
Domain.DemoEnabled = true

-- State
local active = false
local startTime = 0.0
local currentColor = Color3.fromRGB(70, 30, 160)
local field: Part? = nil
local fieldEmitter: ParticleEmitter? = nil
local domainCC: ColorCorrectionEffect? = nil
local paintFill: Frame? = nil
local domainGui: ScreenGui? = nil
local focusPlayer: Player? = nil

local function buildLayers()
    -- Shader / lighting-shift overlay (client-local ColorCorrection).
    if not domainCC then
        domainCC = Instance.new("ColorCorrectionEffect")
        domainCC.Name = "DomainGrade"
        domainCC.Enabled = false
        domainCC.Parent = Lighting
    end

    -- Screen-edge vignette + tint GUI ("world painted over").
    if not domainGui then
        local plr = focusPlayer or Players.LocalPlayer
        domainGui = Instance.new("ScreenGui")
        domainGui.Name = "DomainOverlay"
        domainGui.ResetOnSpawn = false
        domainGui.IgnoreGuiInset = true
        domainGui.DisplayOrder = 900
        if plr then
            domainGui.Parent = plr:WaitForChild("PlayerGui")
        end

        -- Full-screen colour tint (the "paint over" fill).
        local tint = Instance.new("Frame")
        tint.Name = "PaintFill"
        tint.AnchorPoint = Vector2.new(0.5, 0.5)
        tint.Position = UDim2.new(0.5, 0, 0.5, 0)
        tint.Size = UDim2.new(1, 0, 1, 0)
        tint.BackgroundColor3 = AtmosphereCfg.Domain.OverlayColor
        tint.BackgroundTransparency = 0.85
        tint.BorderSizePixel = 0
        tint.ZIndex = 40
        tint.Parent = domainGui

        -- Edge vignette (darkens the corners) using four gradient edge frames.
        local thickness = 0.12
        local edges = {
            { UDim2.new(0, 0, 0, 0), UDim2.new(thickness, 0, 1, 0) },
            { UDim2.new(1 - thickness, 0, 0, 0), UDim2.new(thickness, 0, 1, 0) },
            { UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, thickness, 0) },
            { UDim2.new(0, 0, 1 - thickness, 0), UDim2.new(1, 0, thickness, 0) },
        }
        for _, def in edges do
            local e = Instance.new("Frame")
            e.AnchorPoint = Vector2.new(0.5, 0.5)
            e.Position = def[1]
            e.Size = def[2]
            e.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            e.BackgroundTransparency = 0.35
            e.BorderSizePixel = 0
            e.ZIndex = 41
            e.Parent = domainGui
            local grad = Instance.new("UIGradient")
            grad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),   -- edge (inside) fully dark
                NumberSequenceKeypoint.new(1, 1),   -- toward centre: clear
            })
            grad.Parent = e
        end
        paintFill = tint
    end

    -- Particle field volume.
    if not field then
        local budget = VFX:GetBudget()
        field = Instance.new("Part")
        field.Name = "DomainField"
        field.Anchored = true
        field.CanCollide = false
        field.CanQuery = false
        field.CanTouch = false
        field.Transparency = 1
        local r = AtmosphereCfg.Domain.FieldRadius
        field.Size = Vector3.new(r * 2, r * 1.6, r * 2)
        field.Parent = VFX:GetVfxRoot()

        local e = Instance.new("ParticleEmitter")
        e.Parent = field
        e.Name = "FieldParticles"
        e.Color = ColorSequence.new(AtmosphereCfg.Domain.ParticleColor)
        e.Lifetime = NumberRange.new(2.5, 4.5)
        e.Rate = budget.DomainParticleCount / 4
        e.Speed = NumberRange.new(1, 3)
        e.SpreadAngle = Vector2.new(170, 170)
        e.Acceleration = Vector3.new(0, 2.5, 0)
        e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 0.4) })
        e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.95) })
        e.LightEmission = 0.5
        e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        fieldEmitter = e
    end
end

local function faceFocus()
    local plr = focusPlayer or Players.LocalPlayer
    local char = plr and plr.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp or not field then
        return
    end
    local cf = hrp.CFrame
    field.CFrame = cf * CFrame.new(0, -6, 0)
end

-- Builds layers and begins the domain. `color` defaults to the domain violet.
function Domain:Play(color: Color3?, anchorTo: Player?)
    focusPlayer = anchorTo or focusPlayer or Players.LocalPlayer
    buildLayers()
    currentColor = color or AtmosphereCfg.Domain.OverlayColor

    if domainCC and field then
        domainCC.Enabled = true
        domainCC.TintColor = currentColor
        domainCC.Contrast = 0.35
        domainCC.Brightness = AtmosphereCfg.Domain.OverlayBright
        domainCC.Saturation = -0.25
    end
    -- Colour the paint-over fill with this player's domain.
    if paintFill and paintFill.Parent then
        paintFill.BackgroundColor3 = currentColor
        paintFill.BackgroundTransparency = 0.82
    end

    faceFocus()
    active = true
    startTime = os.clock()
end

function Domain:Stop()
    active = false
    if domainCC then
        domainCC.Enabled = false
        domainCC.Brightness = 0.0
    end
    if fieldEmitter then
        fieldEmitter:Clear()
    end
    if paintFill and paintFill.Parent then
        paintFill.BackgroundTransparency = 1
    end
end

function Domain:IsActive(): boolean
    return active
end

RunService.RenderStepped:Connect(function(dt)
    if not active then
        return
    end
    local now = os.clock()
    local cfg = AtmosphereCfg.Domain
    local holdUntil = startTime + cfg.LiftTime + cfg.HoldTime
    local totalLife = cfg.LiftTime + cfg.HoldTime + 0.6

    -- Keep the field anchored at the focus player and slowly rotate for life.
    if field then
        faceFocus()
        field.CFrame *= CFrame.Angles(0, dt * 0.06, 0)
    end

    -- Fade out near the end.
    local t = now - startTime
    if t > holdUntil and domainCC then
        local f = math.clamp((t - holdUntil) / 0.6, 0, 1)
        domainCC.Enabled = f < 1
        domainCC.Brightness = cfg.OverlayBright * (1 - f)
    end

    if t > totalLife then
        Domain:Stop()
    end
end)

-- Auto-preview demo (stretch flag). Runs an anchored domain at the local player
-- every DemoEvery seconds so the lead can see the capstone without gameplay yet.
if Domain.DemoEnabled and Domain.DemoEvery > 0 then
    task.spawn(function()
        task.wait(5)
        while true do
            if not Domain:IsActive() and Players.LocalPlayer then
                local color = AtmosphereCfg.Domain.OverlayColor
                -- Alternate colors to show clash-style variety.
                color = color:Lerp(AtmosphereCfg.Palette.CE, (math.random() % 2) * 0.5)
                Domain:Play(color, Players.LocalPlayer)
            end
            task.wait(Domain.DemoEvery)
        end
    end)
end

return Domain
