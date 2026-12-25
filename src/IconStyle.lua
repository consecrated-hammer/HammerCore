local _, ns = ...
local HC = ns.HammerCore

-- Icon looks shared by every addon that puts icons on screen: a shape and a
-- frame drawn over the button's own icon. Nothing here touches the button's
-- action, size or position, so secure buttons are safe to style. The art
-- comes from tools/generate_icon_art.py.
local IconStyle = {}
HC.IconStyle = IconStyle

-- Offered in this order. `mask` and `frame` are art names, with `outset` the
-- share of the icon's size the frame reaches past it. `line` is a flat border
-- in pixels, kept inside the button so spacing never changes.
IconStyle.order = { "SOFT", "THIN", "PIXEL", "DARK", "CLASS", "BOLD" }
IconStyle.styles = {
    SOFT = { label = "Soft", mask = "IconSoftMask", frame = "IconSoftFrame", outset = 1 / 6 },
    THIN = { label = "Thin", line = 1 },
    PIXEL = { label = "Pixel", line = function(size) return math.max(2, math.floor(size / 20 + 0.5)) end, notch = true },
    DARK = { label = "Dark", mask = "IconDarkMask", frame = "IconDarkFrame", outset = 0 },
    CLASS = { label = "Class colour", line = 2, class = true },
    BOLD = { label = "Bold", line = 3 },
}

local CROP = { 0.08, 0.92, 0.08, 0.92 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- CooldownFrameTemplate's own swipe, put back when a rounded style goes.
local SWIPE_ALPHA = 0.64

local function lineColour(style)
    if style.class then
        local class = UnitClass and select(2, UnitClass("player"))
        local colour = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if colour then return colour.r or 1, colour.g or 1, colour.b or 1 end
    end
    return 0, 0, 0
end

-- One set of decoration: a frame texture and up to eight flat pieces.
local function newLayer() return { lines = {} } end

local function drawLayer(button, layer, style, size)
    -- Above the icon, below text the button draws on its overlay.
    if style.frame then
        layer.frame = layer.frame or button:CreateTexture(nil, "ARTWORK", nil, 7)
        local reach = size * style.outset
        layer.frame:SetTexture(HC.Theme.Media(style.frame))
        layer.frame:ClearAllPoints()
        layer.frame:SetPoint("TOPLEFT", -reach, reach)
        layer.frame:SetPoint("BOTTOMRIGHT", reach, -reach)
        layer.frame:SetAlpha(1)
        layer.frame:Show()
        return
    end
    local thick = type(style.line) == "function" and style.line(size) or style.line
    local notch = style.notch and thick or 0
    local red, green, blue = lineColour(style)
    local used = 0
    local function piece(point, x, y, width, height, toPoint, toX, toY)
        used = used + 1
        local line = layer.lines[used] or button:CreateTexture(nil, "ARTWORK", nil, 7)
        layer.lines[used] = line
        line:SetColorTexture(red, green, blue, 1)
        line:ClearAllPoints()
        line:SetPoint(point, x, y)
        if toPoint then line:SetPoint(toPoint, toX, toY) end
        if width then line:SetWidth(width) end
        if height then line:SetHeight(height) end
        line:SetAlpha(1)
        line:Show()
    end
    -- The sides stop short of the top and bottom so no corner is drawn twice.
    local side = math.max(notch, thick)
    piece("TOPLEFT", notch, 0, nil, thick, "TOPRIGHT", -notch, 0)
    piece("BOTTOMLEFT", notch, 0, nil, thick, "BOTTOMRIGHT", -notch, 0)
    piece("TOPLEFT", 0, -side, thick, nil, "BOTTOMLEFT", 0, side)
    piece("TOPRIGHT", 0, -side, thick, nil, "BOTTOMRIGHT", 0, side)
    if notch > 0 then
        piece("TOPLEFT", thick, -thick, thick, thick)
        piece("TOPRIGHT", -thick, -thick, thick, thick)
        piece("BOTTOMLEFT", thick, thick, thick, thick)
        piece("BOTTOMRIGHT", -thick, thick, thick, thick)
    end
end

local function eachPart(layer, action)
    if not layer then return end
    if layer.frame then action(layer.frame) end
    for _, line in ipairs(layer.lines) do action(line) end
end

local function hidePart(part) part:Hide() end

local function shape(record, texture)
    if not (texture and texture.AddMaskTexture and record.mask) then return end
    texture:AddMaskTexture(record.mask)
    record.masked[#record.masked + 1] = texture
end

function IconStyle.Has(style) return IconStyle.styles[style] ~= nil end

-- Takes the style off and puts the icon's own crop and cooldown back. The
-- caller places the icon for whatever it draws next.
function IconStyle.Clear(button)
    local record = button.hcIconStyle
    if not (record and record.key) then return end
    eachPart(record.main, hidePart)
    eachPart(record.twin, hidePart)
    for _, texture in ipairs(record.masked) do texture:RemoveMaskTexture(record.mask) end
    record.masked = {}
    for texture, coords in pairs(record.coords) do texture:SetTexCoord(unpack(coords)) end
    record.coords = {}
    if record.swipe then
        record.swipe:SetSwipeTexture(WHITE, 0, 0, 0, SWIPE_ALPHA)
        record.swipe = nil
    end
    record.key = nil
    return true
end

-- Draws `style` over button.icon. options:
--   size   the button's size, when it has no explicit one yet
--   extra  a second icon texture stacked on the first (a faded reminder)
--   twin   draws the decoration twice, so each icon can fade with its own
function IconStyle.Draw(button, style, options)
    local look = IconStyle.styles[style]
    local icon = button.icon
    if not (look and icon) then return false end
    options = options or {}
    local size = button:GetWidth()
    if type(size) ~= "number" or size <= 0 then size = options.size or 36 end
    local record = button.hcIconStyle
    if not record then
        record = { masked = {}, coords = {}, main = newLayer() }
        button.hcIconStyle = record
    end
    local key = style .. ":" .. size .. (options.twin and ":twin" or "")
    if record.key == key then return true end
    IconStyle.Clear(button)
    record.key = key

    local inset = type(look.line) == "function" and look.line(size) or look.line or 0
    for _, texture in ipairs({ icon, options.extra }) do
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", inset, -inset)
        texture:SetPoint("BOTTOMRIGHT", -inset, inset)
        local coords = { texture:GetTexCoord() }
        record.coords[texture] = #coords == 8 and coords or { 0, 1, 0, 1 }
        texture:SetTexCoord(unpack(CROP))
    end
    if look.mask and button.CreateMaskTexture then
        local path = HC.Theme.Media(look.mask)
        if not record.mask then
            record.mask = button:CreateMaskTexture()
            record.mask:SetAllPoints(icon)
        end
        record.mask:SetTexture(path, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        shape(record, icon)
        shape(record, options.extra)
        shape(record, button.GetHighlightTexture and button:GetHighlightTexture())
        if button.cooldown and button.cooldown.SetSwipeTexture then
            button.cooldown:SetSwipeTexture(path, 0, 0, 0, SWIPE_ALPHA)
            record.swipe = button.cooldown
        end
    end
    drawLayer(button, record.main, look, size)
    if options.twin then
        record.twin = record.twin or newLayer()
        drawLayer(button, record.twin, look, size)
    end
    return true
end

-- Runs action on every piece of decoration, for fading it with its icon.
-- twin picks the second set.
function IconStyle.EachPart(button, twin, action)
    local record = button.hcIconStyle
    if not (record and record.key) then return end
    if twin then eachPart(record.twin, action) else eachPart(record.main, action) end
end
