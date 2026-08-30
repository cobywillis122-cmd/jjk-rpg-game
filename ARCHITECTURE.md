# Cursed Domain — Architecture Guide

This document describes how the prototype is wired so the **gameplay scripter**
and **technical artist** can build immediately without refactoring the skeleton.

---

## 1. Framework: Rojo + Knit

- **Rojo** turns `default.project.json` + `src/` into a live Roblox place
  (watch mode via `rojo serve` + Studio plugin).
- **Knit** provides the service/controller pattern and client↔server messaging
  (remote functions/signals/properties with zero manual RemoteEvent wiring).

### Realms

| Realm  | Location in `src/`              | Replicated? | What lives here |
|--------|---------------------------------|-------------|-----------------|
| Server | `ServerScriptService/`          | No          | Services (authoritative game logic) |
| Client | `StarterPlayer/StarterPlayerScripts/` | Players only | Controllers (input, cameras, UI driving) |
| Shared | `ReplicatedStorage/Shared/`     | Yes         | Data/config/types both sides require |

Rule of thumb: **server owns truth, client owns presentation.** Any gameplay
state that matters (CE, damage, grades, mastery) is computed/held server-side and
mirrored to the client via services. Never trust client input for authority.

---

## 2. Services (server)

Each file is a Knit service created with `Knit.CreateService`. Required from
`Bootstrap.server.luau` via `Knit.AddServices(Services)`.

| Service | Responsibility | GDD hook |
|---------|----------------|----------|
| `PlayerDataService` | profile lifecycle + DataStore load/save, `GetProfile(player)` | §3.2, persistence |
| `GradeService` | grade ladder, promotion request/execute, `GradeChanged` signal | §3.1, MVP #5 |
| `TrainingService` | bounded daily training → technique/stat points | §2.2, §3.2, MVP #3 |
| `CursedTechniqueService` | technique acquisition + mastery; authoritative moveset data | §5, MVP #2 |
| `CursedEnergyService` | CE ceiling/regen/"cursed flow", spend/gain authority | §4.1, MVP #6 |
| `CombatService` | move pipeline, combo multiplier, Black Flash window | §4.2, §4.3, MVP #2/#6 |
| `HuntingService` | spirit types registry, zone lifecycle, boss trigger | §4.5, §6, MVP #4 |

Services access each other via `Knit.GetService("X")` (set once in `KnitInit`).

### Client-exposed API pattern

```lua
local Service = Knit.CreateService {
  Name = "MyService",
  Client = {
    DoThing = Knit.CreateRemoteFunction(),
    ThingChanged = Knit.CreateSignal(),
  }
}
function Service.Client:DoThing(player) ... return value end
function Service:ServerSideMethod(player) ... end
```

- Remote functions return a value to the caller (client passes `player` implicitly).
- Signals fire to one player (`:Fire(player, ...)`) or all (`:FireAll(...)`).

---

## 3. Controllers (client)

Each file is `Knit.CreateController`, loaded from `Bootstrap.client.luau` via
`Knit.AddControllers(Controllers)`.

| Controller | Responsibility |
|-----------|----------------|
| `HUDController` | builds/drives Basic UI (health, CE bar, combo, technique tray) — MVP #7 |
| `CombatController` | input → move actions, calls `CombatService:RequestMove` |
| `CameraController` | camera shake / kick / hit-stop feel hooks |

Controllers reach services with `Knit.GetService("MyService")` and call
`MyService:DoThing(...)` (returns a Promise) or listen to `MyService.Signal`.

---

## 4. Shared modules (`ReplicatedStorage/Shared/`)

| Module | Purpose |
|--------|---------|
| `Config/GameConfig.luau` | high-level tuning + instance location helpers + feature toggles |
| `Config/Stats.luau` | the four core stats + scaling (§3.2) |
| `Config/Grades.luau` | the grade ladder data (§3.1) |
| `Config/Techniques.luau` | technique catalog + mastery track + moveset contract (§5, §4.2) |
| `Config/Training.luau` | daily session cap & rewards (§2.2) |
| `Config/CursedEnergy.luau` | CE regen / flow / Black Flash tuning (§4.1, §4.3) |
| `Types.luau` | shared type contracts (PlayerProfile, CombatContext, MoveResult) |
| `Util/WaitFor.luau` | safe `WaitForChild` helpers |
| `Gameplay/` | gameplay-scripter shared modules (empty, ready for use) |

**Data lives here, logic lives in services.** Both realms read the same config so
UI (CE bar fill, tray labels) and server (damage, costs) always agree.

---

## 5. Where each MVP requirement hooks in

| MVP item (GDD §9) | Server hook | Client hook |
|-------------------|-------------|-------------|
| 1. Awaken/Hub/Tutorial + trainer NPC | `HuntingService.SpawnZone` / world prefabs in `Workspace/World/`; dialog = scripter | `HUDController` awaken splash |
| 2. One full Cursed Technique + moveset | `CursedTechniqueService` (data) → `CombatService.ExecuteMove` | `CombatController` input → moves; tray in `HUDController` |
| 3. Training station (bounded daily) | `TrainingService` | station UI (scripter/HUD) |
| 4. Hunting zone + spirits + boss | `HuntingService` (spirit types, zone) | — |
| 5. Grade ladder 4→3 + trial | `GradeService` (trial = scripter) | rank UI + `GradeChanged` |
| 6. CE + Black Flash | `CursedEnergyService` + `CombatService` Black Flash | CE bar + flash VFX (artist) |
| 7. Basic UI | — | `HUDController` |

---

## 6. Style & conventions

- Luau strict mode (`--!strict`) everywhere. Favour explicit types on exports.
- Server-authoritative gameplay; client never decides damage/costs.
- New mechanics = new service/controller, not global scripts scattered around.
- Use `Shared/Config/*` for tuning so values are tweakable in one place.

---

## 7. Vendored packages (updating them)

`Packages/` is committed source. To update a framework later:
1. Re-clone the upstream repo (see README dependency table) at the new tag.
2. Copy the same files/folders into the package folder, keeping `init.luau`/`init.lua`.
3. Verify the relative `require` closure is intact:
   - `Knit` needs siblings `Promise` + `Comm` in `Packages/`.
   - `Comm` needs siblings `Signal` + `Option` + `Promise` in `Packages/`.

Do **not** rename/restructure these folders — Knit's internal relative requires
assume this exact sibling layout.

---

## 8. Known TODOs / ownership

- `CombatService`: hit detection, damage math, combo increment, Black Flash wiring.
- `GradeService`: actual trial arena + mid-spirit fight (scripter).
- `HuntingService`: spirit AI + zone spawner (scripter); spirit models/VFX (artist).
- `HUDController`: real UI components + live HP (UI/UX designer + scripter).
- `CameraController`: real shake/kick/hit-stop math (scripter + artist).
- `Lighting`/`Workspace/Environment`: atmospheric assets (technical artist, §8).
