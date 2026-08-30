--!strict
--[[
    GradeUI.luau (client ModuleScript)
    ----------------------------------
    Grade / rank display + promotion notification (GDD §3.1, §3.4).
    The always-visible grade badge lives in CombatHUD (GradeLabel). This module
    powers the celebratory PROMOTION overlay shown when GradeService fires
    GradeChanged — the "rank prestige" feel moment.

    Also exposes ShowPromotion(name, flavor) so UIRoot can trigger it directly.
]]

local Theme = require(script.Parent.Theme)
local Grades = require(game:GetService("ReplicatedStorage").Shared.Config.Grades)
local P = Theme.Palette
local F = Theme.Fonts

local GradeUI = {}

function GradeUI.Build(playerGui: Player): { any }
    local ui = Theme.new("ScreenGui", "GradeUI", {
        ResetOnSpawn = false,
        IgnoreGuiInset = false,
        DisplayOrder = 70,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ui.Parent = playerGui
    ui.Enabled = false

    local backdrop = Theme.frame("Backdrop", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Background,
        BackgroundTransparency = 0.6,
        ZIndex = 1,
    }, ui)
    Theme.gradient(P.Background, Color3.fromRGB(40, 20, 70), 90, nil, backdrop)

    local card = Theme.frame("Card", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.7, 0, 0, 210),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, ui)
    Theme.corner(0.03, card)
    Theme.stroke(P.Violet, 2, 0.1, card)
    Theme.gradient(P.Panel, P.Background2, 100, nil, card)

    local kicker = Theme.label("Kicker", "RANK PROMOTION", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 16),
        Size = UDim2.new(1, 0, 0, 16),
        Font = F.Bold,
        TextSize = 12,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, card)

    local gradeName = Theme.label("GradeName", "Special Grade", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 40),
        Size = UDim2.new(1, -12, 0, 40),
        Font = F.Black,
        TextSize = 30,
        TextColor3 = P.Accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, card)

    Theme.label("Divider", "◈ ◈ ◈", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 88),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.Medium,
        TextSize = 12,
        TextColor3 = P.VioletDark,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
    }, card)

    local flavor = Theme.label("Flavor", "The climb begins.", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 104),
        Size = UDim2.new(0.86, 0, 0, 20),
        Font = F.Medium,
        TextSize = 12,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = true,
        BackgroundTransparency = 1,
    }, card)

    local continueBtn = Theme.button("ContinueButton", "CONTINUE", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -14),
        Size = UDim2.new(0.6, 0, 0, 44),
        BackgroundColor3 = P.VioletDark,
        TextColor3 = P.White,
        TextSize = 14,
        Font = F.Black,
    }, card)
    Theme.corner(0.5, continueBtn)
    Theme.stroke(P.Violet, 2, 0, continueBtn)
    Theme.gradient(P.VioletDark, P.Imperial, 90, nil, continueBtn)
    continueBtn.MouseButton1Click:Connect(function()
        ui.Enabled = false
    end)

    local function show(name: string, flavorText: string)
        gradeName.Text = name
        flavor.Text = if flavorText and flavorText ~= "" then flavorText else "The climb begins."
        ui.Enabled = true
    end

    return { ui = ui, ShowPromotion = show }
end

--- Bind a GradeService to show promotion overlays automatically.
function GradeUI.Bind(Handle: { any }, GradeService: any)
    if not GradeService then
        return
    end
    local ok, _ = pcall(function()
        GradeService.GradeChanged:Connect(function(index: number, name: string)
            local id = Grades.ORDER[index]
            local grade = id and Grades.BY_ID[id]
            local flavorText = grade and grade.UnlockFlavor or ""
            Handle.ShowPromotion(name, flavorText)
        end)
    end)
end

return GradeUI
