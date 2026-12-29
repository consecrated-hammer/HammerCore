local addonName, ns = ...
local HC = ns.HammerCore

-- Every colour and surface in HammerCore's settings goes through a named
-- role here; controls never hard-code a colour.  A second theme (Classic:
-- Blizzard dialog frames, circa 2004) is therefore a new entry in `registry`
-- plus its own Surface/Text rules, not a rewrite of every page.

local Theme = {}
HC.Theme = Theme

local WHITE = "Interface\\Buttons\\WHITE8X8"

Theme.registry = {
    modern = {
        label = "Modern",
        available = true,
        -- Warm charcoal with a forge-gold accent.
        colours = {
            outer = { 0.063, 0.059, 0.055, 0.98 },
            rail = { 0.090, 0.082, 0.075, 1 },
            content = { 0.118, 0.110, 0.102, 1 },
            header = { 0.150, 0.137, 0.125, 1 },
            raised = { 0.157, 0.145, 0.133, 1 },
            -- Alternate setting rows; quiet enough to read as one block.
            stripe = { 0.141, 0.131, 0.121, 1 },
            hover = { 0.196, 0.180, 0.161, 1 },
            edge = { 0.235, 0.216, 0.192, 1 },
            field = { 0.078, 0.073, 0.067, 1 },
            menu = { 0.071, 0.067, 0.059, 1 },
            menuEdge = { 0.400, 0.349, 0.282, 1 },
            menuActive = { 0.220, 0.188, 0.141, 1 },
            accent = { 0.918, 0.733, 0.420, 1 },
            selected = { 0.918, 0.733, 0.420, 1 },
            link = { 0.918, 0.733, 0.420, 1 },
            linkHover = { 1, 0.882, 0.620, 1 },
            muted = { 0.612, 0.584, 0.545, 1 },
            section = { 0.690, 0.651, 0.596, 1 },
            text = { 0.957, 0.937, 0.906, 1 },
            danger = { 0.851, 0.380, 0.329, 1 },
            -- Client tags in What's new.
            retail = { 0.427, 0.667, 0.949, 1 },
            forever = { 0.918, 0.733, 0.420, 1 },
            -- Warm parchment for whimsical copy such as About tips.
            flavour = { 0.93, 0.85, 0.66, 1 },
            transparent = { 0, 0, 0, 0 },
        },
    },
    -- Blizzard's own look, circa 2004: dialog-framed windows, tooltip-bordered
    -- cards, gold headings, red panel buttons and the classic checkbox.
    -- Switched off (owner, 2026-09-26: "needs a LOT of work"); a saved choice
    -- falls back to Modern.  Tests switch it on to keep it building.
    classic = {
        label = "Classic",
        available = false,
        colours = {
            outer = { 1, 1, 1, 1 },
            rail = { 0.06, 0.06, 0.06, 0.92 },
            content = { 0, 0, 0, 0.35 },
            raised = { 0.09, 0.09, 0.09, 0.88 },
            edge = { 0.78, 0.78, 0.78, 1 },
            menu = { 0.04, 0.04, 0.04, 0.96 },
            menuEdge = { 0.85, 0.85, 0.85, 1 },
            menuActive = { 0.30, 0.24, 0.05, 0.9 },
            accent = { 1, 0.82, 0, 1 },
            selected = { 1, 0.82, 0, 1 },
            muted = { 0.72, 0.72, 0.72, 1 },
            section = { 1, 0.82, 0, 1 },
            text = { 1, 1, 1, 1 },
            danger = { 1, 0.32, 0.26, 1 },
            header = { 0.06, 0.06, 0.06, 0.92 },
            stripe = { 0.08, 0.08, 0.08, 0.6 },
            hover = { 0.20, 0.16, 0.05, 0.9 },
            field = { 0.04, 0.04, 0.04, 0.96 },
            link = { 1, 0.82, 0, 1 },
            linkHover = { 1, 0.93, 0.5, 1 },
            retail = { 0.427, 0.667, 0.949, 1 },
            forever = { 1, 0.82, 0, 1 },
            flavour = { 0.93, 0.85, 0.66, 1 },
            transparent = { 0, 0, 0, 0 },
        },
        -- Bordered surfaces use Blizzard's framed backdrops, chosen by the
        -- background role.  Borderless fills stay flat in every theme.
        surfaces = {
            outer = { bg = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edge = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, inset = 11, tile = 32 },
            raised = { bg = "Interface\\Tooltips\\UI-Tooltip-Background",
                edge = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, inset = 4, tile = 16 },
            rail = { bg = "Interface\\Tooltips\\UI-Tooltip-Background",
                edge = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, inset = 3, tile = 16 },
            menu = { bg = "Interface\\Tooltips\\UI-Tooltip-Background",
                edge = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, inset = 4, tile = 16 },
        },
    },
}

Theme.order = { "modern", "classic" }

-- The painted theme in use, for addons that offer them (Skin.lua).
function Theme.Skinned()
    if HC.Skin and HC.spec and HC.spec.skins then return HC.Skin.Theme() end
end

-- Its art, or nil when controls draw plain.
function Theme.Skin()
    local theme = Theme.Skinned()
    return theme and theme.art
end

-- List rows sit straight on a painted panel, with no fill of their own.
function Theme.Quiet(role)
    return Theme.Skin() and "transparent" or role
end

-- A window keeps the theme it was built with, which keeps every control free of
-- re-skin logic.  Painted themes each get a window of their own (SkinSwap.lua);
-- changing one of these takes effect after a reload.
local function unpainted()
    local state = HC.State and HC.spec and HC.State()
    local key = state and state.theme or "modern"
    local theme = Theme.registry[key]
    if not (theme and theme.available) then key, theme = "modern", Theme.registry.modern end
    return theme, key
end

function Theme.Active()
    local skin, key = Theme.Skinned()
    if skin then return skin, key end
    return unpainted()
end

function Theme.Colour(role)
    local colours = Theme.Active().colours
    return colours[role] or colours.text
end

function Theme.Unpack(role)
    local c = Theme.Colour(role)
    return c[1], c[2], c[3], c[4]
end

function Theme.IsClassic()
    return select(2, Theme.Active()) == "classic"
end

-- A panel: background role plus an optional border role.  Modern draws a
-- flat fill and a 1px line; a theme with framed surfaces swaps in its
-- textured backdrop for bordered panels of that background role.  `part`
-- names the painted piece to use when the role alone doesn't say, and "flat"
-- keeps a button on the game screen out of the painted themes altogether.
function Theme.Surface(frame, background, border, part)
    if not frame.SetBackdrop then return frame end
    if border and part ~= "flat" and Theme.Skin() then return HC.Skin.Surface(frame, background, border, part) end
    local theme = part == "flat" and unpainted() or Theme.Active()
    local function unpackRole(role) return unpack(theme.colours[role] or theme.colours.text) end
    local framed = border and theme.surfaces and theme.surfaces[background]
    if framed then
        frame:SetBackdrop({ bgFile = framed.bg, edgeFile = framed.edge, tile = true, tileSize = framed.tile,
            edgeSize = framed.edgeSize,
            insets = { left = framed.inset, right = framed.inset, top = framed.inset, bottom = framed.inset } })
        frame:SetBackdropColor(unpackRole(background))
        frame:SetBackdropBorderColor(unpackRole(border))
        return frame
    end
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = border and WHITE or nil, edgeSize = border and 1 or nil })
    frame:SetBackdropColor(unpackRole(background))
    if border then frame:SetBackdropBorderColor(unpackRole(border)) end
    return frame
end

function Theme.Border(frame, border)
    if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(Theme.Unpack(border)) end
end

function Theme.Fill(texture, role)
    texture:SetColorTexture(Theme.Unpack(role))
    return texture
end

-- The title strip across the top of an addon's own window.
function Theme.Header(bar)
    if Theme.Skin() then return HC.Skin.Header(bar) end
    local fill = Theme.Fill(bar:CreateTexture(nil, "BACKGROUND"), "header")
    fill:SetAllPoints()
    return fill
end

-- Sets how solid a painted window is.  Returns false when the window is plain,
-- and the addon fades its own fill.
function Theme.Opacity(frame, alpha)
    local look = frame.hcSkin
    if not (look and look.board) then return false end
    HC.Skin.Opacity(frame, alpha)
    return true
end

function Theme.Text(fontString, role)
    fontString:SetTextColor(Theme.Unpack(role or "text"))
    return fontString
end

-- HammerCore's own textures, vendored with it into Libs/HammerCore/Textures.
-- They're white so any role can tint them.
function Theme.Media(name)
    return "Interface\\AddOns\\" .. tostring(addonName) .. "\\Libs\\HammerCore\\Textures\\" .. name
end

-- A tinted HammerCore texture.
function Theme.Icon(texture, name, role)
    texture:SetTexture(Theme.Media(name))
    if role and texture.SetVertexColor then texture:SetVertexColor(Theme.Unpack(role)) end
    return texture
end

-- Resizes a font string while keeping its template's face.
function Theme.Font(fontString, size, flags)
    local face = fontString.GetFont and fontString:GetFont()
    face = face or STANDARD_TEXT_FONT
    if face and fontString.SetFont then fontString:SetFont(face, size, flags or "") end
    return fontString
end

-- Inline colour code for text that mixes roles in one string.
function Theme.Code(role)
    local c = Theme.Colour(role)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function Theme.Set(key)
    local theme = Theme.registry[key]
    if not theme then return false, "unknown theme" end
    if not theme.available then return false, theme.label .. " is not available yet" end
    HC.State().theme = key
    return true
end
