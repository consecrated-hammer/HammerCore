local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life
local Scene = Life.Scene

-- What builds up at the foot of the menu in Moonwell, Forge and Crypt, and the
-- five ways each can end.  Positions are units on the rail's art, as in LIFE in
-- tools/build_skins.py, and `e` is seconds since the ending began.

local sin, cos, exp, floor, pi, min, max = math.sin, math.cos, math.exp, math.floor, math.pi, math.min, math.max
local smooth, scatter = Life.Smooth, Life.Scatter
local Put, Glow, Tint = Scene.Put, Scene.Glow, Scene.Tint

-- In over the first number of seconds from `from`, out again before `to`.
local function window(e, from, to, inside, outside)
    return smooth((e - from) / inside) * smooth((to - e) / (outside or inside))
end

---------------------------------------------------------------- Moonwell

-- x, y, size: over the painted ones, in the order they light up.
local FLOWERS = {
    { 37.5, 564.5, 11 }, { 189.5, 545, 11 }, { 29.5, 538, 10 }, { 172.5, 538.5, 10 }, { 52.5, 527.5, 7 },
    { 155, 537, 8 }, { 20.5, 541, 7.5 }, { 193.5, 477, 7.5 }, { 23.5, 481, 7.5 }, { 194, 490, 6.5 },
    { 22, 465, 10 }, { 160, 526, 5 }, { 12.8, 471, 7 }, { 197, 461, 5 }, { 16, 452, 5 },
}
local POOL = { 111, 579 }

local function ripple(scene, id, since, x, wide, strength)
    if since < 0 or since > 2.4 then return end
    local f = 1 - exp(-1.5 * since)
    local w = 8 + wide * f
    Glow(scene, id, 0, x, POOL[2], w, w * 0.27, strength * smooth(since * 8) * (1 - smooth(since / 2.4)), 0.55, 0.8, 0.95, "ring")
end

local function owl(scene, id, x, y, angle, size, beat, alpha)
    -- The wings change over quickly, so it never looks like two owls.
    local down = 0.5 - 0.5 * cos(beat * 2 * pi)
    Put(scene, id .. 1, "owl", 5, x, y, alpha * (1 - smooth((down - 0.62) / 0.2)), angle, size, math.abs(size))
    Put(scene, id .. 2, "down", 5, x, y - 3 * down, alpha * smooth((down - 0.42) / 0.2), angle, size, math.abs(size))
end

Scene.Themes.moonwell = {
    draw = function(scene, t, fill, e, left)
        local count = #FLOWERS
        for index, f in ipairs(FLOWERS) do
            local lit = smooth(fill * (count + 0.6) - index + 1) * left
            if scene.loosen then lit = lit * (1 - smooth(scene.loosen - 0.16 * index)) end
            local pulse = 0.8 + 0.2 * sin(t * 1.3 + index * 2.1)
            Put(scene, "flower" .. index, "flower", -3, f[1], f[2], lit * 0.92, index * 47, f[3] / 10 * (0.7 + 0.35 * lit))
            Glow(scene, "light" .. index, -2, f[1], f[2], f[3] * 3.4, f[3] * 3.4, 0.55 * lit * pulse, 0.45, 0.7, 1)
        end
        scene.loosen = nil
        local bright = (0.12 + 0.5 * fill) * left * min(1, fill * 8) + 0.15 * scene.stir + 0.4 * exp(-1.6 * scene.since)
        Glow(scene, "pool", -2, POOL[1], POOL[2], 112, 34, bright * (0.92 + 0.08 * sin(t * 1.7)), 0.35, 0.65, 0.85)
        for index = 0, 1 do ripple(scene, "ripple" .. index, scene.since - 0.35 * index, POOL[1], 64, 0.8) end
    end,
    endings = {
        -- An owl glides through, and back again further off.
        owl = function(scene, e)
            local f = (e - 0.8) / 3.7
            if f > 0 and f < 1 then
                local x, y = -50 + 322 * f, 470 + 34 * sin(pi * f)
                local glide = window(f, 0.2, 0.72, 0.08)
                owl(scene, "owl", x, y, 11 * cos(pi * f), 1, e * 1.9 * (1 - glide) + 0.02, 1)
                Put(scene, "image", "owl", -1, x, POOL[2] + 1, 0.3 * exp(-((x - POOL[1]) / 22) ^ 2), 0, 0.6, -0.2)
            end
            f = (e - 5) / 3.2
            if f > 0 and f < 1 then
                owl(scene, "far", 240 - 262 * f, 446 - 30 * f, 5, -0.55, e * 2.2, 0.8)
            end
        end,
        -- A deer leans in for a drink.
        deer = function(scene, e, t)
            local inside = window(e, 0.4, 9.6, 1.9, 1.7)
            if inside <= 0 then return end
            local drink = window(e, 2.5, 7.6, 1.2, 1)
            local angle = 17 * (1 - drink) + 1.1 * sin(t * 1.6) + 1.5 * drink * sin(e * 6.5) * 0.4
            Put(scene, "deer", "deer", 2, 220 + 122 * (1 - inside), 552, 1, angle)
            Put(scene, "front", "front", 3, 138, 486, 1)
            for index = 0, 3 do ripple(scene, "lap" .. index, e - 3.6 - 1.05 * index, 113, 34, 0.75) end
        end,
        -- Wisps climb out of the water.
        wisps = function(scene, e)
            for index = 1, 7 do
                for tail = 0, 3 do
                    local f = e - 0.5 - 0.5 * index - 0.13 * tail
                    if f > 0 then
                        local y = POOL[2] - 47 * f * smooth(f)
                        local x = POOL[1] + (7 + 11 * f) * sin(f * 1.4 + index * 2.4)
                        local alpha = smooth(f * 2) * smooth((y - Life.TOP - 6) / 50) * (0.75 - 0.18 * tail)
                        local size = (index % 3 == 0 and 40 or 28) * (1 - 0.18 * tail)
                        Glow(scene, "wisp" .. index .. tail, 4, x, y, size, size, alpha, 0.55, 0.85, 1)
                        if tail == 0 then Glow(scene, "core" .. index, 5, x, y, size * 0.4, size * 0.4, alpha, 1, 1, 1) end
                    end
                end
            end
        end,
        -- The flowers let their petals go.
        petals = function(scene, e)
            scene.loosen = max(0, e - 1)
            for index, flower in ipairs(FLOWERS) do
                for petal = 1, 3 do
                    local f = e - 1 - 0.16 * index - 0.5 * petal + 0.4
                    if f > 0 then
                        local luck = scatter(index, petal)
                        local side = flower[1] < POOL[1] and 1 or -1
                        local x = flower[1] + side * (13 + 9 * luck) * f + 7 * sin(f * 1.5 + luck * 6)
                        local y = flower[2] - (17 + 15 * luck) * f * smooth(f / 1.5) + 4 * sin(f * 2.3 + index)
                        local tip = 0.5 + 0.5 * math.abs(cos(f * 1.7 + luck * 4))
                        Put(scene, "petal" .. index .. petal, "petal", 4, x, y,
                            smooth(f * 3) * smooth((y - Life.TOP - 4) / 35) * smooth((5.6 - f) / 1.6), 110 * f * (luck - 0.4) + 90 * petal, 1, tip)
                    end
                end
            end
        end,
        -- The moon fills the pool, then rises out of it.
        moon = function(scene, e, t)
            local fade = 1 - smooth((e - 7.8) / 1.6)
            local grown = smooth((e - 0.5) / 2)
            local rise = smooth((e - 2.7) / 3.4)
            Glow(scene, "shine", -1, POOL[1], POOL[2] - 86 * rise, 200 * grown, 90 * grown + 110 * rise, 0.55 * grown * fade, 0.45, 0.65, 0.9)
            Put(scene, "image", "moon", -1, POOL[1] + 0.6 * sin(t * 2.3), POOL[2] + 1, 0.8 * grown * fade, 0,
                grown * (1.36 + 0.02 * sin(t * 3)), grown * (0.36 + 0.012 * sin(t * 4.1)))
            Put(scene, "moon", "moon", 3, POOL[1], POOL[2] + 27 - 121 * rise, smooth((e - 2.7) / 0.6) * fade, 0, 1, 1, POOL[2] + 1)
            for index = 0, 2 do ripple(scene, "lap" .. index, e - 2.8 - 0.8 * index, POOL[1], 68, 0.8) end
        end,
    },
}

---------------------------------------------------------------- Forge

local GRIP = { 176.5, 505.6 }         -- the end of the hammer's handle
local BLOCK = { 100, 510 }            -- where the metal sits on the anvil
local HELD, HIT = 27, 8.5             -- how far the hammer's turned, from how it's painted
local COALS = { { 55, 566 }, { 153, 562 }, { 131, 586 } }

-- Metal's colour, from dull red to nearly white.
local function hot(texture, heat)
    if not texture then return end
    texture:SetBlendMode("ADD")
    Tint(texture, 1, 0.1 + 0.68 * heat ^ 1.4, 0.02 + 0.5 * heat ^ 2.6)
end

-- How far through a blow the hammer is, from `s` seconds before it lands: 0 held,
-- 1 on the metal, and below 0 drawn back.
local function blow(s)
    if s < -0.42 or s > 0.6 then return 0 end
    if s < -0.14 then return -0.5 * smooth((s + 0.42) / 0.28) end
    if s < 0 then return -0.5 + 1.5 * ((s + 0.14) / 0.14) ^ 2 end
    return exp(-5 * s) * (1 - smooth((s - 0.3) / 0.3))
end

local function sparks(scene, id, s, x, y, count, reach)
    if s < 0 or s > 0.9 then return end
    for index = 1, count do
        local luck, other = scatter(index + (scene.hits or 0) * 3.7, 1), scatter(index, 5 + (scene.hits or 0))
        local across, up = (luck - 0.5) * 190 * reach, (35 + 95 * other) * reach
        local size = 3 + 2.5 * luck
        Glow(scene, id .. index, 7, x + across * s, y - up * s + 150 * s * s, size, size, (1 - s / 0.9) ^ 0.7, 1, 0.55 + 0.3 * other, 0.2)
    end
end

-- The hammering every ending starts with, and the light as the metal takes its
-- shape.  Says how long ago that was, how hot it still is, and how strongly to draw it.
local BLOWS = { 0.75, 1.35, 1.95 }
local MADE = BLOWS[#BLOWS]
local function forge(scene, e)
    local swing = 0
    for index, when in ipairs(BLOWS) do
        local at = blow(e - when)
        if at ~= 0 then swing = at end
        if e >= when then scene.hits = index end
        sparks(scene, "spark" .. index, e - when, BLOCK[1], BLOCK[2] - 12, 9, 0.8 + 0.2 * index)
    end
    scene.swing = swing
    scene.raise = window(e, MADE + 0.35, 9.7, 0.9, 1.2)
    scene.made = e >= MADE
    local f = e - MADE
    if f > 0 then Glow(scene, "flash", 6, BLOCK[1], BLOCK[2] - 16, 130, 100, exp(-3.2 * f), 1, 0.7, 0.35) end
    return f, 1 - smooth((f - 0.3) / 3.2), 1 - smooth((e - 8.3) / 1.2)
end

local function made(scene, name, x, y, middle, alpha, heat, angle, wide, tall)
    Put(scene, "made", name, 3, x, y, alpha, angle, wide, tall)
    hot(Put(scene, "madehot", name .. "hot", 4, x, y, alpha * min(1, heat * 1.6), angle, wide, tall), heat)
    Glow(scene, "warm", 2, x, y - middle, 92, 64, 0.5 * heat * alpha, 1, 0.45, 0.12)
end

local function hammer(scene, angle)
    -- It's part of the picture, so it stays when effects are off.
    Put(scene, "hammer", "hammer", 5, GRIP[1], GRIP[2], 1, angle, nil, nil, nil, scene.keep)
end

Scene.Themes.forge = {
    rest = function(scene) hammer(scene, 0) end,
    draw = function(scene, t, fill, e, left)
        -- Bellows: a breath of air on a click, and the heat builds behind it.
        local puff = exp(-1.5 * scene.since) * smooth(scene.since * 9)
        local coals = (0.1 + 0.32 * fill) * left + 0.12 * scene.stir + 0.85 * puff
        for index, c in ipairs(COALS) do
            Glow(scene, "coal" .. index, -3, c[1], c[2], 62 + 26 * puff, 44 + 22 * puff,
                coals * (0.85 + 0.15 * sin(t * 3.1 + index * 2)), 1, 0.36, 0.08)
        end
        sparks(scene, "ember", scene.since, 60, 560, 5, 0.8)
        sparks(scene, "cinder", scene.since - 0.08, 150, 558, 5, 0.8)
        local swing, raise = 0, 0
        if e > 0 then
            swing, raise = scene.swing, scene.raise
        else
            -- It taps away by itself, and once for a click.
            scene.made = false
            local round = floor(t / 4.4)
            local s = t - (round + 0.6) * 4.4
            if scene.since < 1.2 then s = scene.since - 0.45 else scene.hits = round end
            swing = blow(s)
            sparks(scene, "tap", s, BLOCK[1] - 4, BLOCK[2] - 12, 5, 0.65)
        end
        local lift = smooth((t - (scene.opened or t)) / 1.4)
        scene.opened = scene.opened or t
        local held = HELD + 1.3 * sin(t * 1.1) + 34 * raise + (scene.droop or 0)
        scene.droop = nil
        hammer(scene, lift * (held + (HIT - held) * max(0, swing) - 14 * min(0, swing)))
        if scene.made then return end
        local fade = smooth(scene.level * 30)
        -- A blow squashes it a little.
        local squash = 0.1 * max(0, swing) ^ 3 + (e > 0 and 0.06 * (scene.hits or 0) or 0)
        local heat = fill
        Put(scene, "bar", "bar", 1, BLOCK[1], BLOCK[2], fade, 0, 1 + squash * 0.6, 1 - squash)
        hot(Put(scene, "barhot", "barhot", 2, BLOCK[1], BLOCK[2], fade * (0.08 + 0.92 * smooth(heat * 1.25)), 0, 1 + squash * 0.6, 1 - squash), heat)
        Glow(scene, "warm", 0, BLOCK[1], BLOCK[2] - 7, 96, 52, fade * (0.6 * heat + 0.3 * puff), 1, 0.3 + 0.25 * heat, 0.08)
    end,
    endings = {
        -- A sword that lifts itself up, point first.
        sword = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            local up = smooth((f - 0.7) / 1.5)
            made(scene, "sword", BLOCK[1] - 2 * up, BLOCK[2] - 7 - 40 * up + 2 * sin(f * 1.7) * up, 0, alpha, heat, -90 * up)
            -- Light runs along the blade.
            local run = (f - 4.1) / 0.7
            if run > 0 and run < 1 then
                Glow(scene, "gleam", 6, BLOCK[1] - 2, BLOCK[2] - 38 - 42 * run, 22, 22, sin(pi * run), 1, 0.95, 0.85)
            end
        end,
        -- A horseshoe that rocks until it settles.
        horseshoe = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            local hop = f < 0.9 and 30 * sin(pi * f / 0.9) or f < 1.4 and 7 * sin(pi * (f - 0.9) / 0.5) or 0
            made(scene, "shoe", BLOCK[1], BLOCK[2] - hop, 20, alpha, heat, 11 * exp(-0.75 * max(0, f - 0.9)) * sin((f - 0.9) * 8) * smooth(f - 0.6))
            sparks(scene, "land", f - 0.9, BLOCK[1], BLOCK[2] - 2, 5, 0.5)
        end,
        -- A tankard, tipped as if to a friend.
        tankard = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            local toast = window(f, 3.4, 5.6, 0.6, 0.7)
            made(scene, "tankard", BLOCK[1] + 6 * toast, BLOCK[2] - 26 * toast, 19, alpha, heat, -13 * toast,
                1, 1 + 0.12 * exp(-3 * f) * sin(f * 17))
        end,
        -- A very small crown, very pleased with itself.
        crown = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            local up = window(f, 0.8, 5.9, 1.2, 0.6)
            made(scene, "crown", BLOCK[1], BLOCK[2] - 24 * up + 1.5 * sin(f * 2) * up, 9, alpha, heat, 5 * sin(f * 2.2) * up)
            for index = 1, 6 do
                local s = (f - 2.4 - 0.55 * index) / 0.6
                if s > 0 and s < 1 then
                    Glow(scene, "glint" .. index, 6, BLOCK[1] - 21 + 42 * scatter(index, 2), BLOCK[2] - 28 - 16 * scatter(index, 7),
                        13 * sin(pi * s), 13 * sin(pi * s), sin(pi * s), 1, 0.88, 0.55)
                end
            end
        end,
        -- A spoon, and not a good one.  The hammer hangs its head.
        spoon = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            scene.droop = -50 * window(f, 2.6, 7, 0.9, 1)
            local wobble = exp(-0.7 * f) * sin(f * 11)
            made(scene, "spoon", BLOCK[1], BLOCK[2] - 18 * window(f, 0, 0.7, 0.3), 5, alpha, heat, 5 * wobble, 1, 1 + 0.5 * wobble)
        end,
    },
}

---------------------------------------------------------------- Crypt

local GRAVE = { 112, 593 }
local FLAMES = { { 187, 557 }, { 172.5, 571 } }
local MOUND = 0.95

-- Earth thrown up from the grave.
local function dig(scene, id, s, count, reach)
    if s < 0 or s > 1.1 then return end
    for index = 1, count do
        local luck, other = scatter(index, 11), scatter(index, 12)
        local x = GRAVE[1] - 6 + (luck - 0.5) * 30 + (luck - 0.5) * 95 * reach * s
        local y = GRAVE[2] - 14 - (45 + 50 * other) * reach * s + 130 * s * s
        Put(scene, id .. index, "clod", 6, x, y, 1 - smooth((s - 0.7) / 0.4), 300 * s * (other - 0.4) + 90 * index, 0.6 + 0.6 * other)
    end
end

Scene.Themes.crypt = {
    draw = function(scene, t, fill, e, left)
        local soft = smooth(fill * 1.1) * left
        for index = 1, 6 do
            local low = index % 2 == 0
            local x = 107 + 46 * sin(t * (0.09 + 0.02 * index) + index * 1.9)
            local mist = Put(scene, "mist" .. index, "mist", low and 7 or -2, x, 592 - (index % 3) * 9 - 6 * fill,
                soft * (low and 0.2 or 0.3) * (0.8 + 0.2 * sin(t * 0.5 + index * 2)), 0, 1.5 + 0.12 * index, 0.75 + 0.35 * fill)
            Tint(mist, 0.5, 0.62, 0.53)
        end
        -- The earth heaves in fits, more often as it grows.
        local fit = max(0, sin(t * 0.9) + sin(t * 1.43 + 1) - 1.15 + 0.5 * fill) + 1.3 * exp(-2.2 * scene.since) + 0.35 * scene.stir
        if e > 0 then fit = 2 * exp(-e) end
        local heap = MOUND * (0.12 + 0.88 * smooth(fill * 1.15)) * left * min(1, fill * 25)
        local shake = fit * sin(t * 34)
        Put(scene, "mound", "mound", 4, GRAVE[1] + 0.5 * shake, GRAVE[2], left * min(1, fill * 25), 0,
            (0.6 + 0.4 * smooth(fill * 1.15)) * MOUND, heap * (1 + 0.035 * fit * (1 + sin(t * 23))))
        dig(scene, "clod", scene.since, 5, 0.8)
        local round = floor(t / 5.2)
        if e == 0 and fill > 0.08 then dig(scene, "crumb", t - round * 5.2 - 2 * scatter(round, 3), 2, 0.5) end
        -- A click draws the light out of the candles for a moment.
        local dark = 0.8 * smooth(scene.since * 6) * (1 - smooth((scene.since - 0.5) / 1.6)) + (e > 0 and 0.5 * window(e, 0, 8.5, 0.8, 1.5) or 0)
        for index, f in ipairs(FLAMES) do
            Tint(Put(scene, "dark" .. index, "halo", 3, f[1], f[2], min(0.85, dark), 0, 3.4, 3.8), 0, 0, 0)
        end
    end,
    endings = {
        -- A hand comes up, and waves.
        hand = function(scene, e)
            local out = smooth((e - 0.9) / 0.35) * (1 - smooth((e - 7.2) / 0.8))
            dig(scene, "burst", e - 0.95, 9, 1.1)
            local wave = window(e, 2.1, 6.3, 0.5)
            Put(scene, "arm", "arm", 2, GRAVE[1] - 8, 588 + 72 * (1 - out), out > 0 and 1 or 0, 16 * wave * sin((e - 2.1) * 5.6) + 2 * sin(e * 2), 1, 1, 588)
        end,
        -- The gravekeeper drifts out, and off.
        ghost = function(scene, e)
            local f = max(0, e - 0.7)
            if f <= 0 then return end
            local up = 34 * f * smooth(f / 2)
            local x, y = GRAVE[1] - 6 + 15 * sin(f * 0.85) * smooth(f / 2), 632 - up
            local alpha = smooth(f / 1.5) * (1 - smooth((e - 6) / 2))
            Glow(scene, "chill", 1, x, y, 120, 130, 0.35 * alpha * smooth((590 - y) / 40), 0.3, 0.75, 0.5)
            Put(scene, "ghost", "ghost", 2, x, y, 0.72 * alpha * (0.93 + 0.07 * sin(e * 5)), 4 * sin(f * 0.85 + 1), 1 + 0.03 * sin(e * 2), 1 + 0.03 * sin(e * 2.6), 589)
        end,
        -- Bats pour out of the ground.
        bats = function(scene, e)
            dig(scene, "burst", e - 0.75, 7, 1)
            for index = 1, 9 do
                local f = e - 0.8 - 0.3 * index + 0.3
                if f > 0 then
                    local luck = scatter(index, 21)
                    local side = index % 2 == 0 and 1 or -1
                    local x = GRAVE[1] - 6 + side * (14 + 34 * luck) * f * smooth(f) + 13 * sin(f * 3.1 + index)
                    local y = 584 - (52 + 20 * luck) * f + 7 * sin(f * 5 + index)
                    local size = (0.42 + 0.4 * scatter(index, 22)) * smooth(0.3 + f)
                    local shown = smooth((y - Life.TOP - 8) / 22) * smooth(f * 5)
                    local up = (f * 5.2 + luck) % 1 < 0.5
                    Put(scene, "bat" .. index, up and "up" or "flap", 5, x, y, shown, 12 * sin(f * 3 + index), size, size, 590)
                end
            end
        end,
        -- A ghoul helps itself to a bone.
        ghoul = function(scene, e)
            dig(scene, "burst", e - 0.8, 5, 0.7)
            local inside = smooth((e - 1.6) / 2.2) - 0.07 * window(e, 3.1, 4.5, 0.3, 0.3)
            local gone = smooth((e - 5.4) / 1.5)
            local x, y = 218 + 132 * (1 - inside) + 135 * gone + 0.8 * sin(e * 3), 556 + 1.5 * sin(e * 2.2)
            local took = smooth((e - 4.7) / 0.35)
            -- The bone pops out, lies on the grave, then goes off in its fingers.
            local pop = min(1, max(0, e - 0.8) / 0.6)
            local bx, by = GRAVE[1] - 14, 582 - 34 * sin(pi * pop) + 8 * (1 - pop)
            local hx, hy = x - 118, y + 18
            Put(scene, "bone", "bone", 5, bx + (hx - bx) * took, by + (hy - by) * took, smooth((e - 0.8) * 8), -14 + 190 * (1 - pop) * 0.2 - 22 * took)
            if x < 345 then
                Put(scene, "ghoul", "ghoul", 1, x, y, 1, 3 * window(e, 4.4, 6, 0.4, 0.4))
                Put(scene, "front", "front", 2, 150, 536, 1)
            end
        end,
        -- A skull has a good deal to say.
        skull = function(scene, e)
            local out = smooth((e - 0.9) / 0.6) * (1 - smooth((e - 7.3) / 0.8))
            dig(scene, "burst", e - 0.95, 7, 0.9)
            if out <= 0 then return end
            -- It talks in bursts, with a pause to look about.
            local talk = max(0, sin(e * 2.1 + 0.6) + 0.35) * window(e, 1.7, 6.9, 0.3)
            local open = 5.5 * min(1, talk) * math.abs(sin(e * 13))
            local angle = 7 * sin(e * 1.1 + 1)
            local x, y = GRAVE[1] - 7 + 2 * sin(e * 1.1 + 1), 552 + 52 * (1 - out) - 0.5 * open
            local c, s = cos(angle * pi / 180), sin(angle * pi / 180)
            local down = 17 + open
            Put(scene, "jaw", "jaw", 1, x - down * s, y + down * c, 1, angle, 1, 1, 590)
            Put(scene, "skull", "skull", 2, x, y, 1, angle, 1, 1, 590)
            for index = -1, 1, 2 do
                local ex, ey = 6.6 * index, 3
                Glow(scene, "eye" .. index, 3, x + ex * c - ey * s, y + ex * s + ey * c, 11, 11,
                    0.75 * out * smooth((e - 1.6) / 0.5) * (0.85 + 0.15 * sin(e * 9)), 0.35, 1, 0.5)
            end
        end,
    },
}
