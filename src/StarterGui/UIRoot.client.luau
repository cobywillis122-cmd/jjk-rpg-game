--!strict
--[[
    UIRoot.client.luau (client LocalScript)
    ---------------------------------------
    Builds all user-facing screens into PlayerGui and wires the HUB navigation
    (Training / Shop / Battle Pass) plus the promotion overlay.

    Presentation lives here (src/StarterGui), data-driving stays in the Knit
    controllers (HUDController drives BasicHUD elements by name).

    Builds:
      - MainMenu   (spawn/title, cursed-energy themed)
      - BasicHUD   (combat HUD — element contract consumed by HUDController)
      - TrainingUI / ShopUI / BattlePassUI  (hub modals)
      - GradeUI    (promotion overlay)
    All screens live in UI/ and are required from here.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.UI.Theme)
local P = Theme.Palette
local F = Theme.Fonts

local MainMenu = require(script.Parent.UI.MainMenu)
local CombatHUD = require(script.Parent.UI.CombatHUD)
local TrainingUI = require(script.Parent.UI.TrainingUI)
local ShopUI = require(script.Parent.UI.ShopUI)
local BattlePassUI = require(script.Parent.UI.BattlePassUI)
local GradeUI = require(script.Parent.UI.GradeUI)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- 1. Build all screens.
-- ---------------------------------------------------------------------------
MainMenu.Build(playerGui)
local hud = CombatHUD.Build(playerGui)
local training = TrainingUI.Build(playerGui)
local shop = ShopUI.Build(playerGui)
local pass = BattlePassUI.Build(playerGui)
local grade = GradeUI.Build(playerGui)

-- ---------------------------------------------------------------------------
-- 2. HUD shortcut buttons -> open screens.
-- ---------------------------------------------------------------------------
local openMenuBtn = hud:WaitForChild("MenuButtonWrap"):WaitForChild("OpenMenuButton")
local openShopBtn = hud:WaitForChild("MenuButtonWrap"):WaitForChild("OpenShopButton")

-- ---------------------------------------------------------------------------
-- 3. Build a lightweight HUB modal for Training / Shop / Battle Pass.
-- ---------------------------------------------------------------------------
local hub = Theme.new("ScreenGui", "Hub", {
    ResetOnSpawn = false,
    IgnoreGuiInset = false,
    DisplayOrder = 50,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
hub.Parent = playerGui
hub.Enabled = false

local hubBackdrop = Theme.button("Backdrop", "", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundColor3 = P.Background,
    BackgroundTransparency = 0.55,
    ZIndex = 1,
    Text = "",
}, hub)

local openScreen: { [string]: any } = {
    Training = training.ui,
    Shop = shop.ui,
    Pass = pass.ui,
}

local function showHub(selfHub: boolean)
    -- hide any open modal
    for _, scr in pairs(openScreen) do
        scr.Enabled = false
    end
    grade.ui.Enabled = false
    hub.Enabled = selfHub
end

hubBackdrop.MouseButton1Click:Connect(function()
    showHub(false)
end)

local hubPanel = Theme.frame("HubPanel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.new(0.8, 0, 0, 320),
    BackgroundColor3 = P.Panel,
    BorderSizePixel = 0,
    ZIndex = 2,
}, hub)
Theme.corner(0.03, hubPanel)
Theme.stroke(P.Imperial, 1, 0.1, hubPanel)
Theme.gradient(P.Panel, P.Background, 100, nil, hubPanel)

Theme.label("HubTitle", "SORCERER HUB", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 16),
    Size = UDim2.new(1, 0, 0, 22),
    Font = F.Black,
    TextSize = 20,
    TextColor3 = P.VioletLight,
    TextXAlignment = Enum.TextXAlignment.Center,
    BackgroundTransparency = 1,
}, hubPanel)

local hubBody = Theme.frame("HubBody", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 50),
    Size = UDim2.new(0.9, 0, 1, -62),
    BackgroundTransparency = 1,
    ZIndex = 3,
}, hubPanel)
local hubList = Theme.list("Vertical", 10, hubBody)

local hubButtons = {
    { Training = "◆ TRAINING", desc = "Daily sessions • stat & mastery points" },
    { Shop = "⛃ CURSE VAULT", desc = "Cosmetics — never power" },
    { Pass = "❖ ECHO PASS", desc = "Season track • convenience gamepasses" },
}

local function makeHubEntry(label: string, desc: string, key: string, order: number)
    local row = Theme.button("Hub_" .. key, label, {
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundColor3 = P.PanelLight,
        TextColor3 = P.OnSurface,
        TextSize = 15,
        Font = F.Bold,
        ZIndex = 3,
    }, hubBody)
    row.LayoutOrder = order
    Theme.corner(0.06, row)
    Theme.stroke(P.VioletDark, 1, 0.3, row)
    Theme.gradient(P.PanelLight, P.Background2, 100, nil, row)
    Theme.label("Desc", desc, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 12, 1, -6),
        Size = UDim2.new(0.9, 0, 0, 12),
        Font = F.Medium,
        TextSize = 9,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
    }, row)
    row.MouseButton1Click:Connect(function()
        local scr = openScreen[key]
        if scr then
            showHub(false)
            scr.Enabled = true
            if key == "Training" and training.Refresh then
                training.Refresh()
            end
        end
    end)
    return row
end

makeHubEntry("◆  TRAINING", "Daily sessions • stat & mastery points", "Training", 1)
makeHubEntry("⛃  CURSE VAULT", "Cosmetics — never power", "Shop", 2)
makeHubEntry("❖  ECHO PASS", "Season track • convenience gamepasses", "Pass", 3)

-- Wire HUD buttons.
openMenuBtn.MouseButton1Click:Connect(function()
    showHub(true)
end)
openShopBtn.MouseButton1Click:Connect(function()
    showHub(false)
    shop.ui.Enabled = true
end)

-- ---------------------------------------------------------------------------
-- 4. Bind promotion overlay to GradeService (retry until Knit is ready).
-- ---------------------------------------------------------------------------
task.spawn(function()
    local attempts = 0
    while attempts < 40 do
        local ok, Knit = pcall(require, ReplicatedStorage.Packages.Knit)
        if ok and Knit then
            local ok2, GradeService = pcall(Knit.GetService, Knit, "GradeService")
            if ok2 and GradeService then
                GradeUI.Bind(grade, GradeService)
                return
            end
        end
        task.wait(0.5)
        attempts += 1
    end
end)

return nil
