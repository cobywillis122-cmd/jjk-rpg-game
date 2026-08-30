# Lighting (technical artist)

Rojo maps this folder into Lighting. Owns the *global, replicated* atmospheric
base for Cursed Domain (GDD §8.2).

## Structure

- **`Atmosphere.server.luau`** — server lighting manager. Applied once, then
  lives on the `Lighting` service for the whole server:
  - Dark Tokyo-night palette: deep blues / blacks / imperial purples + violet/indigo
    CE accents.
  - Moodgy night fog, volumetric `Atmosphere` child, color-correction grade,
    bloom for the violet accents.
  - Time-of-day + weather loop (violet moonlight, random rain). Stays a cursed
    night regardless of the studio sun.
  - **Safe-hub vs hunted-zone contrast**: reads `Workspace/Environment/Environment_Zones`
    parts (attribute `Zone = "Hub" | "Hunt"`) and lerps global lighting to the
    matching preset — Hub is warmer/calmer, hunt is cold/ominous. Falls back to a
    distance heuristic around the default spawn if no markers are placed.

## Markers (env artists)

To define zones precisely, drop transparent parts under
`Workspace/Environment/Environment_Zones` and set the `Zone` attribute:
- `Zone = "Hub"`  → warm, brighter, calmer fog
- `Zone = "Hunt"` → cold/ominous, darker, denser fog

The server author creates default Hub + Hunt markers on first run if none exist.

## Wiring notes

- All lighting constants, presets, and the `CEQuality` override live in
  `Shared/Config/Atmosphere.luau` (single source of truth).
- The server sets `Lighting:SetAttribute("CEQuality", ...)`; the client VFX layer
  reads it to pick its quality budget (High/Medium/Low, §8.6).
- Lighting is one replicated service, so zone contrast is a server-driven global
  lerp — fine for the single-player MVP. Multi-zone-per-server lighting would need
  a per-region post-processing solution later.
