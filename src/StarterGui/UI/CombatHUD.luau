--!strict
--[[
    CombatHUD.luau (client ModuleScript)
    ------------------------------------
    Builds the in-combat HUD (GDD §4, MVP #7): Health bar, CE bar, combo
    ("Flowing Combo") meter, technique tray with CE costs, grade badge and the
    Black Flash full-screen flash overlay.

    ELEMENT CONTRACT (HUDController drives these by name from PlayerGui):
      BasicHUD/HealthBar/Fill     - width-fill frame (0..1 scale)
      BasicHUD/CeBar/Fill         - width-fill frame (0..1 scale)
      BasicHUD/ComboMeter         - TextLabel, HUDController sets Text + color
      BasicHUD/GradeLabel         - TextLabel, HUDController sets Text (grade)
      BasicHUD/TechniqueTray/{Light,Heavy,Skill1,Skill2,Counter}
      BasicHUD/BlackFlashFlash    - full-screen Frame shown on Black Flash
    Do not rename these. Everything else here is decoro driven by signals only.

    Performance: no per-frame work. All live values are pushed in via signals
    (HealthChanged / CeChanged / CombatEvent) by HUDController.
]]

local Theme = require(script.Parent.Theme)
local Techniques = require(game:GetService("ReplicatedStorage").Shared.Config.Techniques)

local P = Theme.Palette
local F = Theme.Fonts

local function pad(props: { [string]: any }?): { [string]: any }
    return props or {}
end

-- ---------------------------------------------------------------------------
local CombatHUD = {}

--- A reusable horizontal resource bar (name -> outer frame).
local function buildBar(
    parent: Instance,
    -- bar (outer) name; the fill child must be named "Fill"
    barName: string,
    fillColor: Color3,
    fillTo: Color3,
    label: string
)
    local bar = Theme.frame(barName, pad({
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(0.62, 0, 0.028, 0),
        BackgroundColor3 = P.Background2,
        BorderSizePixel = 0,
        ZIndex = 2,
    }), parent)
    -- subtle top sheen + bottom edge
    Theme.corner(0.5, bar)
    Theme.stroke(P.Stroke, 1, 0, bar)
    Theme.gradient(P.Background2, Color3.fromRGB(15, 12, 32), 90, nil, bar)

    local fill = Theme.frame("Fill", pad({
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0), -- HUDController overwrites the X scale
        BackgroundColor3 = fillColor,
        BorderSizePixel = 0,
        ZIndex = 3,
    }), bar)
    Theme.corner(0.5, fill)
    Theme.gradient(fillColor, fillTo, 90, nil, fill)

    -- left tag label (e.g. "HP" / "CE")
    Theme.label(label .. "_Tag", label, pad({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 12, 0.5, 0),
        Size = UDim2.new(0, 26, 0, 14),
        Text = label,
        Font = F.Bold,
        TextSize = 9,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }), bar)

    return bar
end

--- Technique tray slot.
local function buildSlot(tray: Instance, moveId: string, displayName: string, ceCost: number)
    local slot = Theme.frame(moveId, pad({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }), tray)
    Theme.corner(0.18, slot)
    Theme.stroke(P.Stroke, 1, 0.2, slot)

    -- icon area
    local icon = Theme.frame("Icon", pad({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 12),
        Size = UDim2.new(0.7, 0, 0, 26),
        BackgroundColor3 = P.VioletDark,
        BorderSizePixel = 0,
        ZIndex = 3,
    }), slot)
    Theme.corner(0.5, icon)
    Theme.stroke(P.StrokeBright, 1, 0.4, icon)

    local nameLbl = Theme.label("Label", displayName, pad({
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 3),
        Size = UDim2.new(1, -4, 0, 12),
        Font = F.SemiBold,
        TextSize = 9,
        TextColor3 = P.OnSurface,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
        TextWrapped = true,
    }), slot)

    local costLbl = Theme.label("CeCost", tostring(ceCost), pad({
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -3),
        Size = UDim2.new(1, 0, 0, 12),
        Font = F.Bold,
        TextSize = 9,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
    }), slot)

    -- safe refs for a future cooldown/scarcity tint
    slot:SetAttribute("CeCost", ceCost)
    slot:SetAttribute("MoveId", moveId)
    -- keep a reference on the label for the scripter to tint
    slot:SetAttribute("Ready", true)
    return { Slot = slot, Name = nameLbl, Cost = costLbl, Icon = icon }
end

--- Main entry: build the full BasicHUD ScreenGui.
function CombatHUD.Build(playerGui: Player): ScreenGui
    local ui = Theme.new("ScreenGui", "BasicHUD", {
        ResetOnSpawn = false,
        IgnoreGuiInset = false,
        DisplayOrder = 100,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ui.Parent = playerGui

    -- ------------------------------------------------------------------
    -- Grade badge (top-left) — driven by HUDController via GradeLabel.
    -- ------------------------------------------------------------------
    local gradeBadge = Theme.frame("GradeBadge", pad({
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 14, 0, 14),
        Size = UDim2.new(0, 0, 0, 26),
        BackgroundColor3 = P.Background2,
        BorderSizePixel = 0,
        ZIndex = 3,
        AutomaticSize = Enum.AutomaticSize.X,
    }), ui)
    Theme.corner(0.5, gradeBadge)
    Theme.stroke(P.Imperial, 1, 0.2, gradeBadge)
    Theme.gradient(P.Background2, P.Background, 90, nil, gradeBadge)

    Theme.label("GradeLabel", "Grade 4", pad({
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 16),
        Font = F.Bold,
        TextSize = 13,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 4,
        AutomaticSize = Enum.AutomaticSize.X,
    }), gradeBadge)
    -- modest horizontal padding via a transparent pad frame
    local padL = Theme.frame("Pad", pad({
        Size = UDim2.new(0, 14, 1, 0),
        BackgroundTransparency = 1,
    }), gradeBadge)

    -- ------------------------------------------------------------------
    -- Resource bars (bottom-center, stacked) + combo meter.
    -- HealthBar / CeBar / ComboWrap are DIRECT children of BasicHUD so
    -- HUDController can find them by name (HealthBar, CeBar, ComboMeter).
    -- ------------------------------------------------------------------

    -- HP bar (lowest)
    local hpBar = buildBar(ui, "HealthBar", P.Danger, Color3.fromRGB(120, 20, 34), "HP")
    hpBar.AnchorPoint = Vector2.new(0.5, 1)
    hpBar.Position = UDim2.new(0.5, 0, 1, -46)
    hpBar.Size = UDim2.new(0.68, 0, 0.03, 0)

    -- CE bar (above HP)
    local ceBar = buildBar(ui, "CeBar", P.Violet, P.VioletDark, "CE")
    ceBar.AnchorPoint = Vector2.new(0.5, 1)
    ceBar.Position = UDim2.new(0.5, 0, 1, -70)
    ceBar.Size = UDim2.new(0.68, 0, 0.028, 0)

    -- Combo meter sits above the CE bar.
    local comboWrap = Theme.frame("ComboWrap", pad({
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -96),
        Size = UDim2.new(0.68, 0, 0, 22),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }), ui)

    Theme.label("FlowingCombo", "F L O W I N G   C O M B O", pad({
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 10),
        Font = F.Bold,
        TextSize = 8,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
        TextTransparency = 0.35,
    }), comboWrap)

    -- ComboMeter — HUDController sets Text ("x2.5") and TextColor3.
    Theme.label("ComboMeter", "x1.0", pad({
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(1, 0, 0, 15),
        Font = F.SemiBold,
        TextSize = 14,
        TextColor3 = P.White,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
    }), comboWrap)

    -- ------------------------------------------------------------------
    -- Technique tray (bottom center)
    -- ------------------------------------------------------------------
    local tray = Theme.frame("TechniqueTray", pad({
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -96),
        Size = UDim2.new(0.62, 0, 0.085, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
    }), ui)

    local tech = Techniques.CATALOG["Curse_Fist"]
    local moves = tech and tech.Moves or {}
    local order = { "Light", "Heavy", "Skill1", "Skill2", "Counter" }
    for i = 1, #order do
        local moveId = order[i]
        local mv = moves[moveId]
        local displayName = if mv then mv.Name else moveId
        local ceCost = if mv then mv.CeCost else 0
        -- Each slot frame is named by MoveId directly under TechniqueTray so it
        -- keeps the original contract (TechniqueTray/Light, /Heavy, ...).
        local slotEntry = buildSlot(tray, moveId, displayName, ceCost)
        slotEntry.Slot.AnchorPoint = Vector2.new(0.5, 0.5)
        slotEntry.Slot.Position = UDim2.new(i / (#order + 1), 0, 0.5, 0)
        slotEntry.Slot.Size = UDim2.new(1 / (#order + 1.2), 0, 1, 0)
    end

    -- ------------------------------------------------------------------
    -- Top-right: menu + shop shortcut buttons (non-intrusive hooks).
    -- ------------------------------------------------------------------
    local quick = Theme.frame("MenuButtonWrap", pad({
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 14),
        Size = UDim2.new(0.30, 0, 0, 34),
        BackgroundTransparency = 1,
        ZIndex = 5,
    }), ui)
    local qList = Theme.list("Horizontal", 8, quick)

    local menuBtn = Theme.button("OpenMenuButton", "☰ MENU", pad({
        Size = UDim2.new(0.5, 0, 1, 0),
        BackgroundColor3 = P.Background2,
        TextColor3 = P.OnSurface,
        TextSize = 11,
        Font = F.Bold,
        LayoutOrder = 1,
    }), quick)
    Theme.corner(0.5, menuBtn)
    Theme.stroke(P.Stroke, 1, 0.2, menuBtn)
    Theme.gradient(P.Background2, P.Background, 90, nil, menuBtn)

    local shopBtn = Theme.button("OpenShopButton", "⛃ SHOP", pad({
        Size = UDim2.new(0.5, 0, 1, 0),
        BackgroundColor3 = P.Background2,
        TextColor3 = P.Accent,
        TextSize = 11,
        Font = F.Bold,
        LayoutOrder = 2,
    }), quick)
    Theme.corner(0.5, shopBtn)
    Theme.stroke(P.Imperial, 1, 0.2, shopBtn)

    -- ------------------------------------------------------------------
    -- Black Flash full-screen overlay (hidden). HUDController toggles it.
    -- ------------------------------------------------------------------
    local flash = Theme.frame("BlackFlashFlash", pad({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.White,
        BackgroundTransparency = 1,
        ZIndex = 20,
    }), ui)

    -- Low-HP + CE empty vignette (static frames; drivers can toggle)
    Theme.frame("DamageVignette", pad({
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Danger,
        BackgroundTransparency = 1,
        ZIndex = 6,
    }), ui)

    return ui
end

return CombatHUD
