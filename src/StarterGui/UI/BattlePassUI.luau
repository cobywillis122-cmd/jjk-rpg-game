--!strict
--[[
    BattlePassUI.luau (client ModuleScript)
    ---------------------------------------
    Battle / event pass tracker + convenience gamepass prompts (GDD §7.1,
    Pattern B ONLY). Free track is generous; the paid track is cosmetics +
    convenience only (marketing-gold titles/skins/emotes). Convenience gamepasses
    are permanent QoL and NEVER grant power in PvP.

    No commerce backend in MVP — these are discoverable, non-pressuring UI hooks.
]]

local Theme = require(script.Parent.Theme)
local P = Theme.Palette
local F = Theme.Fonts

local BattlePassUI = {}

-- Placeholder reward rows per track (cosmetic + convenience only).
local FREE = {
    { "Curse Fist Color: Iron", false },
    { "Title: Spirit Caller", false },
    { "Aura: Dusk Veil", false },
}
local PREMIUM = {
    { "Skin: Void Pilgrim", false },
    { "Emote: Warp Slash", false },
    { "Exp Booster (Cosmetic QoL)", true },
    { "Title: Heir of Darkness", false },
    { "Fast-Travel Sigil (Convenience)", true },
}

--- A reward row with a title and a "COST" / "CONV." badge.
local function rewardRow(parent: Instance, text: string, convenience: boolean, layoutOrder: number)
    local row = Theme.frame("RewardRow", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, -8, 0, 28),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 3,
        LayoutOrder = layoutOrder,
    }, parent)
    Theme.corner(0.14, row)

    Theme.label("Text", text, {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        Size = UDim2.new(0.72, 0, 0, 16),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.OnSurface,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        ClipsText = true,
    }, row)

    local badgeTxt = if convenience then "CONVENIENCE" else "COSMETIC"
    local badgeColor = if convenience then P.DeepBlue else P.VioletDark
    Theme.label("Badge", badgeTxt, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.new(0, 0, 0, 16),
        Font = F.Bold,
        TextSize = 8,
        TextColor3 = P.Accent,
        BackgroundColor3 = badgeColor,
        AutomaticSize = Enum.AutomaticSize.X,
    }, row)
    Theme.corner(0.5, row:WaitForChild("Badge"))
end

function BattlePassUI.Build(playerGui: Player): { any }
    local ui = Theme.new("ScreenGui", "BattlePassUI", {
        ResetOnSpawn = false,
        IgnoreGuiInset = false,
        DisplayOrder = 60,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ui.Parent = playerGui
    ui.Enabled = false

    local backdrop = Theme.button("Backdrop", "", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Background,
        BackgroundTransparency = 0.55,
        ZIndex = 1,
        Text = "",
    }, ui)

    local panel = Theme.frame("Panel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.92, 0, 0.85, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, ui)
    Theme.corner(0.03, panel)
    Theme.stroke(P.Gold, 1, 0.4, panel)
    Theme.gradient(P.Panel, P.Background, 100, nil, panel)

    local header = Theme.frame("Header", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 46),
        BackgroundColor3 = P.PanelLight,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, panel)
    Theme.corner(0.03, header)
    Theme.stroke(P.Gold, 1, 0.4, header)
    Theme.label("HeaderTitle", "ECHO PASS — SEASON I", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 14, 0.5, 0),
        Size = UDim2.new(0.6, 0, 0, 20),
        Font = F.Black,
        TextSize = 17,
        TextColor3 = P.Gold,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, header)

    local closeBtn = Theme.button("CloseButton", "✕", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.new(0, 34, 0, 30),
        BackgroundColor3 = P.Background2,
        TextColor3 = P.OnSurface,
        TextSize = 15,
    }, header)
    Theme.corner(0.5, closeBtn)
    closeBtn.MouseButton1Click:Connect(function()
        ui.Enabled = false
    end)

    local body = Theme.frame("Body", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 46),
        Size = UDim2.new(1, 0, 1, -46),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, panel)

    -- Level progress bar.
    local progressRow = Theme.frame("Progress", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 10),
        Size = UDim2.new(0.94, 0, 0, 36),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, body)
    Theme.label("LevelLabel", "PASS LEVEL 7", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.Bold,
        TextSize = 11,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, progressRow)
    local bar = Theme.frame("Bar", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 16),
        Size = UDim2.new(1, 0, 0, 12),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, progressRow)
    Theme.corner(0.5, bar)
    Theme.stroke(P.Gold, 1, 0.4, bar)
    local fill = Theme.frame("BarFill", {
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(0.36, 0, 1, 0),
        BackgroundColor3 = P.Gold,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, bar)
    Theme.corner(0.5, fill)
    Theme.gradient(P.Gold, P.Imperial, 90, nil, fill)

    -- Two reward columns.
    local cols = Theme.frame("Cols", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 56),
        Size = UDim2.new(0.94, 0, 0, 0),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, body)

    local function buildColumn(x: number, title: string, rows: { any }, color: Color3)
        local col = Theme.frame("Col_" .. title, {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(x, 0, 0, 0),
            Size = UDim2.new(0.48, 0, 0, 0),
            BackgroundColor3 = P.Background2,
            BorderSizePixel = 0,
            AutomaticSize = Enum.AutomaticSize.Y,
            ZIndex = 3,
        }, cols)
        Theme.corner(0.04, col)
        Theme.stroke(color, 1, 0.35, col)
        local titleLbl = Theme.label("TitleLbl", title, {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 8),
            Size = UDim2.new(1, 0, 0, 18),
            Font = F.Black,
            TextSize = 13,
            TextColor3 = color,
            TextXAlignment = Enum.TextXAlignment.Center,
            BackgroundTransparency = 1,
        }, col)
        local list = Theme.list("Vertical", 4, col)
        list.Padding = UDim.new(0, 4)
        list.HorizontalAlignment = Enum.HorizontalAlignment.Center
        list.VerticalAlignment = Enum.VerticalAlignment.Top
        for i, row in ipairs(rows) do
            rewardRow(col, row[1], row[2], i)
        end
        -- manual column fix-up: force title at top and rows below within a fixed stack
        return col
    end

    -- (AutomaticSize for the two columns; the stack is laid top-down from y=0)
    -- We use simple AutoSize + re-parent under cols; heights computed live.
    local freeCol = buildColumn(0.26, "FREE TRACK", FREE, P.DeepBlue)
    local premCol = buildColumn(0.74, "PREMIUM TRACK", PREMIUM, P.Gold)

    -- Premium upsell + convenience gamepass hooks.
    local upsell = Theme.frame("Upsell", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.30, 0),
        Size = UDim2.new(0.94, 0, 0, 0),
        BackgroundTransparency = 1,
        ZIndex = 3,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, body)
    Theme.list("Vertical", 8, upsell)

    Theme.label("UpsellTitle", "PREMIUM PASS — cosmetics + convenience only", {
        Size = UDim2.new(1, 0, 0, 18),
        Font = F.Bold,
        TextSize = 13,
        TextColor3 = P.Gold,
        BackgroundTransparency = 1,
    }, upsell)

    local premBtn = Theme.button("UnlockPassButton", "UNLOCK PREMIUM — 800 R$", {
        Size = UDim2.new(0.8, 0, 0, 42),
        BackgroundColor3 = P.Imperial,
        TextColor3 = P.White,
        TextSize = 14,
        Font = F.Black,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, upsell)
    Theme.corner(0.5, premBtn)
    Theme.stroke(P.Gold, 1, 0.2, premBtn)
    Theme.gradient(P.Imperial, P.VioletDark, 90, nil, premBtn)
    premBtn.MouseButton1Click:Connect(function()
        premBtn.Text = "AVAILABLE AT LAUNCH"
        premBtn.BackgroundColor3 = P.Background2
    end)

    -- Convenience gamepass cards.
    Theme.label("GamepassTitle", "CONVENIENCE GAMEPASSES — never power", {
        Size = UDim2.new(1, 0, 0, 16),
        Font = F.Bold,
        TextSize = 12,
        TextColor3 = P.VioletLight,
        BackgroundTransparency = 1,
    }, upsell)

    local convenience = {
        { "Extra Loadout Slot", "Swap builds freely at any station.", "+400 R$" },
        { "Fast-Travel Sigil", "Teleport between unlocked zones.", "+650 R$" },
        { "Cosmetic XP Booster", "Faster aura/emote unlocks (looks only).", "+500 R$" },
    }
    for _, gp in ipairs(convenience) do
        local card = Theme.frame("Gamepass_" .. gp[1], {
            Size = UDim2.new(1, 0, 0, 46),
            BackgroundColor3 = P.Background,
            BorderSizePixel = 0,
            ZIndex = 4,
            AutomaticSize = Enum.AutomaticSize.Y,
        }, upsell)
        Theme.corner(0.06, card)
        Theme.stroke(P.DeepBlue, 1, 0.4, card)
        Theme.label("GpName", gp[1], {
            AnchorPoint = Vector2.new(0, 0),
            Position = UDim2.new(0, 10, 0, 6),
            Size = UDim2.new(0.7, 0, 0, 16),
            Font = F.Bold,
            TextSize = 12,
            TextColor3 = P.OnSurface,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
        }, card)
        Theme.label("GpDesc", gp[2], {
            AnchorPoint = Vector2.new(0, 0),
            Position = UDim2.new(0, 10, 0, 24),
            Size = UDim2.new(0.7, 0, 0, 14),
            Font = F.Medium,
            TextSize = 10,
            TextColor3 = P.OnSurfaceMuted,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
        }, card)
        Theme.label("GpCost", gp[3], {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Size = UDim2.new(0.26, 0, 0, 20),
            Font = F.Black,
            TextSize = 13,
            TextColor3 = P.Gold,
            TextXAlignment = Enum.TextXAlignment.Right,
            BackgroundTransparency = 1,
        }, card)
    end

    -- Footer note.
    Theme.label("TrustNote", "Premium & gamepasses never grant PvP advantage. All techniques/grades are F2P.", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -6),
        Size = UDim2.new(0.94, 0, 0, 16),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.Accent,
        TextWrapped = true,
        BackgroundTransparency = 1,
    }, body)

    return { ui = ui, backdrop = backdrop }
end

return BattlePassUI
