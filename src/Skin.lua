local addonName, ns = ...
local HC = ns.HammerCore
local T = HC.Theme

-- Painted window themes.  An addon opts in with
--     skins = { default = "ivy" }
-- in its spec, and tools/sync.py then vendors the art into
-- Libs/HammerCore/Skins.  An addon that doesn't opt in never reaches any of
-- this: Theme.Skin() is nil and every control draws as it always has.
--
-- src/SkinArt.lua holds the measurements, written by tools/build_skins.py
-- along with the textures.  Sizes are in window units and art keeps its own
-- proportions: a bigger window shows more plain board, mirrored so the joins
-- don't show.  Ends and corners are never stretched.

local Skin = {}
HC.Skin = Skin

Skin.PLAIN = "plain"
-- The Themes page's groups.  `random` is the group's own draw, and the
-- holiday themes go last, in a group of their own.
Skin.GROUPS = {
    { name = "General", random = "random-general", label = "Random general", "plain", "ivy", "stable" },
    { name = "Races", random = "random-race", label = "Random race",
        "castle", "forge", "cog", "moonwell", "tusk", "crypt", "voodoo", "totem", "zephyr" },
}
Skin.ORDER = {}
for _, group in ipairs(Skin.GROUPS) do
    for _, key in ipairs(group) do Skin.ORDER[#Skin.ORDER + 1] = key end
end
-- On Forever the theme follows the player's race until they pick one.  Retail
-- has more races than there are themes, so it starts on the addon's default,
-- and so does any race that isn't here.
Skin.MATCH = "race"
Skin.RACES = {
    Human = "castle", Dwarf = "forge", Gnome = "cog", NightElf = "moonwell",
    Orc = "tusk", Troll = "voodoo", Tauren = "totem", Scourge = "crypt",
    Skyborne = "zephyr",
}
-- Named beside the theme on its card.
local RACE_NAMES = { castle = "Human", forge = "Dwarf", cog = "Gnome", moonwell = "Night Elf", tusk = "Orc",
    crypt = "Undead", voodoo = "Troll", totem = "Tauren", zephyr = "Skyborne" }
-- A different theme each time settings opens: any painted one, or one of a
-- group's.
Skin.RANDOM = "random"
local DRAWS = { [Skin.RANDOM] = { label = "Random" } }
for _, key in ipairs(Skin.ORDER) do
    if key ~= Skin.PLAIN then table.insert(DRAWS[Skin.RANDOM], key) end
end
for _, group in ipairs(Skin.GROUPS) do DRAWS[group.random] = group end
-- Holiday themes: first and last day, by the realm's calendar.  Each takes over
-- while its holiday is on.  What the player picked is never touched, so it's
-- back by itself afterwards.
Skin.SEASONS = {
    { key = "winterveil", from = { 12, 15 }, to = { 1, 2 } },
}
-- The window the art was laid out for, and how much bigger a painted window
-- is than a plain one, so the pages inside keep the same space.
Skin.WIDTH, Skin.HEIGHT, Skin.HEADER, Skin.RAIL = 1016, 736, 128, 214
Skin.GROW, Skin.EDGE = 16, 16
-- How far in the window controls sit, clear of every theme's corner art.
Skin.INSET = 66
local BODY = Skin.HEIGHT - Skin.HEADER
Skin.BODY = BODY
local BOARD_W, BOARD_H = 166, 400
local SHEET = 512

-- ── Choosing one ───────────────────────────────────────────────────────────

function Skin.Offered()
    return HC.spec and type(HC.spec.skins) == "table" and HC.SkinArt ~= nil or false
end

function Skin.Label(key)
    if key == Skin.MATCH then return "Match race" end
    if DRAWS[key] then return DRAWS[key].label end
    if key == Skin.PLAIN then return "Plain" end
    return HC.SkinArt[key] and HC.SkinArt[key].name or key
end

local function exists(key)
    return key == Skin.PLAIN or DRAWS[key] ~= nil or HC.SkinArt[key] ~= nil
end

function Skin.MatchesRace()
    return WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE
end

-- Which holiday that date falls in, and a name for this year's one.
function Skin.SeasonOn(year, month, day)
    local today = month * 100 + day
    for _, season in ipairs(Skin.SEASONS) do
        local first, last = season.from[1] * 100 + season.from[2], season.to[1] * 100 + season.to[2]
        local wraps = last < first
        local on = today >= first and today <= last
        if wraps then on = today >= first or today <= last end
        if on and HC.SkinArt[season.key] then
            -- January's days belong to the holiday that began in December.
            return season.key, season.key .. (wraps and today <= last and year - 1 or year)
        end
    end
end

-- The holiday that's on.  Looked up once and kept until settings next opens, so
-- midnight can't leave two windows in different themes.
function Skin.Season()
    if not Skin.today then
        local ask = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
        local now = ask and ask()
        -- The calendar can be blank while the game is still loading.
        if not (now and now.year and now.year > 2000 and now.month and now.monthDay) then return end
        Skin.today = { Skin.SeasonOn(now.year, now.month, now.monthDay) }
    end
    return Skin.today[1], Skin.today[2]
end

-- The holiday theme in use, if there is one.  Picking another theme during the
-- holiday sets it aside until next year.
function Skin.Seasonal()
    local key, id = Skin.Season()
    local state = HC.State and HC.State()
    if key and state and state.seasonal ~= false and state.seasonSkipped ~= id then return key end
end

-- What the Themes page shows: a list of themes for each group.  The first list
-- has no name, and holds the choices that aren't one theme.
function Skin.Sections()
    local sections = { { Skin.RANDOM } }
    if Skin.MatchesRace() then table.insert(sections[1], 1, Skin.MATCH) end
    for _, group in ipairs(Skin.GROUPS) do
        local section = { name = group.name, group.random }
        for _, key in ipairs(group) do section[#section + 1] = key end
        sections[#sections + 1] = section
    end
    local seasonal = { name = "Seasonal" }
    for _, season in ipairs(Skin.SEASONS) do seasonal[#seasonal + 1] = season.key end
    sections[#sections + 1] = seasonal
    return sections
end

-- The painted themes a random choice draws from, or nil for anything else.
function Skin.Pool(key)
    if not DRAWS[key] then return end
    local pool = {}
    for _, each in ipairs(DRAWS[key]) do
        if each ~= Skin.PLAIN and HC.SkinArt[each] then pool[#pool + 1] = each end
    end
    return pool
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

-- The quiet words beside a theme's name.
function Skin.Note(key)
    -- The game's own name can be too long for a card: "High Order Skyborne".
    if key == Skin.MATCH then return RACE_NAMES[Skin.ForRace()] or UnitRace and (UnitRace("player")) or nil end
    if key == Skin.RANDOM then return "Any theme" end
    for _, season in ipairs(Skin.SEASONS) do
        if season.key == key then
            return season.from[2] .. " " .. MONTHS[season.from[1]] .. " - "
                .. season.to[2] .. " " .. MONTHS[season.to[1]]
        end
    end
    return RACE_NAMES[key]
end

local function default()
    local key = HC.spec.skins.default
    return key and exists(key) and key or Skin.PLAIN
end

-- What the player picked there.  Until they do: "race" on Forever, and the
-- default on Retail.
function Skin.Picked()
    local state = HC.State and HC.State()
    local key = state and state.skin
    if key and exists(key) then return key end
    return Skin.MatchesRace() and Skin.MATCH or default()
end

-- The choice in use, which the Themes page marks.
function Skin.Using()
    return Skin.Seasonal() or Skin.Picked()
end

function Skin.ForRace()
    local race = UnitRace and select(2, UnitRace("player"))
    return race and Skin.RACES[race] or default()
end

-- Draws a theme from that group other than `last`. The draw holds until the
-- next one, so everything that asks in between gets the same answer.
local function roll(draw, last)
    local pool = {}
    for _, key in ipairs(DRAWS[draw]) do
        if key ~= last and (key == Skin.PLAIN or HC.SkinArt[key]) then pool[#pool + 1] = key end
    end
    Skin.rolled = pool[math.random(#pool)]
    return Skin.rolled
end

-- The theme that comes to.
function Skin.Chosen()
    if not Skin.Offered() then return Skin.PLAIN end
    local key = Skin.Using()
    if DRAWS[key] then return Skin.rolled or roll(key) end
    return key == Skin.MATCH and Skin.ForRace() or key
end

-- The window latches its theme as it's built, because everything on it is
-- drawn once.  Choose moves on to another theme's window.
function Skin.Latch()
    Skin.latched = Skin.Chosen()
end

function Skin.Key()
    return Skin.latched or Skin.Chosen()
end

-- Makes a change to what's saved, then shows the theme that comes to.  Puts it
-- all back if that can't be built.
local function change(fn)
    local state, from = HC.State(), Skin.Key()
    local skin, seasonal, skipped, rolled = state.skin, state.seasonal, state.seasonSkipped, Skin.rolled
    -- Latched first, so the open window's theme holds until the swap.
    Skin.latched = from
    fn(state, from)
    local key = Skin.Chosen()
    local ok, err = Skin.Swap.To(key)
    if not ok then
        state.skin, state.seasonal, state.seasonSkipped, Skin.rolled = skin, seasonal, skipped, rolled
        HC.Print(Skin.Label(key) .. " could not be built: " .. tostring(err))
    end
    return ok
end

function Skin.Choose(key)
    return change(function(state, from)
        local season, id = Skin.Season()
        if key == season then
            state.seasonal, state.seasonSkipped = nil, nil
            return
        end
        if season then state.seasonSkipped = id end
        state.skin = key ~= Skin.MATCH and key or nil
        if DRAWS[key] then roll(key, from) end
    end)
end

function Skin.SeasonalOn()
    return HC.State().seasonal ~= false
end

function Skin.SetSeasonal(on)
    return change(function(state)
        if on then state.seasonal, state.seasonSkipped = nil, nil else state.seasonal = false end
    end)
end

-- Settings is about to open. On a random choice that means another theme, and a holiday
-- may have started or ended.  Not the first time, when there's nothing to
-- change from, or while a question or a copy box is up, since changing would
-- close it unanswered.
function Skin.Opening()
    if not Skin.Offered() then return end
    local settings, copy = HC.Settings, HC.Copy and HC.Copy.frame
    if not settings.window or settings:IsShown() then return end
    if HC.Dialog:IsShown() or (copy and copy:IsShown()) then return end
    local from, rolled = Skin.Key(), Skin.rolled
    Skin.latched, Skin.today = from, nil
    local using = Skin.Using()
    if DRAWS[using] then roll(using, from) end
    local key = Skin.Chosen()
    local ok, err = Skin.Swap.To(key)
    if not ok then
        Skin.rolled = rolled
        HC.Print(Skin.Label(key) .. " could not be built: " .. tostring(err))
    end
end

-- Colours for a painted theme: sampled from its art where they sit on it, and
-- the plain theme's for everything else.  Quiet text is lifted a little,
-- since painted boards are never one flat shade.
local function colours(art)
    local c, plain = art.colours, T.registry.modern.colours
    local function shade(role, by, alpha)
        local v = c[role]
        return { math.min(1, v[1] * by), math.min(1, v[2] * by), math.min(1, v[3] * by), alpha or 1 }
    end
    return setmetatable({
        outer = shade("content", 0.7, 0.98), rail = shade("rail", 1), content = shade("content", 1),
        header = shade("content", 1.1), raised = shade("raised", 1), field = shade("field", 1),
        menu = shade("raised", 1), hover = shade("raised", 1.7), edge = shade("edge", 1),
        menuEdge = shade("lit", 0.8), menuActive = shade("lit", 1, 0.22), stripe = shade("lit", 1, 0.05),
        muted = { 0.70, 0.67, 0.63, 1 }, section = { 0.76, 0.72, 0.66, 1 },
    }, { __index = plain })
end

local themes = {}
function Skin.Theme()
    local key = Skin.Key()
    if key == Skin.PLAIN then return nil end
    if not themes[key] then
        local art = HC.SkinArt[key]
        themes[key] = { label = art.name, available = true, colours = colours(art), art = art, key = key }
    end
    return themes[key], key
end

function Skin.Media(name, shared, key)
    return "Interface\\AddOns\\" .. tostring(addonName) .. "\\Libs\\HammerCore\\Skins\\"
        .. (shared and "" or (key or Skin.Key()) .. "\\") .. name
end

-- ── Pieces ─────────────────────────────────────────────────────────────────

local function smooth(texture)
    -- Without these, neighbouring pieces round to different pixels and leave
    -- hairlines at some UI scales.
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end

local function piece(frame, layer, level, file, shared)
    local texture = smooth(frame:CreateTexture(nil, layer, nil, level))
    -- A frame goes on using the art it started with.
    texture:SetTexture(Skin.Media(file, shared, frame.hcSkin and frame.hcSkin.key))
    return texture
end

local function place(texture, frame, x, y, w, h, u0, u1, v0, v1)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    texture:SetSize(w, h)
    texture:SetTexCoord(u0, u1, v0, v1)
    texture:Show()
    return texture
end

Skin.Piece, Skin.Place = piece, place

-- Fills an area with the theme's plain board, flipping every other tile.
local function board(frame, pool, layer, level, x, y, w, h)
    local count = 0
    for row = 0, math.ceil(h / BOARD_H) - 1 do
        for column = 0, math.ceil(w / BOARD_W) - 1 do
            count = count + 1
            local tile = pool[count] or piece(frame, layer, level, "Board.blp")
            pool[count] = tile
            local tw, th = math.min(BOARD_W, w - column * BOARD_W), math.min(BOARD_H, h - row * BOARD_H)
            local u, v = tw / BOARD_W, th / BOARD_H
            local u0, u1, v0, v1 = 0, u, 0, v
            if column % 2 == 1 then u0, u1 = 1, 1 - u end
            if row % 2 == 1 then v0, v1 = 1, 1 - v end
            place(tile, frame, x + column * BOARD_W, y + row * BOARD_H, tw, th, u0, u1, v0, v1)
        end
    end
    for index = count + 1, #pool do pool[index]:Hide() end
end

-- ── Panels, buttons and fields ─────────────────────────────────────────────

-- The painted part for each background role, its natural height and the most
-- it may grow before the middle takes over.
local PARTS = {
    card = { height = 64, most = 1 }, cardsel = { height = 64, most = 1 },
    button = { height = 30, most = 1.3 }, field = { height = 30, most = 1.3 },
}
local ROLE = { field = "field", rail = "field", outer = "window" }
-- How wide a card's painted edge is, in the same units as its height.
local RIM = 4

local function slices(frame, name, level)
    local set = { name = name }
    for index = 1, 9 do
        -- The centre goes underneath, so a panel's own scene or stripes sit on it.
        set[index] = piece(frame, "BACKGROUND", level, "Controls.blp")
    end
    return set
end

-- Lays the nine pieces out for the frame's size.  A frame shorter than the
-- part shrinks the whole part; a narrow one loses plain middle, then the
-- inside of its corners.
local function layout(frame, set, hollow)
    local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
    if w < 2 or h < 2 then return end
    local art = frame.hcSkin.art
    local rect, part = art.parts[set.name], PARTS[set.name]
    local px, py, pw, ph = rect[1], rect[2], rect[3], rect[4]
    local unit = ph / part.height
    local k = math.min(part.most, h / part.height)
    local whole = h <= part.height * part.most + 0.01
    local cx = whole and pw * 0.32 / unit * k or ph * 0.36 / unit * k
    cx = math.min(cx, w / 2)
    local cy = math.min(ph * 0.36 / unit * k, h / 2)
    -- A window's own board runs right up to the rim, so none of the card's
    -- darker middle may come along with it.
    if hollow then cx, cy = math.min(RIM * k, w / 2), math.min(RIM * k, h / 2) end
    local tx, ty = cx * unit / k, cy * unit / k
    local xs = { 0, cx, w - cx, w }
    local ys = { 0, cy, h - cy, h }
    local us = { px, px + tx, px + pw - tx, px + pw }
    local vs = { py, py + ty, py + ph - ty, py + ph }
    for row = 1, 3 do
        for column = 1, 3 do
            local texture = set[(row - 1) * 3 + column]
            local tw, th = xs[column + 1] - xs[column], ys[row + 1] - ys[row]
            if tw <= 0.01 or th <= 0.01 or (hollow and row == 2 and column == 2) then
                texture:Hide()
            else
                place(texture, frame, xs[column], ys[row], tw, th, us[column] / SHEET, us[column + 1] / SHEET,
                    vs[row] / SHEET, vs[row + 1] / SHEET)
            end
        end
    end
end

local function each(set, fn)
    for index = 1, 9 do fn(set[index]) end
end

local function refresh(frame)
    local look = frame.hcSkin
    if look.board then
        board(frame, look.board, "BACKGROUND", -8, 3, 3, math.max(1, (frame:GetWidth() or 0) - 6),
            math.max(1, (frame:GetHeight() or 0) - 6))
    end
    layout(frame, look.base, look.board ~= nil)
    if look.board and look.alpha then
        for _, tile in ipairs(look.board) do tile:SetAlpha(look.alpha) end
    end
    if look.lit then layout(frame, look.lit) end
end

-- Which role a colour came from.  Controls set their state by passing a role's
-- colour, so the painted version reads the state back from it.
local function roleOf(r, g, b, a, ...)
    local palette = T.Active().colours
    for index = 1, select("#", ...) do
        local role = select(index, ...)
        local c = palette[role]
        if c and c[1] == r and c[2] == g and c[3] == b and (a == nil or c[4] == a) then return role end
    end
end

local function paint(frame)
    local look = frame.hcSkin
    local selected = look.border == "accent" or look.border == "selected"
    local hovered = not selected and (look.border == "menuEdge" and look.role ~= "menu"
        or look.fill == "hover" or look.fill == "menuActive")
    if selected and not look.lit then
        look.lit = slices(frame, "cardsel", -6)
        each(look.lit, function(t) t:SetAlpha(0.72) end)
        layout(frame, look.lit)
    end
    if look.lit then
        each(look.lit, function(t) t:SetVertexColor(1, 1, 1, selected and 1 or 0) end)
    end
    if hovered and not look.glow then
        look.glow = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
        look.glow:SetPoint("TOPLEFT", 3, -3)
        look.glow:SetPoint("BOTTOMRIGHT", -3, 3)
        look.glow:SetBlendMode("ADD")
        local glow = look.art.glow
        look.glow:SetColorTexture(glow[1], glow[2], glow[3], 0.13)
    end
    if look.glow then look.glow:SetShown(hovered) end
    local dim = look.pressed and 0.72 or 1
    local red = look.border == "danger"
    each(look.base, function(t) t:SetVertexColor(dim, dim * (red and 0.58 or 1), dim * (red and 0.52 or 1)) end)
end

-- Draws a bordered panel for its background role; `part` overrides the choice.
function Skin.Surface(frame, background, border, part)
    part = part or ROLE[background] or "card"
    local framed = part == "window" and "card" or part
    local look = frame.hcSkin
    if not look then
        look = { art = T.Skin(), key = Skin.Key() }
        frame.hcSkin = look
        if frame.SetBackdrop then frame:SetBackdrop(nil) end
        look.base = slices(frame, framed, -7)
        frame:HookScript("OnSizeChanged", refresh)
        frame:HookScript("OnShow", refresh)
        frame.SetBackdropColor = function(self, r, g, b, a)
            look.fill = roleOf(r, g, b, a, "hover", "menuActive")
            paint(self)
        end
        frame.SetBackdropBorderColor = function(self, r, g, b, a)
            look.border = roleOf(r, g, b, a, "danger", "accent", "selected", "menuEdge")
            paint(self)
        end
    end
    look.base.name = framed
    look.board = part == "window" and (look.board or {}) or nil
    look.role, look.fill, look.border = background, nil, border
    refresh(frame)
    paint(frame)
    return frame
end

-- How solid a painted window's board is; its frame, words and controls never
-- fade.
function Skin.Opacity(frame, alpha)
    frame.hcSkin.alpha = alpha
    refresh(frame)
end

-- The title strip of an addon's own window: the board in shade, with the
-- theme's thin frame along the bottom.
local STRIP = 12
function Skin.Header(bar)
    local shade = bar:CreateTexture(nil, "BACKGROUND", nil, -4)
    shade:SetColorTexture(0, 0, 0, 0.3)
    shade:SetPoint("TOPLEFT", 3, -3)
    shade:SetPoint("BOTTOMRIGHT", -3, 0)
    local length, pool = T.Skin().bar * STRIP / 16, {}
    bar.hcSkin = { key = Skin.Key() }
    local function lay()
        local width, count = (bar:GetWidth() or 0) - 6, 0
        local x = 0
        while x < width do
            count = count + 1
            local w = math.min(length, width - x)
            local u, flip = w / length, count % 2 == 0
            local strip = pool[count] or piece(bar, "BORDER", 0, "Bar.blp")
            pool[count] = strip
            strip:ClearAllPoints()
            strip:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 3 + x, -STRIP / 2)
            strip:SetSize(w, STRIP)
            strip:SetTexCoord(flip and 1 or 0, flip and 1 - u or u, 0, 1)
            strip:Show()
            x = x + w
        end
        for index = count + 1, #pool do pool[index]:Hide() end
    end
    bar:HookScript("OnSizeChanged", lay)
    bar:HookScript("OnShow", lay)
    lay()
    return shade
end

-- A button that sinks while it's held.
function Skin.Pressable(button)
    if not button.hcSkin then return end
    button:HookScript("OnMouseDown", function(self)
        if self.enabled == false then return end
        self.hcSkin.pressed = true
        paint(self)
    end)
    local function release(self)
        self.hcSkin.pressed = nil
        paint(self)
    end
    button:HookScript("OnMouseUp", release)
    button:HookScript("OnHide", release)
end

-- One of the small whole parts: the X or a round knob.
function Skin.Part(texture, name, height)
    local rect = T.Skin().parts[name]
    texture:SetTexture(Skin.Media("Controls.blp"))
    texture:SetTexCoord(rect[1] / SHEET, (rect[1] + rect[3]) / SHEET, rect[2] / SHEET, (rect[2] + rect[4]) / SHEET)
    texture:SetSize(height * rect[3] / rect[4], height)
    return texture
end

-- A slider's track and thumb: a dark groove with a thin rim, and the round knob.
function Skin.Slider(slider, track, thumb)
    T.Fill(track, "field")
    track:SetHeight(4)
    local rim = T.Fill(slider:CreateTexture(nil, "BACKGROUND", nil, -1), "menuEdge")
    rim:SetPoint("TOPLEFT", track, -1, 1)
    rim:SetPoint("BOTTOMRIGHT", track, 1, -1)
    thumb:SetVertexColor(1, 1, 1)
    Skin.Part(thumb, "knob", 20)
end

-- A scroll thumb: a short length of the window's bottom frame, stood upright.
function Skin.Thumb(texture)
    texture:SetTexture(Skin.Media("Bar.blp"))
    local u0, u1 = 0.30, 0.30 + 168 / 512
    texture:SetTexCoord(u0, 1, u1, 1, u0, 0.3, u1, 0.3)
    texture:SetSize(8, 48)
    return texture
end

-- ── The window ─────────────────────────────────────────────────────────────

local function lightColour(art, by)
    local g, c = art.glow, art.colours.rail
    return g[1] * by + c[1], g[2] * by + c[2], g[3] * by + c[3]
end

-- The header band across the whole window: its left and right halves, with
-- mirrored board between them in a wider window.
local function header(frame, width)
    local mid, spare = Skin.WIDTH / 2, width - Skin.WIDTH
    local function band(file, layer, level, y, h, sheetH, pixels)
        local v = pixels / sheetH
        local u = function(x) return x * 2 / 2048 end
        place(piece(frame, layer, level, file), frame, 0, y, mid, h, u(0), u(mid), 0, v)
        place(piece(frame, layer, level, file), frame, width - mid, y, mid, h, u(mid), u(Skin.WIDTH), 0, v)
        if spare > 0 then
            local pairs = math.ceil(spare / 300)
            local s = spare / pairs / 2
            for index = 0, pairs - 1 do
                local x = mid + index * s * 2
                place(piece(frame, layer, level, file), frame, x, y, s, h, u(mid), u(mid - s), 0, v)
                place(piece(frame, layer, level, file), frame, x + s, y, s, h, u(mid - s), u(mid), 0, v)
            end
        end
    end
    band("Header.blp", "BACKGROUND", -8, 0, Skin.HEADER, 256, 256)
    -- The lower frame again, cut out, so a light can shine from behind it.
    band("HeaderFrame.blp", "BORDER", 2, Skin.HEADER / 2, Skin.HEADER / 2, 128, 128)
end

-- Side art hangs to the bottom of the window; a taller one mirrors the plain
-- top of it upwards.
local function upright(frame, file, layer, level, x, w, h)
    local spare = h - BODY
    if spare > 0 then
        place(piece(frame, layer, level, file), frame, x, 0, w, spare, 0, 1, spare / BODY, 0)
    end
    place(piece(frame, layer, level, file), frame, x, math.max(0, spare), w, math.min(h, BODY), 0, 1,
        math.max(0, -spare) / BODY, 1)
end

-- frames = { window, header, rail, host, footer }; sizes are the window's own.
function Skin.Window(frames, width, height)
    local art = T.Skin()
    local tall = height - Skin.HEADER
    header(frames.header, width)
    upright(frames.rail, "Rail.blp", "BACKGROUND", -8, 0, Skin.RAIL, tall)
    upright(frames.rail, "RailFrame.blp", "BORDER", 2, 0, Skin.RAIL / 8, tall)

    local back = CreateFrame("Frame", nil, frames.window)
    back:SetPoint("TOPLEFT", Skin.RAIL, -Skin.HEADER)
    back:SetPoint("BOTTOMRIGHT", 0, 0)
    back:SetFrameLevel(frames.window:GetFrameLevel())
    board(back, {}, "BACKGROUND", -8, 0, 0, width - Skin.RAIL, tall)
    -- The footer is the same board in shade.
    local shade = back:CreateTexture(nil, "BACKGROUND", nil, -7)
    shade:SetColorTexture(0, 0, 0, 0.28)
    shade:SetPoint("BOTTOMLEFT")
    shade:SetPoint("BOTTOMRIGHT")
    shade:SetHeight(frames.footer:GetHeight())

    -- Strands, the right and bottom frame and the header's shadow lie over the
    -- pages.  They never take the mouse.
    local front = CreateFrame("Frame", nil, frames.window)
    front:SetPoint("TOPLEFT", 0, -Skin.HEADER)
    front:SetPoint("BOTTOMRIGHT", 0, 0)
    front:SetFrameLevel(frames.window:GetFrameLevel() + 90)
    front:EnableMouse(false)
    local shadow = T.Icon(front:CreateTexture(nil, "BACKGROUND"), "Fade.tga")
    shadow:SetVertexColor(0, 0, 0, 0.45)
    shadow:SetPoint("TOPLEFT")
    shadow:SetPoint("TOPRIGHT")
    shadow:SetHeight(9)
    local x, flip = width - 60, false
    while x > Skin.RAIL do
        local w = math.min(art.bar, x - Skin.RAIL)
        local u = w / art.bar
        place(piece(front, "BORDER", 0, "Bar.blp"), front, x - w, tall - 16, w, 16,
            flip and u or 1 - u, flip and 0 or 1, 0, 1)
        x, flip = x - w, not flip
    end
    upright(front, "Edge.blp", "ARTWORK", 0, width - 60, 60, tall)
    local hang = math.min(art.hang, tall)
    place(piece(front, "OVERLAY", 0, "Strands.blp"), front, 0, 0, 40, hang, 0, 0.5, 0, hang / art.hang)
    place(piece(front, "OVERLAY", 0, "Strands.blp"), front, width - 40, 0, 40, hang, 0.5, 1, 0, hang / art.hang)

    local function light(frame, file, w, h)
        local texture = piece(frame, "BORDER", 1, file, true)
        texture:SetBlendMode("ADD")
        texture:SetVertexColor(lightColour(art, art.amount))
        texture:SetSize(w, h)
        texture:Hide()
        return texture
    end
    Skin.tabLight = light(frames.header, "TabGlow.tga", 150, 62)
    Skin.menuLight = light(frames.rail, "MenuGlow.tga", 200, 68)
    Skin.front, Skin.back = front, back
    Skin.Life.Build({ window = frames.window, Header = frames.header, Rail = frames.rail, Edge = front }, art,
        width, tall)
end

-- Moves the light to the selected tab or menu entry.
function Skin.Light(texture, button)
    if not texture then return end
    texture:ClearAllPoints()
    if not button then texture:Hide(); return end
    if texture == Skin.tabLight then
        texture:SetPoint("BOTTOM", button, "BOTTOM", 0, -Skin.TAB_LIFT)
    else
        texture:SetPoint("LEFT", button, "LEFT", 0, 0)
    end
    texture:Show()
end
-- How far the tabs stand off the bottom of the header, clear of its frame.
Skin.TAB_LIFT = 18
