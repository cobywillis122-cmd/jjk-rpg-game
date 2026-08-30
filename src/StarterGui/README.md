# StarterGui (client-side UI)

Rojo maps this folder into `StarterGui`. It is cloned into every player's
`PlayerGui`.

## How the UI is built (important)

This prototype builds its UI **from code** (`UI/` ModuleScripts + one LocalScript),
not from Studio-authored `.rbxmx` files. This keeps the whole interface versionable
and consistent, and lets `HUDController` drive it while the presentation lives here
(the ARCHITECTURE rule: *server owns truth, client owns presentation*).

| File | Rojo class | Role |
|------|-----------|------|
| `UIRoot.client.luau` | LocalScript | Builds all screens into PlayerGui, wires the HUB + promotion overlay |
| `UI/Theme.luau` | ModuleScript | Single source of truth: dark-supernatural palette + GUI constructors |
| `UI/CombatHUD.luau` | ModuleScript | In-combat HUD (`BasicHUD`) |
| `UI/MainMenu.luau` | ModuleScript | Awaken / spawn title screen |
| `UI/TrainingUI.luau` | ModuleScript | Daily training station panel |
| `UI/ShopUI.luau` | ModuleScript | Cosmetics shop (Pattern B) |
| `UI/BattlePassUI.luau` | ModuleScript | Battle pass tracker + convenience gamepasses |
| `UI/GradeUI.luau` | ModuleScript | Promotion / rank-up overlay |

Each screen module exports a `Build(playerGui)` that returns the created ScreenGui
(plus a `State` handle where useful: e.g. `TrainingUI` returns `.Refresh`).

## Panel → HUDController element contract

`HUDController` (in StarterPlayerScripts) *drives* the `BasicHUD` built by
`UI/CombatHUD` by name. **Do not rename these** — the controller finds them with a
recursive descendant search and pushes live service signals in:

- `BasicHUD/HealthBar/Fill` — Frame, HUDController sets `Size.X` = HP fraction
- `BasicHUD/CeBar/Fill` — Frame, HUDController sets `Size.X` = CE fraction
- `BasicHUD/ComboMeter` — TextLabel, HUDController sets `Text` (`x2.5`) + color
- `BasicHUD/GradeLabel` — TextLabel, HUDController sets `Text` to the grade name
- `BasicHUD/TechniqueTray/{Light,Heavy,Skill1,Skill2,Counter}` — tray slots
- `BasicHUD/BlackFlashFlash` — Frame, shown briefly on a Black Flash

Everything else in `BasicHUD` is cosmetic (driven only by signals). The technique
tray is static — move names + CE costs come from `Config.Techniques`.

## Adding a screen

1. Add a `UI/<Name>.luau` ModuleScript exporting `Build(playerGui)`.
2. Build it in `UIRoot.client.luau` and hang it off a HUB button if it's a modal.
3. Keep the palette consistent by pulling colours/fonts from `UI/Theme`.

## Mobile-first + performance

- All sizing uses Scale/relative units and thumb-sized tappable targets.
- No per-frame loops in the UI — live values are pushed in via service signals,
  so nothing redraws unless a value actually changes.
