# VFX — Cursed-Energy Atmosphere & Effects (technical artist)

Client-side visual identity for Cursed Domain. Everything here is presentation-only;
**server owns truth** (CE, damage, telegraphs), the client reads Knit signals and
renders the spectacle. Maps to GDD §8.

## Files

| File | GDD | What it does |
|------|-----|--------------|
| `VFXCommon.luau` | §8.6 | Shared toolkit: quality budget, cached particle/ring/glow factories, colour ramps. Single place tuning lives. |
| `CE_Aura.client.luau` | §8.3 | Dark violet wisps off the body, intensity tied to CE level; **threshold-breakout flash** at domain-ready CE. |
| `TechniqueVFX.client.luau` | §8.3 | Distinct colour + particle signature per move (Slash/Burst/Shard/Lunge/Ring) + impact sparks. |
| `BlackFlashVFX.client.luau` | §8.3 | THE feel hero: screen fracture (Drawing cracks), palette-inversion CC grade, impact-core pop. Camera hit-stop/shake already wired in `CameraController`. |
| `SpiritTelegraphVFX.client.luau` | §4.5/§8.5 | Readable glow tells on cursed spirits (idle rim + bright telegraph pulse). |
| `DomainExpansion.luau` | §8.4 | Domain-capstone framework: shader overlay + swirl/rising particle field + lighting shift + vignette "paint-over". |
| `DomainExpansion.client.luau` | §8.4 | Loads the framework; runs the optional auto-demo. |

## How it hooks in (do not fight these)

- **CE aura** ← `CursedEnergyService.CeChanged(current, max)` + initial `:GetCe()`.
- **Technique / Black Flash / impact** ← `CombatService.CombatEvent(result)`:
  uses `MoveId`, `HitLanded`, `BlackFlash`.
- **Telegraphs** ← server sets replicated attributes on each spirit model:
  `Telegraph` (bool), `TelegraphColor` (Color3), plus `SpiritColor/Id/Tier`
  (added in `HuntingService` build/hook — read-only here).
- **Camera feel** (hit-stop, shake, Black Flash freeze) already handled by
  `CameraController` — VFX adds the screen-space layer on top; nothing to rewire.

## Performance first (§8.6)

- Every effect reads `VFXCommon:GetBudget()`, driven by the global `CEQuality`
  attribute on `Lighting` (`High`/`Medium`/`Low`) set by the server atmosphere
  script. Toggle in `Shared/Config/Atmosphere.luau`.
- Particle emitters emit in short pulses and are destroyed after their lifetime;
  no per-frame instance churn, no held task.delay leaks (coalesced scheduler).
- Drawing-based fracture only creates lines while a Black Flash is active.

## For the gameplay scripter (domain hookup)

Real domain turns aren't wired to a service yet (MVP stretch). To drive one once
a `DomainService` exists, require the module and call:

```lua
local Domain = require(game.StarterPlayer.StarterPlayerScripts.VFX.DomainExpansion)
Domain:Play(domainColor)   -- domainColor = Color3, defaults to domain violet
Domain:Stop()
```

The auto-preview demo runs when `Domain.DemoEnabled = true` and every
`Domain.DemoEvery` seconds — set both to `false`/`0` before shipping.
