--!strict
--[[
    Atmosphere (Server)  — src/Lighting/
    ---------------------------------------------------
    Technical-artist lighting layer for Cursed Domain (GDD §8.2).

    This is a Server Script (Rojo maps *.server.luau -> Script). It owns the
    *global, replicated* Lighting service:
      - The dark Tokyo-night palette (deep blues/imperial purples), ambient AO,
        moody night fog, and a ColorCorrection grade.
      - Time-of-day + weather cycling (violet moonlight / rain) so hub & overworld
        stay alive across sessions.
      - Safe-hub (warmer) vs hunted-zone (cold/ominous) contrast: reads zone
        markers and lerps global lighting to the matching preset as players move.

    Lighting is a single replicated service, so zone contrast is a server-driven
    *global lerp* (fine for the single-player MVP). Env artists can place parts
    with attribute  Zone = "Hub" | "Hunt"  to define regions; without them we
    fall back to a distance heuristic around the default spawn.

    Budget: one zone sample every 0.35s per player, one global lerp per frame.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AtmosphereCfg = require(ReplicatedStorage.Shared.Config.Atmosphere)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local ZONE_SAMPLE_RATE = 0.35
local LERP_RATE = 1.2 -- exponential blend speed (larger = faster)
local SPAWN = GameConfig.DefaultPlayerSpawn.Position
local HUB_RADIUS = 38

-- Global preset blend. 0 = fully Hub (warm), 1 = fully Hunt (cold).
local zoneBlend = 0.0
-- Per-player zone (0 = Hub, 1 = Hunt); last sample time.
local playerZone = {} :: { [number]: number }
local playerSampleAt = {} :: { [number]: number }

-- ---------------------------------------------------------------------------
-- Effects (created once, parented to Lighting so they replicate)
-- ---------------------------------------------------------------------------
local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "CursedGrade"
cc.Enabled = true
cc.Parent = Lighting

local atmosphereVol = Instance.new("Atmosphere")
atmosphereVol.Name = "CursedAtmosphere"
atmosphereVol.Density = 0.28
atmosphereVol.Offset = 0.2
atmosphereVol.Color = AtmosphereCfg.Palette.ImperialPurple
atmosphereVol.DecayColor = AtmosphereCfg.Palette.DeepBlue
atmosphereVol.Glare = 0.35
atmosphereVol.Haze = 1.4
atmosphereVol.Parent = Lighting

local bloom = Instance.new("BloomEffect")
bloom.Name = "CursedBloom"
bloom.Threshold = 1.0
bloom.Intensity = 0.45
bloom.Size = 16
bloom.Parent = Lighting

-- Base night grade (shifted per zone below).
cc.Brightness = 0.02
cc.Contrast = 0.18
cc.Saturation = -0.08
cc.TintColor = AtmosphereCfg.Palette.Hunt.CcTint

Lighting.ColorShift_Top = AtmosphereCfg.Palette.Hunt.AmbientTint
Lighting.ColorShift_Bottom = AtmosphereCfg.Palette.ImperialPurple
Lighting.FogColor = AtmosphereCfg.Palette.FogColor
Lighting.FogStart = AtmosphereCfg.Palette.FogStart
Lighting.FogEnd = AtmosphereCfg.Palette.FogEnd
Lighting.Ambient = Color3.new(1, 1, 1) -- multiplied by ambient tint + boost below
Lighting.OutdoorAmbient = Color3.new(0.32, 0.3, 0.6)
Lighting.ClockTime = 21.0 -- cursed night start (sun stays down)
Lighting.GeographicLatitude = 38 -- irrelevant once we hold ClockTime, kept sane

-- ---------------------------------------------------------------------------
-- Zone markers
-- ---------------------------------------------------------------------------
local function ensureZoneMarkers()
    local env = Workspace:FindFirstChild("Environment")
    if not env then
        env = Instance.new("Folder")
        env.Name = "Environment"
        env.Parent = Workspace
    end
    local zones = env:FindFirstChild("Environment_Zones")
    if zones and #zones:GetChildren() > 0 then
        return
    end
    if not zones then
        zones = Instance.new("Folder")
        zones.Name = "Environment_Zones"
        zones.Parent = env
    end

    local hub = Instance.new("Part")
    hub.Name = "Hub"
    hub.Anchored = true
    hub.CanCollide = false
    hub.Transparency = 1
    hub.Size = Vector3.new(HUB_RADIUS * 2, 40, HUB_RADIUS * 2)
    hub.CFrame = CFrame.new(SPAWN + Vector3.new(0, -5, 0))
    hub:SetAttribute("Zone", "Hub")
    hub.Parent = zones

    local hunt = Instance.new("Part")
    hunt.Name = "HuntingZone"
    hunt.Anchored = true
    hunt.CanCollide = false
    hunt.Transparency = 1
    hunt.Size = Vector3.new(220, 60, 220)
    hunt.CFrame = CFrame.new(SPAWN + Vector3.new(70, -10, 70))
    hunt:SetAttribute("Zone", "Hunt")
    hunt.Parent = zones
end

local function findZoneMarkers(): { [string]: BasePart }
    local env = Workspace:FindFirstChild("Environment")
    local zones = env and env:FindFirstChild("Environment_Zones")
    local found = {} :: { [string]: BasePart }
    if zones then
        for _, child in zones:GetChildren() do
            if child:IsA("BasePart") and child:GetAttribute("Zone") then
                found[child:GetAttribute("Zone") :: string] = child :: BasePart
            end
        end
    end
    return found
end

-- Where a player is: 0 = Hub, 1 = Hunt.
local function sampleZone(pos: Vector3): number
    local markers = findZoneMarkers()
    local hub = markers["Hub"]
    if hub then
        local s = hub.Size
        local inside = math.abs(pos.X - hub.Position.X) <= s.X / 2
            and math.abs(pos.Y - hub.Position.Y) <= s.Y / 2
            and math.abs(pos.Z - hub.Position.Z) <= s.Z / 2
        if inside then
            return 0
        end
    end
    if (pos - SPAWN).Magnitude > HUB_RADIUS then
        return 1
    end
    return 0
end

-- ---------------------------------------------------------------------------
-- Preset -> Lighting (lerp hub vs hunt into the shared service)
-- ---------------------------------------------------------------------------
local function applyBlend(blend: number)
    local hub = AtmosphereCfg.Palette.Hub
    local hunt = AtmosphereCfg.Palette.Hunt
    local a = 1 - blend

    -- Ambient: lerp tint colour and use a bright boost as a scalar.
    local ambient = hunt.AmbientTint:Lerp(hub.AmbientTint, a)
    local boost = hunt.BrightBoost + (hub.BrightBoost - hunt.BrightBoost) * a
    Lighting.Ambient = ambient * boost
    Lighting.OutdoorAmbient = ambient * (boost * 0.9)
    Lighting.ColorShift_Top = ambient:Lerp(AtmosphereCfg.Palette.ImperialPurple, 0.4)
    Lighting.ColorShift_Bottom = AtmosphereCfg.Palette.ImperialPurple

    -- Fog: hunt is denser/colder and closes in closer.
    Lighting.FogColor = hunt.FogColor:Lerp(hub.FogColor, a)
    Lighting.FogEnd = hunt.FogEnd + (hub.FogEnd - hunt.FogEnd) * a

    -- Grade: subtle warmth in hub, cold violet out in the hunt.
    cc.TintColor = hunt.CcTint:Lerp(hub.CcTint, a)
    cc.Brightness = 0.02 + 0.06 * a
end

-- ---------------------------------------------------------------------------
-- Time-of-day + weather
-- ---------------------------------------------------------------------------
local rain = false
local rainSound = nil

local function setRain(on: boolean)
    rain = on
    Lighting:SetAttribute("Rain", on)
    atmosphereVol.Density = if on then 0.36 else 0.28
    atmosphereVol.Haze = if on then 1.8 else 1.4
    -- Rainfall streaks are client-drawn by the VFX layer reading this attr.
    if on and not rainSound then
        local sound = Instance.new("Sound")
        sound.Name = "RainAmbience"
        sound.Looped = true
        sound.Volume = 0.25
        sound.SoundId = "rbxassetid://1838099359" -- rain loop (swap for licensed)
        sound.Parent = Workspace
        rainSound = sound
        sound:Play()
    elseif not on and rainSound then
        rainSound:Destroy()
        rainSound = nil
    end
end

local function tickTime(dt: number)
    if not AtmosphereCfg.Time.Enabled then
        return
    end
    -- Manual frozen-night clock: advance a slow arc but snap back to night hues.
    local t = AtmosphereCfg.Time
    Lighting.ClockTime = Lighting.ClockTime + (24 / (t.CycleMinutes * 60)) * dt
    if Lighting.ClockTime > 24 then
        Lighting.ClockTime = Lighting.ClockTime - 24
        -- Weather reroll every full cycle.
        setRain(math.random() < t.RainChance)
    end
    -- Clamp into the night window so it never drifts into a sunny day look.
    local hour = Lighting.ClockTime
    if hour > t.NightEnd and hour < t.NightStart then
        Lighting.ClockTime = t.NightStart
    end
    -- Push the moon-tint through the grade (a soft violet cast at night).
    cc.TintColor = cc.TintColor:Lerp(AtmosphereCfg.Palette.ImperialPurple, 0.15)
end

-- ---------------------------------------------------------------------------
-- Loop
-- ---------------------------------------------------------------------------
RunService.Heartbeat:Connect(function(dt)
    -- Sample player zones at a throttled rate.
    local now = os.clock()
    local imm = 0
    for _, player in Players:GetPlayers() do
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            local last = playerSampleAt[player.UserId] or 0
            if now - last >= ZONE_SAMPLE_RATE then
                playerSampleAt[player.UserId] = now
                playerZone[player.UserId] = sampleZone(hrp.Position)
            end
            -- Majority vote drives the global blend (tie -> Hunt, more dramatic).
            if playerZone[player.UserId] == 0 then
                imm -= 1
            else
                imm += 1
            end
        end
    end
    local target = if imm == 0 then zoneBlend else (if imm > 0 then 1 else 0)
    zoneBlend += (target - zoneBlend) * math.min(1, LERP_RATE * dt)
    applyBlend(zoneBlend)
    tickTime(dt)
end)

-- Resolve gradients for a crisp cursed night.
pcall(function()
    Lighting:SetAttribute("CEQuality", AtmosphereCfg.Quality)
end)

ensureZoneMarkers()
print("[Atmosphere] Cursed-night palette ready")
