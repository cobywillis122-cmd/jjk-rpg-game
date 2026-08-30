--!strict
--[[
    Atmosphere - shared single-source-of-truth for the cursed-energy visual
    identity (GDD §8). Read by BOTH server (Lighting/Atmosphere.server.luau,
    zone lighting) and client (VFX controllers). Keeping every colour/tuning
    here means the palette, technique signatures, and quality budgets stay in
    one editable place so UI, gameplay, and VFX always agree.

    Scope:
      - Palette      (§8.2): deep blues/blacks/imperial purples, violet/indigo CE
      - CE aura      (§8.3): wisp colours, intensity curve, threshold breakout
      - Techniques   (§8.3): distinct colour + particle signature per move family
      - Black Flash  (§8.3): the feel hero — fracture / inversion / freeze params
      - Domain       (§8.4): overlay + particle field + lighting shift params
      - Combat feel  (§8.5): impact sparks, telegraph colours
      - Performance  (§8.6): Quality tiers + particle budgets (LOD-first)
]]

export type QualityTier = "High" | "Medium" | "Low"

local QualityBudget = {
    High = {
        AuraPartCount = 14,     -- CE wisp emitters rising off the body
        AuraWispPerEmit = 3,
        TechParticleCount = 40, -- per technique cast
        ImpactSparkCount = 26,  -- per impact
        DomainParticleCount = 90,
        TelegraphGlowCount = 3,
        ShakeMultiplier = 1.0,
    },
    Medium = {
        AuraPartCount = 9,
        AuraWispPerEmit = 2,
        TechParticleCount = 26,
        ImpactSparkCount = 16,
        DomainParticleCount = 55,
        TelegraphGlowCount = 2,
        ShakeMultiplier = 0.75,
    },
    Low = {
        AuraPartCount = 5,
        AuraWispPerEmit = 1,
        TechParticleCount = 14,
        ImpactSparkCount = 8,
        DomainParticleCount = 28,
        TelegraphGlowCount = 1,
        ShakeMultiplier = 0.5,
    },
}

local Atmosphere = {
    -- Performance-first (GDD §8.6). Override globally via SetAttribute on
    -- Lighting ("CEQuality" = "High"|"Medium"|"Low") or ServerStorage.
    Quality = "High" :: QualityTier,
    QualityBudget = QualityBudget,

    -- -----------------------------------------------------------------------
    -- §8.2 Palette  (deep blues / blacks / imperial purples, violet accents)
    -- -----------------------------------------------------------------------
    Palette = {
        Ambient        = Color3.fromRGB(26, 24, 48),  -- night ambient
        OutdoorAmbient = Color3.fromRGB(34, 30, 62),
        FogColor       = Color3.fromRGB(13, 11, 24),  -- moody night fog
        FogStart       = 40,
        FogEnd         = 320,
        -- CE signature accents
        CE             = Color3.fromRGB(150, 90, 255),    -- violet/indigo primary
        CEAccent       = Color3.fromRGB(240, 195, 255),   -- bright zenith
        DeepBlue       = Color3.fromRGB(55, 65, 130),
        ImperialPurple = Color3.fromRGB(96, 44, 148),
        -- Hub vs Hunt contrast (§8.2) — subconscious comfort/difficulty cue
        Hub = {
            AmbientTint    = Color3.fromRGB(150, 120, 80), -- warmer, calmer
            FogColor       = Color3.fromRGB(40, 32, 46),
            FogEnd         = 420,
            BrightBoost    = 1.15,   -- multiplicative Ambient brightness
            CcTint         = Color3.fromRGB(1.06, 0.97, 0.94),
            WarmLamp       = Color3.fromRGB(255, 178, 92),
        },
        Hunt = {
            AmbientTint    = Color3.fromRGB(52, 42, 110), -- cold, ominous
            FogColor       = Color3.fromRGB(6, 5, 16),
            FogEnd         = 260,
            BrightBoost    = 0.8,
            CcTint         = Color3.fromRGB(0.92, 0.9, 1.05),
            OminousLamp    = Color3.fromRGB(120, 40, 220),
        },
    },

    -- Time-of-day + weather (§8.2). AmbientClock overrides natural sun so the
    -- whole place stays a cursed night; TimeOfDay tweaks the violet moon tint.
    Time = {
        Enabled = true,
        StartHour = 21.0,       -- start of cycle
        CycleMinutes = 6.0,     -- full day-arc length in real minutes
        NightStart = 19.0,
        NightEnd = 6.0,
        RainChance = 0.25,      -- chance weather turns to rain on a cycle
    },

    -- -----------------------------------------------------------------------
    -- §8.3 Cursed Energy aura
    -- -----------------------------------------------------------------------
    CE = {
        AuraColor       = Color3.fromRGB(148, 84, 255),
        WispColor       = Color3.fromRGB(184, 124, 255), -- dark violet wisps
        WispColorLow    = Color3.fromRGB(96, 60, 170),   -- desaturated when low CE
        ThresholdFlashColor = Color3.fromRGB(235, 205, 255),
        ThresholdFlashDuration = 0.35,
        -- Aura intensity = f(current/max). Below BreakoutFrac it's a thin veil;
        -- at/above it the wisps surge and the breakout flash fires once.
        BreakoutFrac    = 0.9,
        BaseBrightness  = 0.25,
        AuraReactionTime = 0.12, -- lerp speed (seconds-ish scale)
    },

    -- -----------------------------------------------------------------------
    -- §8.3 Technique signatures (one colour + particle language per family)
    -- Each row maps a combat MoveId -> its signature. Client VFX reads this so
    -- every player reads each other's kit at a glance (legibility + spectacle).
    -- -----------------------------------------------------------------------
    Techniques = {
        -- Signature language:
        --   Slash = thin, fast, sharp streaks          (cutting)
        --   Burst = expanding sphere + shock ring       (heavy impact)
        --   Shard = jagged projectile shards            (ranged)
        --   Lunge = flowing ring // forward tracer      (gap-closer)
        --   Ring  = defensive ripple (parry/counter)    (utility)
        Light   = { Color = Color3.fromRGB(200, 170, 255), Signature = "Slash" },
        Heavy   = { Color = Color3.fromRGB(130, 70, 255),  Signature = "Burst" },
        Skill1  = { Color = Color3.fromRGB(90, 140, 255),  Signature = "Shard" }, -- Void Shard
        Skill2  = { Color = Color3.fromRGB(160, 60, 220),  Signature = "Lunge" }, -- Surge Lunge
        Counter = { Color = Color3.fromRGB(120, 220, 255), Signature = "Ring"  }, -- Parry
    },
    ImpactSparkColor = Color3.fromRGB(255, 226, 190), -- hot white-gold sparks

    -- -----------------------------------------------------------------------
    -- §8.3 Black Flash — THE feel hero
    -- -----------------------------------------------------------------------
    BlackFlash = {
        FractureColor      = Color3.fromRGB(0, 0, 0),      -- crack lines
        FractureGlow       = Color3.fromRGB(245, 220, 255),-- edge glow
        InversionColor     = Color3.fromRGB(1, 1, 1),      -- palette-invert flash
        FractureLines      = 18,
        InvertDuration     = 0.5,   -- full-screen inversion hold (freeze-frame)
        FreezeFrames       = 6,     -- extra render steps we hold the inversion
        FractureDecay      = 0.7,   -- crack fade seconds
        CenterFlashSize    = 2.0,   -- size of the impact core flash
    },

    -- -----------------------------------------------------------------------
    -- §8.4 Domain Expansion framework (shader overlay + particle field + light)
    -- Client controller exposes: Build(playerDomain, color) then Play/Stop.
    -- -----------------------------------------------------------------------
    Domain = {
        OverlayColor    = Color3.fromRGB(70, 30, 160),
        OverlayBright   = 0.32,     -- add this to Brightness during domain
        ParticleColor   = Color3.fromRGB(170, 110, 255),
        ParticleCount   = 90,       -- override by Quality budget
        FieldRadius     = 60,
        LiftTime        = 2.5,      -- seconds of "paint-over"
        HoldTime        = 6.0,      -- seconds the field persists (gameplay tunes)
        ClashShockColor = Color3.fromRGB(240, 210, 255),
        BambooShatter   = false,    -- reserved: real JJK domain cosmetic layers
    },

    -- -----------------------------------------------------------------------
    -- §8.5 Combat feel + spirit telegraph
    -- -----------------------------------------------------------------------
    Telegraph = {
        GlowColor    = Color3.fromRGB(255, 90, 60),    -- danger read
        IdleRim      = Color3.fromRGB(170, 100, 255),  -- idle cursed glow (rim)
        PhaseColor   = Color3.fromRGB(255, 80, 80),    -- boss enrage
        FlashTime    = 0.5,
        PulseSpeed   = 6.0,
    },
}

-- Helper: current quality budget for a tier (falls back to Quality field).
function Atmosphere:GetBudget(): typeof(QualityBudget.High)
    local tier = self.QualityBudget[self.Quality]
    if tier then
        return tier
    end
    return self.QualityBudget.High
end

return Atmosphere
