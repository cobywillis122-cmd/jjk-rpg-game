# Cursed Domain — MVP Prototype (Rojo + Knit)

Architecture scaffolding for the Cursed Domain Roblox RPG MVP prototype.
This is **architecture only** — combat/gameplay mechanics are the responsibility
of the gameplay scripter, building on top of what is here.

Design source of truth: [`/home/team/shared/game-design-document.md`](../game-design-document.md),
especially §9 (MVP Scope) and §3 (Progression), §4 (Combat), §5 (Techniques).

---

## What's here

```
cursed-domain-prototype/
├── default.project.json     # Rojo project config (source of truth)
├── rojo.json                # symlink -> default.project.json (harmless alias)
├── .gitignore
├── README.md
├── ARCHITECTURE.md          # how the framework is wired (READ THIS FIRST)
└── src/
    ├── ReplicatedStorage/
    │   ├── Packages/        # VENDORED framework (Knit v1.7 + Comm + Signal + Option + Promise)
    │   └── Shared/          # game shared modules (both realms can require)
    │       ├── Config/      #   tuning data: GameConfig, Stats, Grades, Techniques, Training, CursedEnergy
    │       ├── Types.luau   #   cross-realm type contracts
    │       ├── Util/        #   helpers (WaitFor)
    │       └── Gameplay/    #   gameplay-scripter shared modules (empty)
    ├── ServerScriptService/ # SERVER-ONLY (not replicated to clients)
    │   ├── Bootstrap.server.luau
    │   └── Services/        # Knit services (PlayerData, Grade, Training, CursedTechnique, CursedEnergy, Combat, Hunting)
    ├── StarterPlayer/
    │   └── StarterPlayerScripts/
    │       ├── Bootstrap.client.luau
    │       └── Controllers/ # Knit controllers (HUD, Combat, Camera)
    ├── StarterGui/          # static UI (UI/UX designer)
    ├── StarterPack/         # reserved
    ├── ReplicatedFirst/     # load screens
    ├── Workspace/           # world: Environment/ + World/
    └── Lighting/            # atmosphere (technical artist)
```

---

## Quick start (Roblox developer)

1. Install **Rojo** (`rojo serve` from this folder in a terminal, plus the
   Roblox Studio **Rojo plugin** pointing at this project).
2. Play Solo (or edit in Studio) — Knit starts automatically:
   - Server: `ServerScriptService/Bootstrap.server.luau`
   - Client: `StarterPlayer/StarterPlayerScripts/Bootstrap.client.luau`
3. Add a service → drop a `.luau` ModuleScript in `ServerScriptService/Services/`
   and it registers on next sync (no manual wiring).
4. Add a controller → drop a `.luau` ModuleScript in
   `StarterPlayerScripts/Controllers/`.

> **Naming gotcha (important):** Knit services/controllers are **ModuleScripts**
> (plain `.luau`), NOT `.server.luau`/`.client.luau`. Those suffixes make regular
> Scripts that cannot be `require`d by `Knit.AddServices`. Client/server
> separation comes from the **folder location**, not the file suffix. Only the
> two bootstraps use `.server.luau` / `.client.luau`.

## Dependencies

`Packages/` is **vendored and self-contained** — no package manager needed to run.
The framework closure is:

| Package         | Version | Source |
|-----------------|---------|--------|
| `Knit`          | 1.7.0   | Sleitnick/Knit |
| `Comm`          | 1.0.1   | Sleitnick/RbxUtil (modules/comm) |
| `Signal`        | 2.0.3   | Sleitnick/RbxUtil |
| `Option`        | 1.0.5   | Sleitnick/RbxUtil |
| `Promise`       | 4.0.0   | evaera/roblox-lua-promise |

Each package folder has an `init.luau`/`init.lua`, so Rojo consolidates it into a
single ModuleScript (exactly how Knit's relative requires expect it). See
`ARCHITECTURE.md` → "Vendored packages" for how to update them.
