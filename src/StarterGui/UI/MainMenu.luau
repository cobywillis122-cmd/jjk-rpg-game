--!strict
--[[
    MainMenu.luau (client ModuleScript)
    ----------------------------------
    Awaken / spawn screen (GDD §2.2 "Awaken / Return", MVP #1).
    Cursed-energy themed title screen: dark supernatural backdrop, violet CE
    glow, PLAY button and a character/loadout preview area.

    Mobile-friendly: everything uses relative (scale) units and a centered,
    tappable PLAY button sized for thumbs.
]]

local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local P = Theme.Palette
local F = Theme.Fonts

local MainMenu = {}

function MainMenu.Build(playerGui: Player): ScreenGui
    local ui = Theme.new("ScreenGui", "MainMenu", {
        ResetOnSpawn = true,
        IgnoreGuiInset = false,
        DisplayOrder = 10,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    ui.Parent = playerGui

    -- ---------------------------------------------------------------------------
    --  Dismissal: the menu clears itself on ANY key / mouse button / tap, or via
    --  a 3s auto-dismiss, so players can never get stuck behind the title screen.
    --  The PLAY button below remains as an explicit "skip" option.
    -- ---------------------------------------------------------------------------
    local dismissed = false
    local function dismiss()
        if dismissed then
            return
        end
        dismissed = true
        ui.Enabled = false
    end

    -- Auto-dismiss after 3 seconds regardless of input.
    task.delay(3, dismiss)

    -- Dismiss on any keyboard key, any mouse button, or any touch / click on the
    -- (full-screen) backdrop. The backdrop covers the whole viewport, so any
    -- mouse click lands on it — InputBegan catches all of them regardless of
    -- which button is pressed or which panel is under the cursor.
    local inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
        local t = input.UserInputType
        local isKeyboard = t == Enum.UserInputType.Keyboard
        local isMouse = t == Enum.UserInputType.MouseButton1
            or t == Enum.UserInputType.MouseButton2
            or t == Enum.UserInputType.MouseButton3
        local isTouch = t == Enum.UserInputType.Touch
        if isKeyboard or isMouse or isTouch then
            dismiss()
        end
    end)

    -- The menu is rebuilt on respawn (ResetOnSpawn = true); drop the listener
    -- when it's destroyed so connections don't accumulate across spawns.
    ui.Destroying:Connect(function()
        inputConn:Disconnect()
    end)

    -- Full-screen backdrop.
    local bg = Theme.frame("Backdrop", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 1,
    }, ui)
    Theme.gradient(P.Background, P.Background2, 100, nil, bg)

    -- Vignette glow (static, cheap).
    local glow = Theme.frame("Glow", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -0.1),
        Size = UDim2.new(1.4, 0, 0.9, 0),
        BackgroundColor3 = P.Violet,
        BackgroundTransparency = 0.94,
        Rotation = 0,
        ZIndex = 2,
    }, ui)
    Theme.corner(0.5, glow)

    -- Title block.
    local title = Theme.frame("TitleBlock", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0.10),
        Size = UDim2.new(0.9, 0, 0, 110),
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, ui)

    Theme.label("Kicker", "— A DARK SUPERNATURAL RPG —", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 14),
        Font = F.SemiBold,
        TextSize = 11,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, title)

    Theme.label("Title", "CURSED DOMAIN", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 16),
        Size = UDim2.new(1, 0, 0, 52),
        Font = F.Black,
        TextSize = 40,
        TextColor3 = P.Accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, title)

    Theme.label("Tagline", "Train. Hunt. Climb to Special Grade.", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 70),
        Size = UDim2.new(1, 0, 0, 16),
        Font = F.Medium,
        TextSize = 13,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
    }, title)

    -- Character / loadout preview area.
    local preview = Theme.frame("LoadoutPreview", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0.30),
        Size = UDim2.new(0.7, 0, 0, 150),
        BackgroundColor3 = P.Panel,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, ui)
    Theme.corner(0.045, preview)
    Theme.stroke(P.Imperial, 1, 0.2, preview)
    Theme.gradient(P.Panel, P.Background2, 100, nil, preview)

    Theme.label("PreviewTitle", "LOADOUT", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 8),
        Size = UDim2.new(1, 0, 0, 16),
        Font = F.Bold,
        TextSize = 11,
        TextColor3 = P.VioletLight,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, preview)

    -- Character silhouette (placeholder where the actor model/camera renders).
    local charBox = Theme.frame("CharacterPreview", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 28),
        Size = UDim2.new(0.86, 0, 0, 66),
        BackgroundColor3 = P.Background,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, preview)
    Theme.corner(0.08, charBox)
    Theme.stroke(P.DeepBlue, 1, 0.4, charBox)
    Theme.label("CharacterPlaceholder", "◆", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        Font = F.Medium,
        TextSize = 34,
        TextColor3 = P.VioletDark,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 5,
    }, charBox)

    -- Equipped technique + grade readout.
    Theme.label("TechPreview", "Technique:  Cursed Fist   ◆  Grade 4", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -6),
        Size = UDim2.new(1, -16, 0, 16),
        Font = F.SemiBold,
        TextSize = 12,
        TextColor3 = P.OnSurface,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, preview)

    -- PLAY button (large, thumb-friendly).
    local play = Theme.button("PlayButton", "▶  AWAKE — BEGIN", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.78, 0),
        Size = UDim2.new(0.6, 0, 0, 56),
        BackgroundColor3 = P.Imperial,
        TextColor3 = P.White,
        TextSize = 18,
        Font = F.Black,
        ZIndex = 4,
    }, ui)
    Theme.corner(0.5, play)
    Theme.stroke(P.Violet, 2, 0, play)
    Theme.gradient(P.Imperial, P.VioletDark, 90, nil, play)
    play.MouseButton1Click:Connect(function()
        dismiss()
    end)

    -- Fair-play pledge (brand, GDD §7.4).
    Theme.label("FairPlay", "No pay-to-win. Ever. — master your curse.", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -16),
        Size = UDim2.new(0.9, 0, 0, 14),
        Font = F.Medium,
        TextSize = 11,
        TextColor3 = P.OnSurfaceMuted,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundTransparency = 1,
        ZIndex = 3,
        TextTransparency = 0.2,
    }, ui)

    return ui
end

return MainMenu
