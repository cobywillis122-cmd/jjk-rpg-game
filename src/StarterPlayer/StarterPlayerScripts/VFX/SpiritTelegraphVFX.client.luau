--!strict
--[[
    SpiritTelegraphVFX  — readable glow tells on cursed spirits (GDD §4.5, §8.5).
    Fair-PvE cue: when the server flashes a spirit (HuntingService.FlashSpirit) it
    sets a replicated Telegraph attribute; this client layer turns that into a
    strong, readable glow so players *see* the attack coming instead of feeling
    cheesed. Idle spirits keep a subtle cursed rim glow (their own colour).

    Performance: one light + glow per spirit, bound once on spawn, cleaned up on
    death. Brightness is driven by a per-frame pulse that reads cached state, so
    no per-frame attribute polling over the network.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AtmosphereCfg = require(ReplicatedStorage.Shared.Config.Atmosphere)
local VFX = require(script.Parent.VFXCommon)

-- spiritModel -> { light, glow, tele, color, dead }
local bound = {} :: { [Model]: { Light: PointLight, Glow: ParticleEmitter, Tele: boolean, Color: Color3 } }

-- Non-blocking lookup of the server's CursedSpirits folder.
-- IMPORTANT: a bare WaitForChild here would block the client FOREVER if the
-- server never creates the folder (e.g. services failed to boot). Passing a
-- timeout makes it yield up to 10s, then we bail out gracefully.
local folder = Workspace:WaitForChild("CursedSpirits", 10)

if not folder then
    warn("[SpiritTelegraphVFX] CursedSpirits folder not found within 10s — VFX disabled")
    return nil
end

local function bindSpirit(model: Model)
    if not model:IsA("Model") then
        return
    end
    local prim = model.PrimaryPart
    if not prim or bound[model] then
        return
    end
    local color = (model:GetAttribute("SpiritColor") :: Color3?) or AtmosphereCfg.Palette.ImperialPurple

    local attach = Instance.new("Attachment")
    attach.Parent = prim

    local light = Instance.new("PointLight")
    light.Parent = attach
    light.Color = color
    light.Range = 12
    light.Brightness = 0.55 -- idle rim glow
    light.Shadows = false

    local glow = Instance.new("ParticleEmitter")
    glow.Parent = attach
    glow.Name = "TeleGlow"
    glow.Color = ColorSequence.new(color)
    glow.Lifetime = NumberRange.new(0.4, 0.7)
    glow.Rate = 0
    glow.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.2) })
    glow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
    glow.Texture = "rbxasset://textures/particles/sparkles_main.dds"

    bound[model] = { Light = light, Glow = glow, Tele = false, Color = color }

    -- Watch telegraph attribute changes (replicated).
    model.AttributeChanged:Connect(function(name)
        if name == "Telegraph" then
            local entry = bound[model]
            if entry then
                entry.Tele = (model:GetAttribute("Telegraph") :: boolean?) or false
                local tc = model:GetAttribute("TelegraphColor") :: Color3?
                if tc then
                    entry.Color = tc
                end
            end
        end
    end)
end

local function unbindSpirit(model: Model)
    local entry = bound[model]
    if entry then
        if entry.Glow then
            entry.Glow:Destroy()
        end
        if entry.Light then
            entry.Light:Destroy()
        end
    end
    bound[model] = nil
end

-- Bind existing + incoming spirits.
for _, m in folder:GetChildren() do
    bindSpirit(m)
end
folder.ChildAdded:Connect(bindSpirit)
folder.ChildRemoved:Connect(unbindSpirit)

-- Pulse the glows every frame using cached state.
local pulseT = 0
RunService.RenderStepped:Connect(function(dt)
    pulseT += dt
    local speed = AtmosphereCfg.Telegraph.PulseSpeed
    for model, entry in bound do
        if not entry.Light.Parent then
            bound[model] = nil
            continue
        end
        local breathing = 0.7 + 0.3 * math.sin(pulseT * speed)
        if entry.Tele then
            -- Readable danger tell: big bright pulse in the telegraph colour.
            entry.Light.Brightness = 2.5 + 1.5 * math.sin(pulseT * 14)
            entry.Light.Range = 16
            entry.Light.Color = entry.Color
            entry.Glow:Emit(2)
        else
            entry.Light.Brightness = 0.55 * breathing
            entry.Light.Range = 11
            entry.Light.Color = entry.Color
        end
    end
end)

return nil
