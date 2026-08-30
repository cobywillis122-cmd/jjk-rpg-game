--!strict
--[[
    ShopUI.luau (client ModuleScript)
    ---------------------------------
    Cosmetics shop — "Curse Vault" (GDD §7.1, Pattern B ONLY: cosmetics +
    convenience, NO power gacha). Categories: Skins / Auras / Titles / Emotes.

    MVP note: the commerce backend is out of scope. This is the discoverable UI
    hook with placeholder cosmetic items, each explicitly labelled "COSMETIC"
    (never power). The Fair Play pledge is printed on-panel (GDD §7.4).
]]

local Theme = require(script.Parent.Theme)
local P = Theme.Palette
local F = Theme.Fonts

local ShopUI = {}

-- Placeholder catalogue (visual only — real items/currencies arrive post-MVP).
local CATALOG = {
    Skins = {
        { Name = "Void Pilgrim", Cost = 500, Accent = P.Violet },
        { Name = "Night Reaper", Cost = 800, Accent = P.DeepBlue },
    },
    Auras = {
        { Name = "Ashen Veil", Cost = 650, Accent = P.VioletLight },
        { Name = "Crimson Wake", Cost = 900, Accent = P.Danger },
    },
    Titles = {
        { Name = "• Cursed Blade", Cost = 300, Accent = P.Gold },
        { Name = "• Hollow Echo", Cost = 450, Accent = P.Accent },
    },
    Emotes = {
        { Name = "Warp Slash", Cost = 250, Accent = P.Imperial },
        { Name = "Domain Pose", Cost = 400, Accent = P.PanelLight },
    },
}
local ORDER = { "Skins", "Auras", "Titles", "Emotes" }

--- One placeholder item card.
local function itemCard(parent: Instance, item: { Name: string, Cost: number, Accent: Color3 })
    local card = Theme.frame("Item", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(0.46, 0, 0.44, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, parent)
    Theme.corner(0.05, card)
    Theme.stroke(P.Stroke, 1, 0.3, card)

    local icon = Theme.frame("Icon", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 6),
        Size = UDim2.new(0.8, 0, 0, 40),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, card)
    Theme.corner(0.06, icon)
    Theme.stroke(item.Accent, 1, 0.4, icon)
    Theme.label("Glyph", "◆", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        Font = F.Medium,
        TextSize = 26,
        TextColor3 = item.Accent,
        BackgroundTransparency = 1,
    }, icon)

    Theme.label("Name", item.Name, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 50),
        Size = UDim2.new(1, -8, 0, 16),
        Font = F.Bold,
        TextSize = 12,
        TextColor3 = P.OnSurface,
        BackgroundTransparency = 1,
    }, card)

    Theme.label("CosmeticBadge", "COSMETIC", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 66),
        Size = UDim2.new(0.6, 0, 0, 12),
        Font = F.SemiBold,
        TextSize = 8,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, card)

    Theme.label("Cost", tostring(item.Cost) .. " R$", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -4),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.Black,
        TextSize = 12,
        TextColor3 = P.Gold,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, card)
end

function ShopUI.Build(playerGui: Player): { any }
    local ui = Theme.new("ScreenGui", "ShopUI", {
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
    }, ui)

    local panel = Theme.frame("Panel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.92, 0, 0.82, 0),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, ui)
    Theme.corner(0.03, panel)
    Theme.stroke(P.Imperial, 1, 0.1, panel)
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
    Theme.stroke(P.Stroke, 1, 0.2, header)

    Theme.label("HeaderTitle", "CURSE VAULT — COSMETICS", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 14, 0.5, 0),
        Size = UDim2.new(0.6, 0, 0, 20),
        Font = F.Black,
        TextSize = 17,
        TextColor3 = P.Accent,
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

    -- Category tabs.
    local tabs = Theme.frame("Tabs", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 52),
        Size = UDim2.new(0.94, 0, 0, 34),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, panel)
    local tabList = Theme.list("Horizontal", 6, tabs)

    -- Items grid container (repopulated per tab).
    local grid = Theme.frame("Grid", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 94),
        Size = UDim2.new(0.94, 0, 1, -160),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, panel)

    local function renderTab(cat: string)
        Theme.clear(grid)
        local items = CATALOG[cat] or {}
        for i, item in ipairs(items) do
            itemCard(grid, item)
        end
        if #items == 0 then
            Theme.label("Empty", "Nothing yet — check back soon.", {
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.new(0.5, 0, 0.3, 0),
                Size = UDim2.new(1, 0, 0, 18),
                Font = F.Medium,
                TextSize = 13,
                TextColor3 = P.DimText,
                BackgroundTransparency = 1,
                TextXAlignment = Enum.TextXAlignment.Center,
            }, grid)
        end
    end

    for i, cat in ipairs(ORDER) do
        local tab = Theme.button("Tab_" .. cat, cat:upper(), {
            Size = UDim2.new(0, 0, 36, 0),
            BackgroundColor3 = P.Background2,
            TextColor3 = P.OnSurfaceMuted,
            TextSize = 11,
            Font = F.Bold,
            AutomaticSize = Enum.AutomaticSize.X,
        }, tabs)
        tab.LayoutOrder = i
        Theme.corner(0.5, tab)
        Theme.stroke(P.Stroke, 1, 0.3, tab)
        tab.MouseButton1Click:Connect(function()
            for _, c in ipairs(tabs:GetChildren()) do
                if c:IsA("TextButton") then
                    c.BackgroundColor3 = P.Background2
                end
            end
            tab.BackgroundColor3 = P.Imperial
            renderTab(cat)
        end)
    end

    -- Fair-play pledge footer.
    local footer = Theme.frame("Pledge", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -8),
        Size = UDim2.new(0.94, 0, 0, 30),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, panel)
    Theme.corner(0.06, footer)
    Theme.stroke(P.VioletDark, 1, 0.4, footer)
    Theme.label("PledgeText", "Cosmetics only. Never power. Master your curse — no pay-to-win, ever.", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, -12, 0, 16),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.VioletLight,
        TextWrapped = true,
        BackgroundTransparency = 1,
    }, footer)

    -- Default tab.
    renderTab("Skins")

    return { ui = ui, backdrop = backdrop }
end

return ShopUI
