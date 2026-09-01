--!strict
--[[
    CE_Aura  — client cursed-energy aura (GDD §8.3, MVP #6).
    Dark violet wisps rising off the body; intensity tied to CE level. A bright
    threshold-breakout flash fires once when the player reaches domain-ready CE.

    Listens to CursedEnergyService.CeChanged (current, max). Drives a set of
    wisp emitters welded to the character. Re-binds on respawn. Performance:
    emitter count comes from the shared quality budget (§8.6).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local VFX = require(script.Parent.VFXCommon)

local player = Players.LocalPlayer

local auraRoot: Part? = nil
local emitters = {} :: { ParticleEmitter }
local targetIntensity = 0.0
local shownIntensity = 0.0
local prevFrac = 0.0
local brokeOut = false

-- Body anchor offsets for the wisps (relative to HumanoidRootPart).
local ANCHORS = {
    Vector3.new(0, 2.6, 0),   -- above the head
    Vector3.new(0.9, 1.7, 0), -- right shoulder
    Vector3.new(-0.9, 1.7, 0), -- left shoulder
    Vector3.new(0, 1.0, 0.5), -- chest
    Vector3.new(0, 0.4, 0),   -- core
    Vector3.new(0.5, 0.2, 0), -- right hip
    Vector3.new(-0.5, 0.2, 0),-- left hip
}

local function buildAura(character: Model)
    local hrp = character:WaitForChild("HumanoidRootPart")
    if auraRoot and auraRoot.Parent then
        auraRoot:Destroy()
    end
    emitters = {}
    brokeOut = false
    prevFrac = 0

    local root = Instance.new("Part")
    root.Name = "CEAura"
    -- NOT anchored: an Anchored part welded to HumanoidRootPart pins the whole
    -- character in place ("character can't move"). The aura must ride the body,
    -- so it stays unanchored + fully non-colliding.
    root.Anchored = false
    root.CanCollide = false
    root.CanQuery = false
    root.CanTouch = false
    root.Transparency = 1
    root.Size = Vector3.new(0.2, 0.2, 0.2)
    root.CFrame = hrp.CFrame
    root.Parent = character
    auraRoot = root

    -- Welded so the aura rides the character without per-frame CFrames.
    local weld = Instance.new("Weld")
    weld.Part0 = hrp
    weld.Part1 = root
    weld.C0 = CFrame.new()
    weld.Parent = root

    local budget = VFX:GetBudget()
    local count = math.min(budget.AuraPartCount, #ANCHORS)
    for i = 1, count do
        local holder = Instance.new("Attachment")
        holder.Position = ANCHORS[i]
        holder.Parent = root
        local e = VFX:BuildWispEmitter(holder, VFX.Config.CE.WispColor)
        table.insert(emitters, e)
    end
end

local function onCeChanged(current: number, max: number)
    if max <= 0 then
        targetIntensity = 0
        return
    end
    local frac = current / max
    targetIntensity = math.clamp(frac, 0, 1)

    -- Threshold breakout: crossing the domain-ready threshold fires once.
    if not brokeOut and frac >= VFX.Config.CE.BreakoutFrac and prevFrac < VFX.Config.CE.BreakoutFrac then
        brokeOut = true
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            -- Bright violet surge + brief glow at the player's core.
            VFX:BurstSparks(hrp.CFrame * CFrame.new(0, 2, 0), VFX:GetBudget().AuraWispPerEmit * 6,
                VFX.Config.CE.ThresholdFlashColor, 8)
            VFX:Glow(hrp.CFrame, VFX.Config.CE.ThresholdFlashColor, 12, 2, 0.4)
            -- Momentarily boost wisp brightness via emitter colour shift.
            for _, e in emitters do
                e.Color = ColorSequence.new(VFX.Config.CE.ThresholdFlashColor)
                task.delay(VFX.Config.CE.ThresholdFlashDuration, function()
                    if e.Parent then
                        e.Color = ColorSequence.new(VFX.Config.CE.WispColor)
                    end
                end)
            end
        end
    end
    prevFrac = frac
end

RunService.RenderStepped:Connect(function(dt)
    -- Force breakout re-arms when CE drops back down (can flash each re-fill).
    if targetIntensity < VFX.Config.CE.BreakoutFrac - 0.15 then
        brokeOut = false
    end

    shownIntensity += (targetIntensity - shownIntensity) * math.min(1, dt * 8)
    if not auraRoot then
        return
    end

    -- Wisps emit based on displayed intensity, desaturating at low CE.
    local wisp = math.max(0, shownIntensity - 0.05)
    if wisp > 0.01 then
        for _, e in emitters do
            e:Emit(1)
        end
    end
end)

player.CharacterAdded:Connect(buildAura)
if player.Character then
    buildAura(player.Character)
end

-- Wait for Knit so we can subscribe to the CE signal without races.
Knit.OnStart():andThen(function()
    local CursedEnergyService = Knit.GetService("CursedEnergyService")
    CursedEnergyService.CeChanged:Connect(onCeChanged)
    -- Seed current value.
    CursedEnergyService:GetCe():andThen(function(v: any)
        if v and v[2] > 0 then
            onCeChanged(v[1], v[2])
        end
    end):catch(function() end)
    local char = player.Character
    if char then
        onCeChanged(0, 100)
    end
end):catch(function() end)

return nil
