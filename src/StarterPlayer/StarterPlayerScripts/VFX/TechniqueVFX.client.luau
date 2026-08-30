--!strict
--[[
    TechniqueVFX — client technique-cast + impact VFX (GDD §8.3, §8.5).
    Each move family gets a distinct colour signature + particle language so
    players read each other's kits at a glance:

      Light  (Cursed Strike) -> sharp violet Slash streaks
      Heavy  (Cursed Burst)  -> indigo expanding Burst sphere + shock ring
      Skill1 (Void Shard)    -> blue Shard spikes
      Skill2 (Surge Lunge)   -> flowing Ring + forward Lunge tracer
      Counter(Parry)         -> defensive Ring ripple (no damage)

    Signature/colour data lives in Shared/Config/Atmosphere.luau. Impact sparks
    fire on every landed hit. Listens to CombatService.CombatEvent.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Knit = require(ReplicatedStorage.Packages.Knit)
local VFX = require(script.Parent.VFXCommon)

local player = Players.LocalPlayer

-- Nearest living spirit to the player for impact placement (MVP approximation;
-- the server CombatEvent could later carry the target position).
local function nearestSpirit(maxDist: number): BasePart?
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end
    local folder = Workspace:FindFirstChild("CursedSpirits")
    if not folder then
        return nil
    end
    local best, bestDist = nil, maxDist
    for _, child in folder:GetChildren() do
        local prim = child:IsA("Model") and child.PrimaryPart
        if prim and (child:GetAttribute("Hp") or 1) > 0 then
            local d = (prim.Position - hrp.Position).Magnitude
            if d < bestDist then
                bestDist = d
                best = prim
            end
        end
    end
    return best
end

local function hrpCFrame(): CFrame?
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return if hrp then hrp.CFrame else nil
end

-- ---------------------------------------------------------------------------
-- Signature renderers
-- ---------------------------------------------------------------------------
local renderers = {
    Slash = function(cf: CFrame, color: Color3)
        -- Sharp, fast vertical slash streak.
        local root = VFX:GetVfxRoot()
        local s = Instance.new("Part")
        s.Anchored = true
        s.CanCollide = false
        s.CanQuery = false
        s.CanTouch = false
        s.Material = Enum.Material.Neon
        s.Color = color
        s.MaterialVariant = ""
        s.Size = Vector3.new(0.3, 3.2, 0.3)
        s.CFrame = cf * CFrame.new(0, 0.8, -1.6) * CFrame.Angles(0.5, 0, 0.2)
        s.Parent = root
        spawnFade(s, 0.18, color, 2)
        VFX:BurstSparks(s.CFrame * CFrame.new(0, -1, 0), VFX:GetBudget().ImpactSparkCount, color, 6)
    end,

    Burst = function(cf: CFrame, color: Color3)
        -- Expanding sphere + shock ring + glow (heavy weight).
        local root = VFX:GetVfxRoot()
        local core = Instance.new("Part")
        core.Shape = Enum.PartType.Ball
        core.Anchored = true
        core.CanCollide = false
        core.CanQuery = false
        core.CanTouch = false
        core.Material = Enum.Material.Neon
        core.Color = color
        core.Size = Vector3.new(1, 1, 1)
        core.CFrame = cf
        core.Parent = root
        local steps = 8
        for i = 1, steps do
            task.wait(0.02)
            if not core.Parent then
                return
            end
            local g = 0.6 + 1.8 * (i / steps)
            core.Size = Vector3.new(g, g, g)
            core.Transparency = 0.3 + 0.7 * (i / steps)
        end
        core:Destroy()
        VFX:BurstRing(cf * CFrame.Angles(math.pi / 2, 0, 0), 6, color, 0.25)
        VFX:Glow(cf, color, 14, 2.5, 0.35)
        VFX:BurstSparks(cf, VFX:GetBudget().ImpactSparkCount * 1.2, VFX.Config.ImpactSparkColor, 10)
    end,

    Shard = function(cf: CFrame, color: Color3)
        -- Jagged outrider shards sweeping forward.
        local root = VFX:GetVfxRoot()
        local budget = VFX:GetBudget()
        local n = math.max(6, math.floor(budget.TechParticleCount / 4))
        for i = 1, n do
            local spike = Instance.new("Part")
            spike.Anchored = true
            spike.CanCollide = false
            spike.CanQuery = false
            spike.CanTouch = false
            spike.Material = Enum.Material.Neon
            spike.Color = color
            spike.Size = Vector3.new(0.25, 0.25, 1.6)
            local spread = (i / n - 0.5)
            spike.CFrame = (cf * CFrame.new(spread * 3, (math.random() - 0.5) * 2, -2 + 4 * (i / n)))
                * CFrame.Angles(0, spread * 0.6, 0)
            spike.Parent = root
            local alpha = 0.12 + math.random() * 0.1
            spawnFade(spike, alpha, color, 1)
        end
        VFX:BurstSparks(cf * CFrame.new(0, 0, -4), budget.ImpactSparkCount, color, 8)
    end,

    Lunge = function(cf: CFrame, color: Color3)
        -- Flowing ring + forward tracer (gap-closer).
        VFX:BurstRing(cf, 5, color, 0.2)
        local root = VFX:GetVfxRoot()
        local tracer = Instance.new("Part")
        tracer.Anchored = true
        tracer.CanCollide = false
        tracer.CanQuery = false
        tracer.CanTouch = false
        tracer.Material = Enum.Material.Neon
        tracer.Color = color
        tracer.Size = Vector3.new(0.3, 0.3, 8)
        tracer.CFrame = cf * CFrame.new(0, 1, -4)
        tracer.Parent = root
        spawnFade(tracer, 0.3, color, 2)
        VFX:BurstSparks(cf * CFrame.new(0, 1, 0), VFX:GetBudget().ImpactSparkCount, color, 7)
    end,

    Ring = function(cf: CFrame, color: Color3)
        -- Defensive counter ripple around the caster.
        VFX:BurstRing(cf, 4, color, 0.15)
        VFX:Glow(cf, color, 8, 1.5, 0.4)
    end,
}

-- Fade a neon part out over `s` seconds then destroy it.
local function spawnFade(part: BasePart, s: number, color: Color3, glowStrength: number)
    local steps = math.max(4, math.floor(s * 20))
    for i = 1, steps do
        task.wait(s / steps)
        if not part.Parent then
            return
        end
        part.Transparency = 1 - (i / steps)
    end
    part:Destroy()
    -- small glow at the fade point
    VFX:Glow(part.CFrame, color, 4, glowStrength, 0.2)
end

local function playMove(moveId: string, hitLanded: boolean)
    local sig = VFX.Config.Techniques[moveId]
    if not sig then
        return
    end
    local renderer = renderers[sig.Signature]
    if not renderer then
        return
    end
    local origin = hrpCFrame()
    if not origin then
        return
    end
    -- Re-target near the player; hazards land at the nearest spirit.
    local target = nearestSpirit(22)
    local aim = target and target.CFrame or (origin * CFrame.new(0, 0, -4))
    renderer(aim, sig.Color)
    -- Landed-hit impact sparks (weight/feel, §8.5).
    if hitLanded and target then
        VFX:BurstSparks(target.CFrame, VFX:GetBudget().ImpactSparkCount, VFX.Config.ImpactSparkColor, 9)
        VFX:Glow(target.CFrame, VFX.Config.ImpactSparkColor, 8, 2, 0.3)
    end
end

Knit.OnStart():andThen(function()
    local CombatService = Knit.GetService("CombatService")
    CombatService.CombatEvent:Connect(function(result: any)
        if result.MoveId and result.MoveId ~= "" then
            playMove(result.MoveId, if result.HitLanded then true else false)
        end
    end)
end):catch(function() end)

return nil
