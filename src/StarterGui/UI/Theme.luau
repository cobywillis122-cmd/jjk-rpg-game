--!strict
--[[
    Theme.luau (client ModuleScript)
    -------------------------------
    Shared dark-supernatural UI palette + lightweight GUI constructors.
    Mirrors Atmosphere.Palette (GDD §8.2) so UI, VFX and gameplay stay in sync:
    deep blues / blacks / imperial purples with violet CE accents.

    This is the single source of truth for UI colour & font. Every screen in
    UI/ pulls from here so the whole interface reads as one cursed-energy system.
]]

local Theme = {}

-- ---------------------------------------------------------------------------
-- § Palette  (matches Atmosphere.Palette — deep blue/black + violet CE)
-- ---------------------------------------------------------------------------
Theme.Palette = {
    Background     = Color3.fromRGB(11, 8, 24),   -- near-black imperial purple
    Background2    = Color3.fromRGB(19, 15, 40),
    Panel          = Color3.fromRGB(24, 19, 48),
    PanelLight     = Color3.fromRGB(35, 28, 66),
    Stroke         = Color3.fromRGB(72, 42, 134),
    StrokeBright   = Color3.fromRGB(150, 90, 255),
    OnSurface      = Color3.fromRGB(234, 230, 255),
    OnSurfaceMuted = Color3.fromRGB(166, 156, 205),

    Violet       = Color3.fromRGB(150, 90, 255),   -- CE primary (feels-authoritative)
    VioletDark   = Color3.fromRGB(96, 44, 148),    -- imperial purple
    Imperial     = Color3.fromRGB(96, 44, 148),    -- alias for imperial purple (buttons)
    VioletLight  = Color3.fromRGB(196, 150, 255),
    Accent       = Color3.fromRGB(240, 195, 255),  -- CE zenith (bright)
    DeepBlue     = Color3.fromRGB(55, 65, 130),
    Gold         = Color3.fromRGB(255, 208, 120),  -- rank / special accent
    Danger       = Color3.fromRGB(228, 74, 90),    -- health / cursed spirit

    Text         = Color3.fromRGB(234, 230, 255),
    DimText      = Color3.fromRGB(166, 156, 205),
    White        = Color3.fromRGB(255, 255, 255),
}
local P = Theme.Palette

Theme.Fonts = {
    Bold     = Enum.Font.GothamBold,
    Black    = Enum.Font.GothamBlack,
    SemiBold = Enum.Font.GothamSemibold,
    Medium   = Enum.Font.GothamMedium,
    Mono     = Enum.Font.RobotoMono,
}

-- ---------------------------------------------------------------------------
--  Helpers
-- ---------------------------------------------------------------------------
local function new(cls: string, name: string, props: { [string]: any }): any
    local el = Instance.new(cls)
    el.Name = name
    for k, v in props do
        el[k] = v
    end
    return el
end

function Theme.new(cls: string, name: string, props: { [string]: any }): any
    return new(cls, name, props)
end

--- Frame factory (defaults to panel bg + transparent-on-demand).
function Theme.frame(name: string, props: { [string]: any }?, parent: Instance?): Frame
    local p = props or {}
    if p.BackgroundColor3 == nil then
        p.BackgroundColor3 = P.Panel
    end
    local f = new("Frame", name, p)
    if parent then
        f.Parent = parent
    end
    return f
end

--- TextLabel factory (defaults to theme text, transparent bg, centered).
function Theme.label(
    name: string,
    text: string,
    props: { [string]: any }?,
    parent: Instance?
): TextLabel
    local p = props or {}
    if p.TextColor3 == nil then
        p.TextColor3 = P.Text
    end
    if p.BackgroundTransparency == nil then
        p.BackgroundTransparency = 1
    end
    if p.Font == nil then
        p.Font = Theme.Fonts.Medium
    end
    p.Text = text
    local l = new("TextLabel", name, p)
    if parent then
        l.Parent = parent
    end
    return l
end

--- TextButton factory (theme-styled pressable button).
function Theme.button(
    name: string,
    text: string,
    props: { [string]: any }?,
    parent: Instance?
): TextButton
    local p = props or {}
    p.Text = text
    if p.BackgroundColor3 == nil then
        p.BackgroundColor3 = P.Imperial
    end
    if p.TextColor3 == nil then
        p.TextColor3 = P.Text
    end
    if p.Font == nil then
        p.Font = Theme.Fonts.Bold
    end
    if p.AutoButtonColor == nil then
        p.AutoButtonColor = true
    end
    local b = new("TextButton", name, p)
    if parent then
        b.Parent = parent
    end
    return b
end

--- Rounded corner.  `radius` is 0..1 fraction of min dimension.
function Theme.corner(radius: number, parent: Instance?): UICorner
    local c = new("UICorner", "UICorner", { CornerRadius = UDim.new(radius, 0) })
    if parent then
        c.Parent = parent
    end
    return c
end

--- UIStroke — border, or a soft outer glow when transparent+thick.
function Theme.stroke(
    color: Color3?,
    thickness: number?,
    transparency: number?,
    parent: Instance?
): UIStroke
    local s = new("UIStroke", "UIStroke", {
        Color = color or P.Stroke,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
    if parent then
        s.Parent = parent
    end
    return s
end

--- UIGradient for fills / panel shading.
function Theme.gradient(
    fromColor: Color3,
    toColor: Color3,
    rotation: number?,
    transparency: number?,
    parent: Instance?
): UIGradient
    local g = new("UIGradient", "UIGradient", {
        Color = ColorSequence.new(fromColor, toColor),
        Rotation = rotation or 90,
        Transparency = NumberSequence.new(if transparency then transparency else 0),
    })
    if parent then
        g.Parent = parent
    end
    return g
end

--- UIListLayout — vertical or horizontal stack with gap.
function Theme.list(
    direction: "Vertical" | "Horizontal",
    padding: number?,
    parent: Instance?
): UIListLayout
    local l = new("UIListLayout", "UIListLayout", {
        FillDirection = if direction == "Vertical" then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, padding or 0),
        SortOrder = Enum.SortOrder.LayoutOrder,
    })
    if parent then
        l.Parent = parent
    end
    return l
end

--- Clear a container's children.
function Theme.clear(parent: Instance)
    for _, c in ipairs(parent:GetChildren()) do
        c:Destroy()
    end
end

return Theme
