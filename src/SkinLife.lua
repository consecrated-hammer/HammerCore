local _, ns = ...
local HC = ns.HammerCore
local Skin = HC.Skin

-- Small movements in the painted themes: flames flicker and lean, coals glow,
-- leaves sway, water ripples and a few sparks drift up.  What moves and where
-- comes from LIFE in tools/build_skins.py.
--
-- It all lies over the still art, so with it off the window looks as painted.
-- One timer per window does the work, and a hidden window's timer doesn't run.

local Life = { all = {} }
Skin.Life = Life

local STEP = 1 / 30
local sin, floor, pi = math.sin, math.floor, math.pi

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

local LAYER = { Header = { "BACKGROUND", -7, "BORDER", 1 }, Rail = { "BACKGROUND", -7, "BORDER", 1 },
    Edge = { "ARTWORK", 1, "ARTWORK", 2 } }

local function step(life, t)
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
    local life = { glows = {}, bends = {}, motes = {}, textures = {}, time = 0 }
    -- A piece's own art: where it starts in its frame, and its size.
    local PIECE = {
        Header = { file = "Header.blp", x = 0, y = 0, w = 1024, h = Skin.HEADER },
        Rail = { file = "Rail.blp", x = 0, y = tall - Skin.BODY, w = Skin.RAIL, h = Skin.BODY },
        Edge = { file = "Edge.blp", x = width - 60, y = tall - Skin.BODY, w = 60, h = Skin.BODY },
    }
    local function add(frame, layer, level, file, shared)
        local texture = Skin.Piece(frame, layer, level, file, shared)
        -- Snapping to whole pixels would turn a slow drift into little jumps.
        if texture.SetSnapToPixelGrid then
            texture:SetSnapToPixelGrid(false)
            texture:SetTexelSnappingBias(0)
        end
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
