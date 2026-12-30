local _, ns = ...
local HC = ns.HammerCore
local T = HC.Theme

-- Something small from the theme turns up beside More addons: a leaf drifts
-- down, a frog hops over, a cog rolls in.  It arrives once each time settings
-- open, then sits still.  Opening the page sends it away until the list gains
-- an addon.  With theme effects off it's simply there.

local Visitor = {}
HC.Visitor = Visitor

local DELAY, LEAVE = 0.7, 0.45
local SHEET, CELL, REACH = 256, 64, 26.5
local HALF = 13
local sin, cos, exp, abs, min, max, pi = math.sin, math.cos, math.exp, math.abs, math.min, math.max, math.pi

local function smooth(x)
    x = max(0, min(1, x))
    return x * x * (3 - 2 * x)
end

-- Falls from `h`, then bounces lower and lower.  Returns how high it is.
local function bounce(t, h, fall)
    if t < fall then return h * (1 - (t / fall) ^ 2) end
    t = t - fall
    for _, part in ipairs({ { 0.34, 0.16 }, { 0.2, 0.05 } }) do
        if t < part[1] then
            local at = t / part[1]
            return h * part[2] * 4 * at * (1 - at)
        end
        t = t - part[1]
    end
    return 0
end

-- Swings from side to side on the way down, tipping into each swing.
local function flutter(t, time, wide, turns, lean, rest)
    local at = min(1, t / time)
    local left = 1 - smooth(at)
    return wide * left * sin(at * turns * 2 * pi), 48 * (1 - at) ^ 1.15, rest + lean * left * cos(at * turns * 2 * pi), smooth(at * 6)
end

-- How each one arrives.  `move` returns, for `t` seconds in, how far right of
-- and above its resting place it is, its angle clockwise, its strength and its
-- picture.  By `time` it's at rest.
local KINDS = {
    glint = { cell = 15, time = 1.3, move = function(t)
        local at = min(1, t / 1.3)
        return 0, 0, 90 * smooth(at), smooth(at * 4), 15, 0.75 + 0.55 * sin(pi * at)
    end },
    ivy = { cell = 2, time = 2.8, move = function(t)
        return flutter(t, 2.8, 15, 1.75, 42, 14)
    end },
    moonwell = { cell = 14, time = 3.2, glow = true, move = function(t)
        local at = min(1, t / 3.2)
        local left = 1 - smooth(at)
        return 52 * left + 9 * left * sin(t * 4.1), 26 * left * sin(t * 2.3 + 0.6), 0, smooth(at * 5), 14, 1 + 0.16 * left * sin(t * 7)
    end },
    stable = { cell = 1, time = 1.9, move = function(t)
        return 0, bounce(t, 42, 0.38), 34 * exp(-2.6 * t) * cos(t * 11) * smooth((1.9 - t) / 0.4), smooth(t * 8)
    end },
    forge = { cell = 3, time = 1.7, move = function(t)
        local at = min(1, t / 0.75)
        return 44 * (1 - at), 34 * 4 * at * (1 - at) * 0.8, 300 * (1 - smooth(t / 1.1)), smooth(t * 8)
    end },
    crypt = { cell = 4, time = 2.6, move = function(t)
        local at = min(1, t / 2.6)
        local left = 1 - smooth(at)
        local beat = sin(t * 19)
        return 60 * left, 30 * left + 11 * sin(at * 9) * left + 2 * left * beat, 10 * left * sin(t * 5), smooth(at * 6),
            at < 0.93 and beat < 0 and 5 or 4
    end },
    tusk = { cell = 13, time = 1.5, move = function(t)
        local at = min(1, t / 0.55)
        local shake = t > 0.55 and 9 * exp(-6 * (t - 0.55)) * sin((t - 0.55) * 46) * smooth((1.5 - t) / 0.3) or 0
        return 64 * (1 - at), 30 * (1 - at) * at * 2, 24 - 720 * (1 - at) + shake, smooth(t * 9)
    end },
    -- A footman's shield, thrown in spinning.
    castle = { cell = 6, time = 1.9, move = function(t)
        local at = min(1, t / 0.9)
        local rock = t > 0.9 and 13 * exp(-3.6 * (t - 0.9)) * sin((t - 0.9) * 15) * smooth((1.9 - t) / 0.3) or 0
        return 60 * (1 - at), 26 * 4 * at * (1 - at) * 0.8, rock - 360 * (1 - at), smooth(t * 8)
    end },
    cog = { cell = 7, time = 1.9, move = function(t)
        local x = 62 * (1 - smooth(t / 1.6)) - 3 * sin(pi * smooth((t - 1.2) / 0.7))
        return x, 0, x / HALF * 180 / pi, smooth(t * 6)
    end },
    voodoo = { cell = 8, time = 1.9, move = function(t)
        local hop = min(1, max(0, t / 0.5))
        local again = min(1, max(0, (t - 0.95) / 0.5))
        local up = 4 * hop * (1 - hop) + 4 * again * (1 - again)
        return 56 - 28 * hop - 28 * again, 15 * up, 0, smooth(t * 8), up > 0.02 and 9 or 8
    end },
    totem = { cell = 10, time = 3.2, move = function(t)
        return flutter(t, 3.2, 19, 1.5, 34, 0)
    end },
    -- A wind chime let down on its rope, swinging from the top of it.
    zephyr = { cell = 11, time = 3, move = function(t)
        local swing = 26 * exp(-1.1 * t) * sin(t * 6.2 + 0.9) * smooth((3 - t) / 0.7)
        local a = swing * pi / 180
        return -12 * sin(a), 12 * (1 - cos(a)) + 34 * (1 - smooth(t / 1.1)), swing, smooth(t * 5)
    end },
    winterveil = { cell = 12, time = 1.4, move = function(t)
        return 0, bounce(t, 42, 0.38), 9 * exp(-3.4 * t) * sin(t * 13) * smooth((1.4 - t) / 0.3), smooth(t * 8)
    end },
}
Visitor.KINDS = KINDS

local function effects()
    return not (HC.Skin and HC.Skin.Life) or HC.Skin.Life.On()
end

function Visitor.On()
    return HC.State().moreAddonsVisitor ~= false
end

function Visitor.SetOn(on)
    HC.State().moreAddonsVisitor = on and true or false
    Visitor:Refresh()
end

-- Whether the list has an addon the player hasn't seen on the page.
function Visitor.Due()
    if not Visitor.On() then return false end
    local seen = HC.State().moreAddonsSeen
    local banner, cards = HC.MoreAddons.List()
    if not banner then return false end
    if type(seen) ~= "table" or not seen[banner.name] then return true end
    for _, addon in ipairs(cards) do
        if not seen[addon.name] then return true end
    end
    return false
end

local function markSeen()
    local seen = {}
    local banner, cards = HC.MoreAddons.List()
    if banner then seen[banner.name] = true end
    for _, addon in ipairs(cards) do seen[addon.name] = true end
    HC.State().moreAddonsSeen = seen
end

local function draw(frame, t, strength)
    local x, y, angle, alpha, cell, size = frame.kind.move(t)
    cell, size = (cell or frame.kind.cell) - 1, size or 1
    local texture = frame.texture
    -- The box stays put while what's read from the sheet turns, clear of its neighbours.
    local c, s = cos(angle * pi / 180) * REACH, sin(angle * pi / 180) * REACH
    local u, v = (cell % 4 + 0.5) * CELL, (math.floor(cell / 4) + 0.5) * CELL
    texture:SetTexCoord((u - c - s) / SHEET, (v + s - c) / SHEET, (u - c + s) / SHEET, (v + s + c) / SHEET,
        (u + c - s) / SHEET, (v - s - c) / SHEET, (u + c + s) / SHEET, (v - s + c) / SHEET)
    texture:SetSize(HALF * 2 * size, HALF * 2 * size)
    texture:SetPoint("CENTER", frame, "LEFT", frame.x + x, y)
    texture:SetAlpha(alpha * (strength or 1))
end

local function step(frame, elapsed)
    -- A long hitch isn't caught up, so nothing jumps.
    frame.time = frame.time + min(elapsed, 0.1)
    if frame.leaving then
        local at = frame.time / LEAVE
        if at >= 1 then frame:Hide() return end
        draw(frame, frame.kind.time, 1 - smooth(at))
        return
    end
    local t = frame.time - DELAY
    if t < 0 then return end
    if t >= frame.kind.time then
        t = frame.kind.time
        frame:SetScript("OnUpdate", nil)
    end
    draw(frame, t)
end

-- Builds the visitor for the More addons `button`, whose words start at `inset`.
function Visitor.Attach(button, inset)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetAllPoints()
    frame:SetFrameLevel((button:GetFrameLevel() or 0) + 8)
    frame:EnableMouse(false)
    frame.kind = T.Skin() and KINDS[HC.Skin.Key()] or KINDS.glint
    frame.x = inset + (button.Text:GetStringWidth() or 70) + 20
    frame.texture = frame:CreateTexture(nil, "OVERLAY")
    frame.texture:SetTexture(T.Media("Visitors.blp"))
    if frame.texture.SetSnapToPixelGrid then
        frame.texture:SetSnapToPixelGrid(false)
        frame.texture:SetTexelSnappingBias(0)
    end
    if frame.kind.glow then frame.texture:SetBlendMode("ADD") end
    frame:Hide()
    button.visitor = frame
end

local function current()
    local button = HC.Settings.buttons and HC.Settings.buttons[HC.Pages.moreAddons.name]
    return button and button.visitor
end

-- Settings opened: it arrives if there's something new on the page.
function Visitor:Arrive()
    local frame = current()
    if not frame then return end
    frame.leaving, frame.time = nil, 0
    if not Visitor.Due() then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
        return
    end
    frame:Show()
    if effects() then
        frame.texture:SetAlpha(0)
        frame:SetScript("OnUpdate", step)
    else
        frame:SetScript("OnUpdate", nil)
        draw(frame, frame.kind.time)
    end
end

-- The player is looking at the page now.
function Visitor:Opened()
    local frame = current()
    markSeen()
    if not frame or not frame:IsShown() or frame.leaving then return end
    if not effects() or frame.time < DELAY then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
        return
    end
    frame.leaving, frame.time = true, 0
    frame:SetScript("OnUpdate", step)
end

function Visitor:Refresh()
    local frame = current()
    if not frame then return end
    if not Visitor.Due() then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    elseif not frame:IsShown() then
        self:Arrive()
    end
end
