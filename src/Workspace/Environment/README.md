# Environment (technical artist)

Runtime environment helpers and VFX anchors for Cursed Domain (GDD §8.2).

## Structure

- **`Environment_Zones/`** — created at runtime by `Lighting/Atmosphere.server.luau`.
  Holds `Hub` and `HuntingZone` marker parts (attribute `Zone = "Hub" | "Hunt"`)
  that drive the warm-hub vs cold-hunt lighting contrast. Env artists can place
  their own markers here to refine the regions; the server seeds defaults if none
  exist.
- **`VFX/`** — a runtime `Folder` under `Workspace` where the client VFX layer
  spawns its pooled effects (sparks, rings, glows, domain volumes). Not editor
  assets — created and cleaned up by script.

## Related

- World baseplates (Hub, TrainingStation, HuntingZone) live in `World/`.
- The full client VFX suite lives in
  `StarterPlayer/StarterPlayerScripts/VFX/` (see its README).
