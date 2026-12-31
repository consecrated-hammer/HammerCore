local _, ns = ...
local HC = ns.HammerCore
local Skin = HC.Skin

-- Small movements in the painted themes: flames flicker and lean, coals glow,
-- leaves sway, water ripples, gears turn, chimes swing and a few sparks drift
-- up.  A wisp wanders.  In four themes something also builds up at the foot of the
-- menu (SkinScene.lua).  What moves and where comes from LIFE in tools/build_skins.py.
--
-- Most of it lies over the still art.  Gears, needles and hanging things are cut
-- out of the art instead, so with this off they stay, at rest where they were painted.
-- One timer per window does the work, and a hidden window's timer doesn't run.

local Life = { all = {} }
Skin.Life = Life

local STEP = 1 / 30
local sin, cos, floor, pi = math.sin, math.cos, math.floor, math.pi

function Life.On()
    local state = HC.State and HC.State()
    return not state or state.themeEffects ~= false
end

-- How bright a light is just now, 0 to 1.  Uneven waves never settle into a
-- beat, and `seed` keeps neighbours out of step.
local LEVEL = {
    flame = function(t, seed)
        local gust = 0.5 + 0.5 * sin(t * 0.63 + seed * 2.1)
        return 0.52 + 0.12 * sin(t * 2.3 + seed) + (0.10 + 0.08 * gust) * sin(t * 8.7 + seed * 3)
            + (0.05 + 0.08 * gust) * sin(t * 14.9 + seed * 5)
    end,
    coal = function(t, seed)
        return 0.48 + 0.30 * sin(t * 1.1 + seed * 2.4) + 0.14 * sin(t * 2.7 + seed) + 0.06 * sin(t * 6.1 + seed * 4)
    end,
    breath = function(t, seed)
        return 0.5 + 0.42 * sin(t * 1.05 + seed * 1.7) + 0.08 * sin(t * 2.6 + seed)
    end,
}

-- Where a bend's middle is just now, sideways and up, -1 to 1.
local LEAN = {
    flame = function(t, seed)
        local gust = 0.55 + 0.45 * sin(t * 0.63 + seed * 2.1)
        return gust * (0.6 * sin(t * 2.4 + seed) + 0.3 * sin(t * 5.7 + seed * 2) + 0.1 * sin(t * 11 + seed)),
            0.5 * sin(t * 6.8 + seed * 3) + 0.4 * sin(t * 10.3 + seed)
    end,
    leaf = function(t, seed)
        return 0.7 * sin(t * 0.9 + seed * 2) + 0.3 * sin(t * 1.7 + seed), 0.8 * sin(t * 1.2 + seed)
    end,
    water = function(t, seed)
        return 0.7 * sin(t * 1.3 + seed) + 0.3 * sin(t * 2.9), 0.7 * sin(t * 1.9 + seed) + 0.3 * sin(t * 3.7)
    end,
}

-- A different number from 0 to 1 for each pair, the same every time.
local function scatter(a, b)
    local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
    return v - floor(v)
end
Life.Scatter = scatter

-- From 0 to 1, easing in and out.
local function smooth(x)
    x = math.max(0, math.min(1, x))
    return x * x * (3 - 2 * x)
end
Life.Smooth = smooth

local LAYER = { Header = { "BACKGROUND", -7, "BORDER", 1 }, Rail = { "BACKGROUND", -7, "BORDER", 1 },
    Edge = { "ARTWORK", 1, "ARTWORK", 2 } }

-- A gust crosses the window from the left, so things further right catch it later.
local function gust(t, x)
    t = t - x / 260
    return 0.5 + 0.3 * sin(t * 0.47) + 0.2 * sin(t * 1.13 + 1)
end

-- How far a cut-out part has turned just now, in degrees clockwise, then how far
-- it has moved right and down, and its strength.  Without a time it's at rest.
local TURN = {
    gear = function(t, part, scene) return t and (t + (scene and scene.wound or 0)) * part.a % 360 or 0 end,
    -- Pressure builds in fits and starts, then the valve lets it go.  With a
    -- scene running, it shows how built up that is instead.
    needle = function(t, part, scene)
        if not t then return part.a end
        if scene and scene.pressure then return -118 + 236 * math.max(0, math.min(1, scene.pressure)) end
        local round = floor(t / part.b)
        local at = t / part.b - round
        local low, high = 0.18 + 0.12 * scatter(round, 1), 0.68 + 0.26 * scatter(round, 2)
        local last = round > 0 and 0.68 + 0.26 * scatter(round - 1, 2) or low
        local fall = smooth(at / 0.07)
        local level = last + (low - last) * fall + (high - low) * smooth((at - 0.12) / 0.8)
        if at < 0.2 then level = level + 0.07 * fall * math.exp(-at * 26) * sin(at * 150) end
        level = level + (0.004 + 0.016 * at) * (sin(t * 17) + sin(t * 29.3)) + 0.025 * sin(t * 1.7)
        return -118 + 236 * math.max(0, math.min(1, level))
    end,
    -- Leans with the wind and rocks harder the harder it blows.
    -- A scene can set one ringing.
    swing = function(t, part, scene)
        if not t then return 0 end
        if scene and scene.chime == part.index and scene.ring > 0 then
            local still = part.a * 0.3 * sin(t * part.b)
            return still + (part.a * 1.2 * sin(t * 9) - still) * scene.ring
        end
        local wind = gust(t, part.x)
        t = t - part.x / 260
        return part.a * ((0.25 + 0.55 * wind) * sin(t * part.b) + 0.2 * wind * sin(t * part.b * 2.3 + 1) - 0.25 * wind)
    end,
    -- Tumbles across now and then.
    drift = function(t, part)
        if not t then return 0, 0, 0, 0 end
        local at = (t / part.b + 0.85) % 1 / 0.6
        if at >= 1 then return 0, 0, 0, 0 end
        return -60 + 250 * at + 38 * sin(at * 15), part.a * at + 7 * sin(at * 15 + 1),
            16 * sin(at * 9) + 9 * sin(at * 15), smooth(at * 7) * smooth((1 - at) * 7)
    end,
    -- A puff of smoke. Two in a row are half a cycle apart, so one fades in as the other goes.
    rise = function(t, part)
        if not t then return 0, 0, 0, 0 end
        local at = (t / part.b + part.index * 0.5) % 1
        return 9 * sin(at * 5 + part.index), 4 * at * sin(t * 0.8 + part.index), -part.a * at, 0.8 * sin(pi * at)
    end,
    -- A light wandering about.  Its layers turn at different speeds, and what
    -- trails it is on the same path a little later.
    wisp = function(t, part)
        if not t then return 0, 0, 0, 0 end
        local spin = t * part.a
        local late = part.b
        t = t - late
        local pulse = 0.62 + 0.1 * sin(t * 1.9) + 0.06 * sin(t * 4.3 + 1)
        return spin % 360, 46 * sin(t * 0.37) + 13 * sin(t * 0.91 + 1),
            15 * sin(t * 0.53 + 2) + 5 * sin(t * 1.6), pulse * math.exp(-1.1 * late)
    end,
}

-- These aren't part of the still picture, so they go when effects are off.
local LOOSE = { drift = true, rise = true, wisp = true }

-- Turning the corners of what's read from the sheet turns the picture, and
-- works whatever else is drawn from the same sheet.  `x`, `y` is the point it
-- turns on and the box is around that, and `shows` is how much of its height
-- does as it tips towards you.
function Life.Read(texture, x, y, scale, w, h, l, u, r, d, angle, shows)
    local c, s = cos(angle * pi / 180) * scale, sin(angle * pi / 180) * scale
    y, h = y * (shows or 1), h * (shows or 1)
    texture:SetTexCoord((x + l * c + u * s) / w, (y - l * s + u * c) / h, (x + l * c + d * s) / w, (y - l * s + d * c) / h,
        (x + r * c + u * s) / w, (y - r * s + u * c) / h, (x + r * c + d * s) / w, (y - r * s + d * c) / h)
end

local function turn(part, t, dim, scene)
    local angle, right, down, strength = TURN[part.kind](t, part, scene)
    Life.Read(part.texture, part.u, part.v, part.scale, part.w, part.h, part.left, part.top, part.right, part.bottom, angle)
    if right then
        part.texture:SetPoint("TOPLEFT", part.frame, "TOPLEFT", part.atX + right, -(part.atY + down))
        part.texture:SetAlpha(strength * (dim or 1))
    elseif scene then
        -- One can be off on an adventure of its own.
        part.texture:SetAlpha(t and scene.lost == part.index and 0 or 1)
    end
end

local function step(life, t)
    if life.heap then Life.Heap.Step(life.heap, t) end
    local dim
    if life.scene then
        Life.Scene.Step(life.scene, t)
        -- The wisp makes way for whoever's visiting.
        local e = life.scene.ended and t - life.scene.ended or 0
        dim = 1 - 0.75 * smooth(e) * smooth((9.6 - e) / 1.2)
    end
    for _, part in ipairs(life.parts) do turn(part, t, dim, life.scene) end
    for index, glow in ipairs(life.glows) do
        glow.texture:SetAlpha(math.max(0, math.min(1, glow.level(t, index) * glow.amount)))
    end
    for index, bend in ipairs(life.bends) do
        local x, y = bend.lean(t, index)
        x, y = x * bend.x, y * bend.y
        -- The four pieces share one corner, which is all that moves.
        for corner = 1, 4 do bend[corner]:SetVertexOffset(5 - corner, x, y) end
    end
    local m = life.motes
    for index, mote in ipairs(m) do
        local at = t / m.life * (0.8 + 0.4 * scatter(index, 3)) + index / #m
        local round = floor(at)
        at = at - round
        local x = m.x + m.w * scatter(round, index) + 5 * sin(t * 0.9 + index * 2) * at
        mote:SetPoint("CENTER", m.frame, "TOPLEFT", x, m.rise * at * (0.6 + 0.4 * scatter(index, round)) - m.y)
        mote:SetAlpha(m.amount * sin(pi * at) * (0.75 + 0.25 * sin(t * 5 + index * 3)))
    end
end

local function show(life)
    local on = Life.On()
    for _, texture in ipairs(life.textures) do texture:SetShown(on) end
    if not on then
        for _, part in ipairs(life.parts) do turn(part, nil, nil, life.scene) end
        if life.scene then Life.Scene.Rest(life.scene) end
    end
    life.driver:SetShown(on)
end

function Life.SetOn(on)
    HC.State().themeEffects = on and true or false
    for _, life in ipairs(Life.all) do show(life) end
end

-- frames = { window, Header, Rail, Edge }, where Edge covers everything under
-- the header.  `tall` is the height below the header, where side art hangs from
-- the bottom.
function Life.Build(frames, art, width, tall)
    local life = { glows = {}, bends = {}, motes = {}, parts = {}, textures = {}, time = 0 }
    -- A piece's own art: where it starts in its frame, and its size.
    local PIECE = {
        Header = { file = "Header.blp", x = 0, y = 0, w = 1024, h = Skin.HEADER },
        Rail = { file = "Rail.blp", x = 0, y = tall - Skin.BODY, w = Skin.RAIL, h = Skin.BODY },
        Edge = { file = "Edge.blp", x = width - 60, y = tall - Skin.BODY, w = 60, h = Skin.BODY },
    }
    local function piece(frame, layer, level, file, shared)
        local texture = Skin.Piece(frame, layer, level, file, shared)
        -- Snapping to whole pixels would turn a slow drift into little jumps.
        if texture.SetSnapToPixelGrid then
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
        end
        return texture
    end
    -- Anything added is hidden when this is off.
    local function add(...)
        local texture = piece(...)
        life.textures[#life.textures + 1] = texture
        return texture
    end

    local columns = #art.glows <= 4 and 2 or 4
    for index, g in ipairs(art.glows) do
        local on, layer = PIECE[g[1]], LAYER[g[1]]
        local texture = add(frames[g[1]], layer[3], layer[4], "Glow.blp")
        texture:SetBlendMode("ADD")
        local column, row = (index - 1) % columns, floor((index - 1) / columns)
        Skin.Place(texture, frames[g[1]], on.x + g[3] - g[5] / 2, on.y + g[4] - g[6] / 2, g[5], g[6],
            column / columns, (column + 1) / columns, row / 2, (row + 1) / 2)
        life.glows[index] = { texture = texture, level = LEVEL[g[2]], amount = g[7] }
    end

    for _, b in ipairs(art.bends) do
        local on, layer, frame = PIECE[b[1]], LAYER[b[1]], frames[b[1]]
        local bend = { lean = LEAN[b[2]], x = b[9], y = b[10] }
        local xs, ys = { b[3], b[7], b[5] }, { b[4], b[8], b[6] }
        for column = 1, 2 do
            for row = 1, 2 do
                -- Ordered as WoW numbers corners: top left, bottom left, top right, bottom right.
                local texture = add(frame, layer[1], layer[2], on.file)
                local x0, x1, y0, y1 = xs[column], xs[column + 1], ys[row], ys[row + 1]
                Skin.Place(texture, frame, on.x + x0, on.y + y0, x1 - x0, y1 - y0,
                    x0 / on.w, x1 / on.w, y0 / on.h, y1 / on.h)
                bend[(column - 1) * 2 + row] = texture
            end
        end
        if bend[1].SetVertexOffset then life.bends[#life.bends + 1] = bend end
    end

    for index, p in ipairs(art.moving) do
        local on, layer, frame = PIECE[p[1]], LAYER[p[1]], frames[p[1]]
        local part = { index = index, kind = p[2], x = p[3], left = p[5], top = p[6], right = p[7], bottom = p[8],
            u = p[9], v = p[10], scale = p[11], a = p[12], b = p[13], w = art.sheet[1], h = art.sheet[2], frame = frame }
        -- In front of the frame and any light on the same spot, and later parts over earlier ones.
        local level = 3 + floor((index - 1) * 5 / #art.moving)
        part.texture = (LOOSE[part.kind] and add or piece)(frame, layer[3], level, "Parts.blp")
        if part.kind == "wisp" then part.texture:SetBlendMode("ADD") end
        part.atX, part.atY = on.x + p[3] + part.left, on.y + p[4] + part.top
        Skin.Place(part.texture, frame, part.atX, part.atY, part.right - part.left, part.bottom - part.top, 0, 1, 0, 1)
        life.parts[index] = part
    end

    if art.heap then
        life.heap = Life.Heap.Build(art.heap, art.sheet, frames.Rail, PIECE.Rail.y, add)
        life.textures[#life.textures + 1] = life.heap.button
    end
    if art.scene then
        life.scene = Life.Scene.Build(art.scene, art.sheet, frames.Rail, PIECE.Rail.y, add, piece)
        life.textures[#life.textures + 1] = life.scene.button
    end

    local m = art.motes
    if m then
        local motes, colour = life.motes, m[9]
        motes.frame, motes.x, motes.y, motes.w = frames.Rail, m[1], m[2] + tall - Skin.BODY, m[3]
        motes.rise, motes.life, motes.amount = m[4], m[5], m[8]
        for index = 1, m[6] do
            local texture = add(frames.Rail, "ARTWORK", 0, "Mote.tga", true)
            texture:SetBlendMode("ADD")
            texture:SetVertexColor(colour[1], colour[2], colour[3])
            texture:SetSize(m[7], m[7])
            motes[index] = texture
        end
    end

    local driver = CreateFrame("Frame", nil, frames.window)
    life.driver = driver
    local waited = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < STEP then return end
        -- A long hitch isn't caught up, so nothing jumps.
        life.time = life.time + math.min(waited, 0.1)
        waited = 0
        step(life, life.time)
    end)
    step(life, 0)
    show(life)
    Life.all[#Life.all + 1] = life
    return life
end
