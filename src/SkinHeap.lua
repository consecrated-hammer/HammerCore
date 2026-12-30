local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life

-- Leaves grow on the vines, drop, and stay where they land until the hollow at
-- the bottom of the menu is full.  Then something clears it, a different thing
-- each time, and it starts again.  Where it all sits is `heap` in LIFE in
-- tools/build_skins.py.  Everything here follows from the time, bar the heap's
-- shape and what clears it, which are drawn at the start of each round.

local sin, cos, floor, pi, exp, min, max = math.sin, math.cos, math.floor, math.pi, math.exp, math.min, math.max
local smooth, scatter = Life.Smooth, Life.Scatter

local COUNT, EVERY = 32, 3.5          -- leaves in a heap, and seconds between them
local HANG = 4                        -- seconds on the vine
local FULL = (COUNT - 1) * EVERY + HANG + 11
local CLEAR = 10                      -- seconds the clearing takes
local ROUND = FULL + CLEAR
local HALF = 17                       -- a leaf's box, from its middle
local THIN = 0.57                     -- the least of a leaf's height that ever shows
local MIDDLE, TOP = 110, 385          -- the hollow's middle, and where the menu's words end

Life.Heap = { COUNT = COUNT, FULL = FULL, ROUND = ROUND, THIN = THIN }

-- What a leaf does once the heap is full: `e` is seconds since, and the rest is
-- how it was lying.  Returns the same, with its strength and how wide it looks.
local CLEARING = {
    -- A gust picks them up from the left.
    wind = function(leaf, e, x, y, angle, shows)
        local f = max(0, e - 1 - (x - 45) / 90 - 1.4 * leaf.luck)
        x = x + 26 * f + 34 * f * f
        return x, y - 62 * f * smooth(f * 2) + 9 * sin(f * 5 + leaf.index), angle + 260 * f * (leaf.luck - 0.3),
            smooth((202 - x) / 22) * smooth((y - 62 * f - TOP) / 25), shows
    end,
    -- They're wound up into a little whirlwind.
    whirl = function(leaf, e, x, y, angle, shows)
        local f = max(0, e - 0.9 - 2.2 * leaf.luck)
        local up = smooth(f / 1.2)
        local rise = 30 * f * up
        local turned = leaf.index * 2.4 + f * 4.5
        local reach = 12 + rise * 0.42
        return x + (MIDDLE + reach * cos(turned) - x) * up, y + (512 - y) * up - rise + 5 * sin(turned) * up,
            angle + 200 * f, smooth((512 - rise - TOP) / 30) * (1 - 0.35 * up * (0.5 - 0.5 * sin(turned))), shows
    end,
    -- They flutter off like butterflies, stems up.
    flutter = function(leaf, e, x, y, angle, shows)
        local f = max(0, e - 0.8 - 3 * leaf.luck)
        local up = smooth(f / 0.8)
        local across = x + (24 * sin(f * 1.5 + leaf.index) - 24 * sin(leaf.index)) * up
        y = y - (30 * f + 5 * sin(f * 5 + leaf.index)) * up
        return max(22, min(192, across)), y, angle + (leaf.upright + 16 * sin(f * 2.1 + leaf.index) - angle) * up,
            smooth((y - TOP) / 30), shows + (1 - shows) * up, 1 - up * 0.72 * (0.5 - 0.5 * cos(f * 15 + leaf.index))
    end,
    -- A fox has been under there the whole time.
    fox = function(leaf, e, x, y, angle, shows, heap)
        local near = exp(-((x - MIDDLE) / 26) ^ 2)
        local f = e - 7.2
        if f < 0 then
            if leaf == heap.hat then
                -- One leaf rides up on its head.
                return x + (MIDDLE + 3 - x) * smooth(heap.out / 12), min(y, heap.foxTop + 5), angle + (heap.tilt - angle) * smooth(heap.out / 12), 1, shows
            end
            return x, y + 9 * near * smooth(heap.out / 40) + sin(e * 17 + leaf.index) * near * smooth(e * 2) * smooth(2.4 - e), angle, 1, shows
        end
        local push = (x - MIDDLE) * 0.8 + 30 * (leaf.luck - 0.5)
        if leaf == heap.hat then y = heap.hatY end
        x, y = x + push * f, y - (60 + 50 * leaf.luck) * f + 95 * f * f
        return x, y, angle + 320 * f * (leaf.luck - 0.5),
            smooth((2.1 - f) / 0.8) * smooth((585 - y) / 30) * smooth((x - 18) / 16) * smooth((202 - x) / 16), shows
    end,
    -- They sink into the ground, and toadstools come up.
    toadstools = function(leaf, e, x, y, angle, shows)
        local gone = smooth((e - 0.6 - 1.4 * leaf.luck) / 1.6)
        return x, y + 9 * gone, angle, 1 - gone, shows + (THIN - shows) * gone
    end,
}
Life.Heap.CLEARING = CLEARING

-- How much of the fox is out, in units.
local function peek(e, tall)
    if e < 7.2 then
        return tall * (0.5 * smooth((e - 1.2) / 0.7) + 0.46 * smooth((e - 3.1) / 0.5))
    end
    return tall * 0.96 * (1 - smooth((e - 7.2) / 0.25))
end

local function floorAt(points, x)
    for index = 2, #points do
        local a, b = points[index - 1], points[index]
        if x <= b[1] or index == #points then
            return a[2] + (b[2] - a[2]) * max(0, min(1, (x - a[1]) / (b[1] - a[1])))
        end
    end
end

-- Lays out a round: where each leaf hangs, and where it comes to rest on the
-- ones before it.
local function deal(heap, round)
    local art, seed = heap.art, heap.seed + round * 7.13
    local top = {}
    for x = 40, 180, 4 do top[x] = floorAt(art.floor, x) end
    local function height(x)
        return top[max(40, min(180, floor(x / 4 + 0.5) * 4))]
    end
    for index, leaf in ipairs(heap.leaves) do
        local function luck(n) return scatter(index + seed, n) end
        local x, y = 0, -1
        for try = 1, 5 do
            local at = 50 + 120 * luck(try)
            if height(at) > y then x, y = at, height(at) end
        end
        for column, was in pairs(top) do
            local d = (column - x) / 18
            if d * d < 1 then top[column] = was - 8 * (1 - d * d) end
        end
        local kind, vine = art.leaves[1 + floor(luck(6) * #art.leaves)], art.vines[1 + (index + floor(luck(7) * 2) * 2) % #art.vines]
        local slope = math.atan((height(x + 8) - height(x - 8)) / 16) * 180 / pi
        leaf.u, leaf.v, leaf.stemX, leaf.stemY = kind[1], kind[2], kind[3], kind[4]
        leaf.x, leaf.y, leaf.vineX, leaf.vineY = x, y - 3, vine[1], vine[2]
        leaf.angle = max(-40, min(40, slope * 0.6 + 44 * (luck(8) - 0.5)))
        leaf.flat = 0.62 + 0.3 * luck(9)
        leaf.side = vine[1] < MIDDLE and 1 or -1
        leaf.upright = (-90 - math.atan2(leaf.stemY, leaf.stemX) * 180 / pi + 180) % 360 - 180
        -- Leaning out from the vine, so it's seen against the board.
        leaf.hang = leaf.upright - leaf.side * (22 + 22 * luck(10))
        leaf.time, leaf.swing, leaf.luck = 5.4 + 1.3 * luck(11), 15 + 7 * luck(12), luck(13)
        leaf.still = nil
    end
    -- The last leaf to land near the middle ends up on the fox.
    heap.hat = nil
    for _, leaf in ipairs(heap.leaves) do
        if math.abs(leaf.x - MIDDLE) < 22 then heap.hat = leaf end
    end
    if #heap.bag == 0 then
        for name in pairs(CLEARING) do heap.bag[#heap.bag + 1] = name end
        table.sort(heap.bag)
        for index = #heap.bag, 2, -1 do
            local other = math.random(index)
            heap.bag[index], heap.bag[other] = heap.bag[other], heap.bag[index]
        end
        -- A new bag doesn't open with what the last one ended on.
        local last = #heap.bag
        if heap.bag[last] == heap.clearing then heap.bag[1], heap.bag[last] = heap.bag[last], heap.bag[1] end
    end
    heap.clearing = table.remove(heap.bag)
end

-- Its middle, how far it's turned, its strength and how much of its height shows,
-- `at` seconds after it started growing.
local function path(leaf, at)
    local hang = leaf.hang + smooth((HANG - at) * 5)
        * (4 * sin(at * 1.8 + leaf.index) + 6 * smooth(at - 2.6) * sin(at * 15))
    local c, s = cos(hang * pi / 180), sin(hang * pi / 180)
    -- It hangs and trembles by the end of its stem.
    local x, y = leaf.vineX - (leaf.stemX * c - leaf.stemY * s), leaf.vineY - (leaf.stemX * s + leaf.stemY * c)
    if at < HANG then return x, y, hang, smooth(at / 1.6), 1 end
    -- Then it glides from side to side: quick through the middle of each swing,
    -- nearly still at the ends, where the outer edge tips up.
    local fallen, side = min(leaf.time, at - HANG), leaf.side
    local eased = (fallen - (1 - exp(-2.5 * fallen)) / 2.5) / (leaf.time - (1 - exp(-2.5 * leaf.time)) / 2.5)
    local phase = 2.5 * pi * eased
    x = x + (leaf.x - side * leaf.swing - x) * eased + side * leaf.swing * sin(phase)
    y = y + (leaf.y - y) * (eased + 1.1 * sin(2 * phase) / (5 * pi))
    local angle = leaf.hang * (1 - smooth(fallen / 1.2)) - 34 * side * sin(phase)
    local tip = smooth(fallen / 1.2)
    local shows = 1 - tip * (0.26 + 0.12 * cos(2 * phase))
    -- It lands on that edge and rocks until it lies as the heap does.
    local after = at - HANG - leaf.time
    if after > 0 then
        local rock = exp(-2.4 * after)
        angle = leaf.angle + (-34 * side - leaf.angle) * rock * cos(after * 5.5)
        shows = leaf.flat + (shows - leaf.flat) * exp(-2 * after)
    end
    return x, y, angle, 1, max(THIN, shows)
end

local function place(heap, leaf, x, y, angle, strength, shows, wide)
    local texture = leaf.texture
    texture:SetAlpha(strength)
    if strength <= 0 then return end
    local across = HALF * (wide or 1)
    Life.Read(texture, leaf.u, leaf.v, heap.scale, heap.w, heap.h, -HALF, -HALF, HALF, HALF, angle, max(THIN, shows))
    texture:SetWidth(2 * across)
    texture:SetPoint("TOPLEFT", heap.frame, "TOPLEFT", x - across, -(heap.y + y - HALF))
end

-- Things that stand on the ground, drawn from the ground up.
local function stand(heap, texture, art, x, y, wide, tall, cut)
    texture:SetAlpha(tall > 0.5 and 1 or 0)
    if tall <= 0.5 then return end
    texture:SetTexCoord(art[1] / heap.w, art[3] / heap.w, art[2] / heap.h, (art[2] + (art[4] - art[2]) * (cut or 1)) / heap.h)
    texture:SetSize(wide, tall)
    texture:SetPoint("TOPLEFT", heap.frame, "TOPLEFT", x - wide / 2, -(heap.y + y - tall))
end

local function actors(heap, e)
    local fox, art = heap.fox, heap.art.fox
    local out = heap.clearing == "fox" and e > 0 and peek(e, art.tall) or 0
    heap.out, heap.foxTop = out, art.y - out
    heap.tilt = 8 * sin(e * 1.3)
    if e < 7.2 then heap.hatY = heap.foxTop + 5 end
    local blink = (e > 2.2 and e < 2.36) or (e > 4.5 and e < 4.64) or (e > 4.85 and e < 4.99) or (e > 6.5 and e < 6.66)
    stand(heap, fox, blink and art.shut or art.open, MIDDLE, art.y, art.wide, out, out / art.tall)
    for index, cap in ipairs(heap.caps) do
        local spot, grown = heap.art.caps[index], 0
        if heap.clearing == "toadstools" then
            local f = e - 2 - 0.45 * ((index * 2) % #heap.caps)
            -- Up with a bounce, and away again.
            if f > 0 then grown = (1 - exp(-5 * f) * cos(f * 10)) * (1 - smooth((e - 8.4 - 0.15 * index) / 0.6)) end
        end
        local wide = grown > 0 and spot[3] * (1 + 0.25 * (1 - grown)) or 1
        stand(heap, cap, spot[5], spot[1], spot[2], wide, spot[4] * grown)
    end
end

function Life.Heap.Step(heap, t)
    local round = floor(t / ROUND)
    if round ~= heap.round then
        heap.round = round
        deal(heap, round)
    end
    t = t - round * ROUND
    local e = t - FULL
    if e > 0 or heap.acting ~= false then actors(heap, e) end
    heap.acting = e > 0
    local clear = CLEARING[heap.clearing]
    for index, leaf in ipairs(heap.leaves) do
        local at = t - (index - 1) * EVERY
        if at <= 0 then
            leaf.texture:SetAlpha(0)
        elseif e > 0 then
            local x, y, angle, _, shows = path(leaf, at)
            place(heap, leaf, clear(leaf, e, x, y, angle, shows, heap))
            leaf.still = nil
        elseif not leaf.still then
            place(heap, leaf, path(leaf, at))
            leaf.still = at > HANG + leaf.time + 4
        end
    end
end

-- `make` creates a texture that hides when effects are off, and `down` is where
-- the rail's art starts in its frame.
function Life.Heap.Build(art, sheet, frame, down, make)
    local heap = { art = art, scale = art.scale, w = sheet[1], h = sheet[2], frame = frame, y = down,
        leaves = {}, caps = {}, bag = {}, seed = math.random(1000) }
    heap.fox = make(frame, "ARTWORK", -8, "Parts.blp")
    for index in ipairs(art.caps) do heap.caps[index] = make(frame, "ARTWORK", -8, "Parts.blp") end
    for index = 1, COUNT do
        local texture = make(frame, "ARTWORK", -7 + floor((index - 1) * 7 / COUNT), "Parts.blp")
        texture:SetSize(2 * HALF, 2 * HALF)
        -- Deeper in the heap is darker.
        local light = 0.5 + 0.5 * index / COUNT
        texture:SetVertexColor(light, light, light)
        heap.leaves[index] = { index = index, texture = texture }
    end
    return heap
end
