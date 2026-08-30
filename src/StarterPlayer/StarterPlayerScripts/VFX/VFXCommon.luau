--!strict
--[[
    VFXCommon  — client-side VFX helper toolkit (technical artist, GDD §8).
    Shared by every VFX LocalScript in this folder.

    Responsibilities:
      - Read the shared Atmosphere config + honour the global quality override
        (performance-first, §8.6) via Lighting:SetAttribute("CEQuality",...).
      - Cached particle/effect factory builders so we never churn instances.
      - Small colour-ramp + ease helpers so all effects feel consistent.
      - A cheap "After" scheduler for one-shot effect lifetimes without leaky
        task.delay spam.

    This is a ModuleScript. Plain .luau maps to ModuleScript in this Rojo setup
    (matches existing Shared/Config files).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local AtmosphereCfg = require(ReplicatedStorage.Shared.Config.Atmosphere)

-- ---------------------------------------------------------------------------
-- Quality / budget (single source read for all effects)
-- ---------------------------------------------------------------------------
local VFXCommon = {}

VFXCommon.Config = AtmosphereCfg

-- A per-player VFX folder that survives respawns.
function VFXCommon:GetVfxRoot(): Folder
    local root = Workspace:FindFirstChild("VFX")
    if not root then
        root = Instance.new("Folder")
        root.Name = "VFX"
        root.Parent = Workspace
    end
    return root
end

function VFXCommon:GetBudget(): typeof(AtmosphereCfg.QualityBudget.High)
    -- Respect a runtime quality override on Lighting (set by server Atmosphere
    -- script, or users can flip for low-end devices).
    local override = Lighting:GetAttribute("CEQuality")
    if override and AtmosphereCfg.QualityBudget[override :: any] then
        return AtmosphereCfg.QualityBudget[override :: any]
    end
    return AtmosphereCfg:GetBudget()
end

-- Lerp a colour through a clamped 0..1 fraction (handy for fades/damage ramps).
function VFXCommon:LerpColor(a: Color3, b: Color3, t: number): Color3
    return a:Lerp(b, math.clamp(t, 0, 1))
end

function VFXCommon:EaseOut(t: number): number
    local x = math.clamp(t, 0, 1)
    return 1 - (1 - x) * (1 - x)
end

-- Run fn once after `t` seconds without spawning a thread per call (coalesced).
local scheduled = {} :: { [number]: { At: number, Fn: (() -> ()) } }
local nextId = 0
function VFXCommon:After(t: number, fn: () -> ())
    nextId += 1
    scheduled[nextId] = { At = os.clock() + t, Fn = fn }
    return nextId
end
function VFXCommon:ClearDelayed(id: number)
    scheduled[id] = nil
end

-- ---------------------------------------------------------------------------
-- Effect factories (cached reuse where sensible)
-- ---------------------------------------------------------------------------
-- A reusable roaring ParticleEmitter oriented upward at a point — the core CE
-- wisp generator. `count` is scaled by quality budget inside callers.
function VFXCommon:BuildWispEmitter(parent: Instance, color: Color3): ParticleEmitter
    local e = Instance.new("ParticleEmitter")
    e.Name = "CEWisp"
    e.Parent = parent
    e.Color = ColorSequence.new(color)
    e.Lifetime = NumberRange.new(0.7, 1.3)
    e.Rate = 0 -- we emit manually with Emit(1) to control density
    e.Speed = NumberRange.new(0.2, 1.2)
    e.SpreadAngle = Vector2.new(35, 35)
    e.Acceleration = Vector3.new(0, 6, 0)
    e.Drag = 0.6
    e.Rotation = NumberRange.new(0, 360)
    e.RotSpeed = NumberRange.new(-180, 180)
    e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
    e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
    e.LightEmission = 0.4
    e.LightInfluence = 0.2
    e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    e.ZOffset = 0.2
    return e
end

-- A short-lived impact spark burst (spawned, emits once, then cleaned).
function VFXCommon:BurstSparks(cframe: CFrame, count: number, color: Color3, speed: number)
    local root = self:GetVfxRoot()
    local part = Instance.new("Part")
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.Transparency = 1
    part.Size = Vector3.new(0.2, 0.2, 0.2)
    part.CFrame = cframe
    part.Parent = root

    local e = Instance.new("ParticleEmitter")
    e.Parent = part
    e.Color = ColorSequence.new(color)
    e.Lifetime = NumberRange.new(0.15, 0.4)
    e.Rate = 0
    e.Speed = NumberRange.new(speed * 0.4, speed)
    e.SpreadAngle = Vector2.new(160, 160)
    e.Drag = 4
    e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.02) })
    e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
    e.LightEmission = 0.8
    e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    e:Emit(count)

    -- Auto-clean (plus PlaybackSpeed fast burn).
    task.delay(0.5, function()
        part:Destroy()
    end)
    return part
end

-- A quick expanding colour ring (used by Burst / Lunge / Domains).
function VFXCommon:BurstRing(cframe: CFrame, radiusTo: number, color: Color3, thickness: number)
    local root = self:GetVfxRoot()
    local part = Instance.new("Part")
    part.Name = "Ring"
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.Transparency = 0.4
    part.Material = Enum.Material.Neon
    part.Color = color
    part.Shape = Enum.PartType.Cylinder
    part.Size = Vector3.new(thickness, radiusTo * 2, radiusTo * 2)
    part.CFrame = cframe
    part.Parent = root

    -- Grow then fade the ring.
    local goal = radiusTo
    local steps = 12
    for i = 1, steps do
        task.wait(0.015)
        if not part.Parent then
            return
        end
        local g = goal * (i / steps)
        part.Size = Vector3.new(thickness, g * 2, g * 2)
        part.Transparency = 0.4 + 0.6 * (i / steps)
    end
    part:Destroy()
end

-- A point light for short-lived glowing zones (impacts, domains, telegraphs).
function VFXCommon:Glow(cframe: CFrame, color: Color3, range: number, brightness: number, life: number)
    local attach = Instance.new("Attachment")
    attach.CFrame = cframe
    attach.Parent = self:GetVfxRoot()
    local light = Instance.new("PointLight")
    light.Parent = attach
    light.Color = color
    light.Range = range
    light.Brightness = brightness
    light.Shadows = false
    if life and life > 0 then
        task.delay(life, function()
            attach:Destroy()
        end)
    end
    return attach
end

-- Scheduled-tick pump (called from the module top to advance coalesced timers).
local function runScheduled()
    local now = os.clock()
    for id, entry in scheduled do
        if now >= entry.At then
            scheduled[id] = nil
            task.spawn(entry.Fn)
        end
    end
    task.delay(0.05, runScheduled)
end
task.delay(0.05, runScheduled)

return VFXCommon
