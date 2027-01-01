local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life
local Scene = Life.Scene

-- What builds up at the foot of the menu in each theme that has a scene, and the
-- five ways each can end.  Positions are units on the rail's art, as in LIFE in
-- tools/build_skins.py, and `e` is seconds since the ending began.

local sin, cos, exp, floor, pi, min, max, abs = math.sin, math.cos, math.exp, math.floor, math.pi, math.min, math.max, math.abs
local smooth, scatter = Life.Smooth, Life.Scatter
local Put, Glow, Tint = Scene.Put, Scene.Glow, Scene.Tint

-- In over the first number of seconds from `from`, out again before `to`.
local function window(e, from, to, inside, outside)
    return smooth((e - from) / inside) * smooth((to - e) / (outside or inside))
end
Scene.Window = window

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
        -- Starfall.
        starfall = function(scene, e)
            for index = 1, 16 do
                local luck, other = scatter(index, 61), scatter(index, 62)
                local s = (e - 0.6 - 0.42 * index + 0.3 * luck) / 0.75
                local x, y = POOL[1] + 62 * (luck - 0.5), POOL[2] - 6 + 12 * other
                if s > 0 and s < 1.3 then
                    for tail = 0, 6 do
                        -- Down at a slant, and out as it meets the water.
                        local f = s - 0.035 * tail
                        if f > 0 and f < 1 then
                            local size = (tail == 0 and 17 or 11) * (1 - 0.1 * tail)
                            Glow(scene, "fall" .. index .. "." .. tail, 5, x + 74 * (1 - f), y - 196 * (1 - f), size, size, smooth(f * 5) * (1 - 0.13 * tail),
                                0.6 + 0.4 * (1 - tail / 6), 0.8, 1)
                        end
                    end
                end
                local hit = (s - 1) * 0.75
                if hit > 0 then
                    Glow(scene, "flash" .. index, 4, x, y, 50 + 30 * hit, 20 + 10 * hit, 0.9 * exp(-5 * hit), 0.6, 0.8, 1)
                    ripple(scene, "ring" .. index, hit, x, 30, 0.7)
                    for spark = 1, 4 do
                        local a = pi * (spark - 0.5) / 4
                        Glow(scene, "spray" .. index .. "." .. spark, 5, x + 24 * hit * cos(a), y - 44 * hit * sin(a) + 50 * hit * hit, 6, 6, 1 - smooth(hit / 0.8), 0.7, 0.88, 1)
                    end
                end
            end
        end,
        -- A moonglaive comes spinning over the water and hangs there a while.
        glaive = function(scene, e)
            local into, off = smooth((e - 0.5) / 1.9), smooth((e - 6.6) / 1.8)
            if e < 0.5 or off >= 1 then return end
            local x = -45 + 156 * into + 150 * off
            local y = 470 + 40 * into + 3 * sin(e * 1.7) - 62 * off
            local angle = e * 520 - 130 * max(0, min(4.2, e - 2.4)) * smooth((e - 2.4) / 1)
            Glow(scene, "halo", 2, x, y, 120, 120, 0.4, 0.5, 0.62, 1)
            for index = 1, 3 do
                -- Its edge leaves a little light behind as it turns.
                Put(scene, "blur" .. index, "glaive", 3, x - 5 * index * (1 - into + off), y, 0.3 - 0.08 * index, angle - 13 * index, 1)
            end
            Put(scene, "glaive", "glaive", 4, x, y, 1, angle, 1)
            local near = exp(-((x - POOL[1]) / 30) ^ 2)
            Glow(scene, "image", -1, x, POOL[2], 74, 15, 0.6 * near * (0.85 + 0.15 * sin(e * 16)), 0.6, 0.72, 1)
            for index = 0, 5 do ripple(scene, "lap" .. index, e - 2 - 0.85 * index, POOL[1], 56, 0.65) end
            for index = 1, 10 do
                local at = (e * 0.5 + index / 10) % 1
                Glow(scene, "drop" .. index, 5, x + 44 * (scatter(index, 63) - 0.5), y + 16 + 48 * at, 6, 6, near * sin(pi * at), 0.7, 0.8, 1)
            end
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

local GRIP = { 180, 493.5 }           -- the end of the hammer's handle, as it lies on the anvil
local TALL = 16.5                     -- how thick the ingot is, so a blow lands on top of it
local BLOCK = { 100, 510 }            -- where the metal sits on the anvil
local HELD = 29                       -- how far the hammer's raised: at 0 it lands flat
local COALS = { { 55, 566 }, { 153, 562 }, { 131, 586 } }

-- Metal's colour, from dull red to nearly white.
local function hot(texture, heat)
    if not texture then return end
    texture:SetBlendMode("ADD")
    Tint(texture, 1, 0.1 + 0.68 * heat ^ 1.4, 0.02 + 0.5 * heat ^ 2.6)
end

-- How far through a blow the hammer is, from `s` seconds before it lands: 0 held,
-- 1 on the metal, and below 0 drawn back.  It rests a moment where it lands, so
-- the hit is seen.  Blows close together are added up.
local function blow(s)
    if s < -0.42 or s > 0.6 then return 0 end
    if s < -0.14 then return -0.5 * smooth((s + 0.42) / 0.28) end
    if s < 0 then return -0.5 + 1.5 * ((s + 0.14) / 0.14) ^ 2 end
    if s < 0.08 then return 1 end
    return exp(-6 * (s - 0.08)) * (1 - smooth((s - 0.3) / 0.3))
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
    scene.hits = 0
    for index, when in ipairs(BLOWS) do
        swing = swing + blow(e - when)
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

local function made(scene, name, x, y, middle, alpha, heat, angle, wide, tall, low)
    Put(scene, "made", name, 3, x, y, alpha, angle, wide, tall, low)
    hot(Put(scene, "madehot", name .. "hot", 4, x, y, alpha * min(1, heat * 1.6), angle, wide, tall, low), heat)
    Glow(scene, "warm", 2, x, y - middle, 92, 64, 0.5 * heat * alpha, 1, 0.45, 0.12)
end

local function hammer(scene, angle, up)
    -- It's part of the picture, so it stays when effects are off.
    Put(scene, "hammer", "hammer", 5, GRIP[1], GRIP[2] - up, 1, angle, nil, nil, nil, scene.keep)
end

Scene.Themes.forge = {
    rest = function(scene) hammer(scene, 0, 0) end,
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
            if scene.lifted then sparks(scene, "tap", s, BLOCK[1] - 4, BLOCK[2] - 12, 5, 0.65) end
        end
        -- The hammer starts out lying on the anvil.  It's up before the ingot
        -- appears or a blow can fall, or it would pass in front.
        scene.opened = scene.opened or (scene.level > 0.03 and t - 9 or t)
        local lift = smooth((t - scene.opened) / 0.9)
        local ready = smooth((t - scene.opened - 0.9) / 0.4)
        scene.lifted = ready == 1
        swing = swing * ready
        -- A blow squashes the ingot a little, and the hammer follows it down.
        local squash = 0.1 * max(0, swing) ^ 3 + (e > 0 and 0.06 * (scene.hits or 0) or 0)
        local held = HELD + 1.3 * sin(t * 1.1) + 34 * raise
        hammer(scene, lift * (held * (1 - max(0, swing)) - 14 * min(0, swing)), TALL * (1 - squash) * lift)
        if scene.made then return end
        local fade = smooth(scene.level * 30) * ready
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
        -- An axe that spins up into the air and comes down in the anvil.
        axe = function(scene, e)
            local f, heat, alpha = forge(scene, e)
            if f < 0 then return end
            local go = min(1, max(0, (f - 1.3) / 1.1))
            local stuck = f - 2.4
            local quiver = stuck > 0 and 7 * exp(-3.2 * stuck) * sin(stuck * 34) or 0
            made(scene, "axe", BLOCK[1] + 8 * go - 16 * sin(pi * go), BLOCK[2] - 10 - 8 * go - 46 * sin(pi * go), 4, alpha, heat, -90 - 385 * go + quiver, 1, 1, BLOCK[2] - 1)
            sparks(scene, "land", stuck, BLOCK[1], BLOCK[2] - 2, 9, 0.8)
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
        -- A headstone pushes up, and its runes light.
        stone = function(scene, e)
            local up = smooth((e - 0.9) / 1.5) * (1 - smooth((e - 7.4) / 1.3))
            dig(scene, "burst", e - 1, 9, 0.9)
            dig(scene, "sink", e - 7.6, 6, 0.6)
            if up <= 0 then return end
            local grind = (window(e, 0.9, 2.4, 0.2) + window(e, 7.4, 8.7, 0.2)) * sin(e * 41)
            local x, y = GRAVE[1] - 6 + 0.7 * grind, 588 + 74 * (1 - up)
            Put(scene, "stone", "stone", 1, x, y, 1, 3 + 0.6 * grind, 1, 1, 590)
            local lit = window(e, 2.6, 7.6, 0.5, 0.9)
            Glow(scene, "pall", 0, x, y - 34, 110, 120, 0.45 * lit, 0.25, 0.9, 0.4)
            for index = 1, 4 do
                -- A line at a time, top to bottom.
                local on = smooth((e - 2.4 - 0.5 * index) / 0.4) * lit * (0.75 + 0.25 * sin(e * 3.2 - index))
                for side = -1, 1 do
                    Glow(scene, "rune" .. index .. side, 2, x + 8.5 * side + (index % 2) * 2, y - 52 + 9 * index, 9, 10, on, 0.4, 1, 0.5)
                end
            end
            for index = 1, 8 do
                local at = (e * 0.4 + index / 8) % 1
                Glow(scene, "mote" .. index, 5, x + 46 * (scatter(index, 23) - 0.5), y - 8 - 80 * at, 6, 6, lit * sin(pi * at), 0.45, 1, 0.55)
            end
        end,
        -- A bone shield: they fly up, circle, and clatter back down.
        bones = function(scene, e)
            dig(scene, "burst", e - 0.8, 9, 1)
            local held = window(e, 1, 7.6, 1, 0.6)
            local cx, cy = GRAVE[1] - 4, 516
            Glow(scene, "heart", 1, cx, cy, 90, 90, 0.5 * held * (0.85 + 0.15 * sin(e * 4)), 0.3, 1, 0.45)
            for index = 1, 7 do
                local s = e - 0.8 - 0.1 * index
                if s > 0 then
                    local out = smooth(s / 1.1)
                    local a = index * 2 * pi / 7 + e * 1.9
                    local x, y = cx + 52 * out * cos(a), 584 + (cy - 584) * out + 13 * sin(a) * out
                    local angle = e * 150 + index * 51
                    local fall = e - 7 - 0.07 * index
                    local shown = 1
                    if fall > 0 then
                        -- Down where it was, with one bounce.
                        local drop = y + 30 * fall + 190 * fall * fall
                        local ground = 590 - 3 * (index % 3)
                        if drop > ground then
                            local past = fall - 0.42
                            drop = ground - 7 * abs(sin(max(0, past) * 9)) * exp(-5 * max(0, past))
                            angle = index * 51 + 7 * 150
                        end
                        y, shown = drop, 1 - smooth((fall - 1) / 0.9)
                    end
                    -- Nearer ones pass in front of the light.
                    local near = sin(a)
                    Put(scene, "bone" .. index .. (near > 0 and "near" or "far"), "bone", near > 0 and 5 or 0, x, y, shown * smooth(s * 6), angle, 0.95 + 0.17 * near, nil, 592)
                    Glow(scene, "trace" .. index, 0, x, y, 22, 22, 0.55 * held * out, 0.3, 1, 0.45)
                end
            end
        end,
        -- Candles for the dead: they light in an arch over the grave, and go out one by one.
        vigil = function(scene, e)
            for index = 1, 9 do
                local a = pi * (index - 0.5) / 9
                local x, y = 103 - 74 * cos(a), 566 - 92 * sin(a)
                local lit = smooth((e - 0.5 - 0.28 * index) / 0.35)
                local out = e - 5.6 - 0.28 * index
                local alive = lit * (1 - smooth(out / 0.25))
                local flick = 0.85 + 0.1 * sin(e * 9 + index * 2.3) + 0.05 * sin(e * 17 + index)
                local lean = 1.4 * sin(e * 2.2 + index)
                y = y + 1.5 * sin(e * 1.3 + index)
                Glow(scene, "warm" .. index, 1, x, y, 46, 50, 0.45 * alive * flick, 0.25, 0.9, 0.4)
                Glow(scene, "flame" .. index, 3, x + lean * 0.5, y - 3, 11, 25 * flick, alive, 0.35, 1, 0.5)
                Glow(scene, "core" .. index, 4, x, y + 1, 6, 11, alive, 0.9, 1, 0.9)
                if out > 0 and out < 1.5 then
                    -- A thread of smoke from each.
                    Tint(Put(scene, "smoke" .. index, "mist", 2, x + 4 * sin(out * 3 + index), y - 8 - 24 * out, 0.5 * smooth(out * 6) * (1 - out / 1.5), 78 + 14 * sin(index), 0.3, 0.3 + 0.2 * out),
                        0.5, 0.75, 0.58)
                end
            end
            Glow(scene, "answer", 1, GRAVE[1] - 6, 574, 120, 50, 0.6 * window(e, 2.6, 8.6, 1.4, 1.2), 0.25, 0.9, 0.4)
        end,
        -- Something down there has been brewing plague.
        plague = function(scene, e)
            local flow = window(e, 0.8, 7.4, 0.8, 1.6)
            dig(scene, "burst", e - 0.8, 6, 0.8)
            Glow(scene, "vat", 1, GRAVE[1] - 4, 580, 130, 46, 0.85 * flow * (0.88 + 0.12 * sin(e * 5)), 0.45, 1, 0.15)
            for index = 1, 16 do
                local s = e - 0.9 - 0.32 * index
                if s > 0 and s < 3.6 then
                    -- It wells up, leans over and rolls away along the ground.
                    local luck, side = scatter(index, 24), index % 2 == 0 and 1 or -1
                    local x = GRAVE[1] - 4 + side * ((8 + 16 * luck) * s + 3 * s * s)
                    local y = 582 - 46 * (0.6 + 0.6 * luck) * sin(min(pi, s * 0.95))
                    Tint(Put(scene, "cloud" .. index, "mist", index % 3 == 0 and 6 or 3, x, y, 0.75 * smooth(s * 2.5) * (1 - smooth((s - 1.6) / 2)), side * 16 * sin(s), (0.35 + 0.3 * s) * side, 0.55 + 0.32 * s, 598),
                        0.5, 0.95, 0.22)
                end
            end
            for index = 1, 12 do
                local s = e - 1.1 - 0.45 * index
                if s > 0 and s < 1.6 then
                    local luck = scatter(index, 25)
                    local x, y = GRAVE[1] - 4 + 54 * (luck - 0.5) + 4 * sin(s * 5 + index), 582 - (36 + 26 * luck) * s
                    -- Bubbles swell and pop.
                    local size = (6 + 7 * luck) * (0.5 + 0.5 * s) + 26 * smooth((s - 1.35) / 0.25)
                    Glow(scene, "bubble" .. index, 5, x, y, size, size, smooth(s * 5) * (1 - smooth((s - 1.35) / 0.25)), 0.65, 1, 0.3)
                end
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

---------------------------------------------------------------- Winter Veil

local DRIFT = { 104, 584 }            -- the middle of the drift, along its foot
local DEEP = 25                       -- how tall it is once it's built up
local TREE = { 41, 447 }              -- where the star sits
-- The baubles in the order they light, then points along the branches.
local BAUBLES = { { 48, 487.5, 1, 0.35, 0.25 }, { 23.6, 515.5, 1, 0.75, 0.3 }, { 64.4, 540, 1, 0.35, 0.25 } }
local TIPS = {
    { 31, 457 }, { 55, 467 }, { 21, 474 }, { 43, 468 }, { 13, 493 }, { 66, 499 }, { 34, 499 },
    { 50, 503 }, { 71, 524 }, { 46, 521 }, { 14, 531 }, { 54, 535 }, { 22, 538 },
}

-- Snow kicked up, `s` seconds ago.
local function poof(scene, id, s, x, y, count, reach)
    if s < 0 or s > 1.1 then return end
    for index = 1, count do
        local luck, other = scatter(index, 3), scatter(index, 8)
        local across, up = (luck - 0.5) * 80 * reach, (18 + 40 * other) * reach
        local size = (5 + 5 * luck) * (1 + 0.8 * s)
        Glow(scene, id .. index, 6, x + across * s, y - up * s + 55 * s * s, size, size, 0.6 * (1 - s / 1.1), 0.72, 0.82, 0.95)
    end
end

-- Where a point `up` units above the foot goes as something leans from its foot.
local function lean(x, y, up, angle)
    local turn = angle * pi / 180
    return x + up * sin(turn), y - up * cos(turn)
end

Scene.Themes.winterveil = {
    draw = function(scene, t, fill, e, left)
        -- Snow falls the whole time, heavier as the drift builds up.
        for index = 1, 26 do
            local luck, other = scatter(index, 1), scatter(index, 2)
            local at = t / (9 + 6 * luck) + other
            local round = floor(at)
            at = at - round
            local much = smooth(8 + 18 * fill + 6 * scene.stir - index + 1)
            local x = 14 + 186 * scatter(index, round % 50 + 10) + 7 * sin(t * (0.5 + 0.5 * other) + index * 2)
            local land = 560 + 28 * scatter(index, round % 50 + 70)
            local size = 3 + 2.6 * luck
            Glow(scene, "flake" .. index, 6, x, Life.TOP + 4 + (land - Life.TOP - 4) * at, size, size,
                much * (0.45 + 0.4 * luck) * smooth(at * 7) * smooth((1 - at) * 12), 0.8, 0.88, 1)
        end
        local deep = fill * left * (1 - (scene.dug or 0))
        scene.dug = nil
        -- A click lobs a snowball onto it.
        local s = scene.since
        local top = DRIFT[2] - DEEP * deep
        local x = DRIFT[1] + 34 * (scatter(floor(scene.clicked * 7) % 97, 4) - 0.5)
        if e == 0 and s < 0.5 then
            Put(scene, "ball", "ball", 5, x - 30 * (1 - 2 * s), top - 90 + 360 * s * s, smooth(s * 12), 300 * s)
        end
        if e == 0 then poof(scene, "plop", s - 0.5, x, top + 2, 6, 0.6) end
        local thud = (e == 0 and s >= 0.5) and 0.12 * exp(-5 * (s - 0.5)) * cos((s - 0.5) * 16) or 0
        Put(scene, "drift", "drift", 4, DRIFT[1], DRIFT[2], smooth(deep * 6), 0, 0.5 + 0.5 * deep, max(0.01, deep * (1 - thud)))
    end,
    endings = {
        -- A snowman builds himself, and tips his hat.
        snowman = function(scene, e, t)
            local up = smooth((e - 0.4) / 1.5)
            local gone = smooth((e - 8.2) / 1.4)
            scene.dug = 0.45 * up
            local x, y = DRIFT[1], DRIFT[2] - 3 + 58 * (1 - up) + 86 * gone
            local low = DRIFT[2] - 2
            local dance = window(e, 4.6, 8.1, 0.5)
            local angle = 5 * dance * sin((e - 4.6) * 4.2)
            local bump = e > 2.5 and 0.07 * exp(-5 * (e - 2.5)) * cos((e - 2.5) * 18) or 0
            Put(scene, "body", "body", 1, x, y, 1, angle, 1 + bump, 1 - bump, low)
            local drop = max(0, min(1, (e - 1.9) / 0.6))
            local nx, ny = lean(x, y, 43 * (1 - bump), angle)
            local nod = angle * 1.5 + 3 * sin(t * 1.3)
            Put(scene, "head", "head", 2, nx, ny - 85 * (1 - drop * drop), smooth((e - 1.9) * 7), nod, nil, nil, low)
            local float = max(0, min(1, (e - 2.9) / 1.3))
            local tip = window(e, 5.6, 7.3, 0.35)
            local hx, hy = lean(nx, ny, 20, nod)
            Put(scene, "hat", "hat", 3, hx + 14 * (1 - float) * sin(e * 5) + 9 * tip, hy - 75 * (1 - float) - 9 * tip,
                smooth((e - 2.9) * 5), nod + 14 * (1 - float) * cos(e * 5) + 14 * tip, nil, nil, low)
            poof(scene, "puff", e - 0.5, x, DRIFT[2] - 20, 8, 1)
            poof(scene, "land", e - 2.5, x, ny, 6, 0.6)
        end,
        -- A parcel lands, and what's inside wants a look round.
        parcel = function(scene, e, t)
            local fall = max(0, min(1, (e - 0.3) / 0.7))
            local fade = 1 - smooth((e - 8.6) / 1)
            scene.dug = 0.5 * smooth((e - 0.9) * 5)
            local x, y = DRIFT[1], DRIFT[2] - 8 - 130 * (1 - fall * fall)
            local shake = window(e, 1.5, 2.4, 0.15) * 4 * sin(e * 38)
            Put(scene, "box", "box", 1, x, y, fade * smooth((e - 0.3) * 6), shake)
            local out = window(e, 2.8, 6.6, 0.6, 0.45)
            if out > 0 then
                local look = window(e, 3.6, 6.2, 0.3) * sin((e - 3.6) * 2.4)
                local rim = y - 24.6
                Put(scene, "robot", "robot", 2, x + 2.5 * look, rim + 27 - 21 * out, 1, 9 * look, nil, nil, rim)
                local ex, ey = lean(x + 2.5 * look, rim + 27 - 21 * out, 16, 9 * look)
                if ey < rim then
                    Glow(scene, "eye", 3, ex, ey, 24, 24, 0.75 * out * (0.8 + 0.2 * sin(t * 7)), 1, 0.7, 0.3)
                end
            end
            -- The lid hops off to one side and back on again.
            local off = max(0, min(1, (e - 2.4) / 0.6)) - max(0, min(1, (e - 6.7) / 0.6))
            local nudge = e > 7.3 and 1.5 * exp(-6 * (e - 7.3)) * sin((e - 7.3) * 30) or 0
            Put(scene, "lid", "lid", 3, x - 31 * off, y - 18.5 + 19 * off - 34 * sin(pi * off), fade * smooth((e - 0.3) * 6), shake - 62 * off + nudge)
            poof(scene, "land", e - 1, x, DRIFT[2] - 12, 9, 1)
            poof(scene, "pop", e - 2.4, x, y - 26, 6, 0.8)
        end,
        -- Greatfather Winter's sleigh flies itself over, and again far off.
        sleigh = function(scene, e)
            local function pass(id, f, from, to, y, rise, size, level)
                if f <= 0 or f >= 1 then return end
                local x = from + (to - from) * f
                local way = size < 0 and -1 or 1
                local high = y - rise * sin(pi * f * 0.8) + 2 * sin(e * 5) * math.abs(size)
                local angle = -way * (5 * cos(pi * f * 0.8) + 1)
                local big = math.abs(size)
                Glow(scene, id .. "under", level, x, high + 8 * big, 76 * big, 34 * big, 0.5, 1, 0.75, 0.35)
                Put(scene, id, "sleigh", level, x, high, 1, angle, size, big)
                Glow(scene, id .. "light", level + 1, x + 12.5 * size, high - 6 * big, 30 * big, 30 * big, 0.85, 1, 0.7, 0.3)
                for index = 1, 26 do
                    -- It flies on this stuff, which hangs in the air behind it.
                    local luck, ago = scatter(index, 9), 0.03 + 0.05 * index
                    local g = f - ago * 0.28
                    if g > 0 then
                        local sx = from + (to - from) * g - 12 * size
                        local sy = y - rise * sin(pi * g * 0.8) + (18 * scatter(index, 6)) * big + 20 * ago
                        local s = (4 + 5 * luck) * (0.45 + 0.4 * big)
                        Glow(scene, id .. index, level, sx, sy, s, s, (1 - index / 27) * (0.65 + 0.35 * sin(e * 14 + index * 2)), 1, 0.85, 0.5)
                    end
                end
            end
            pass("near", (e - 0.4) / 4.4, -45, 290, 482, 42, 1.4, 5)
            pass("far", (e - 5) / 3.8, 235, -40, 428, 18, -0.5, -1)
        end,
        -- The northern lights come out.
        aurora = function(scene, e, t)
            local on = window(e, 0.5, 9.4, 1.8, 2)
            for band = 1, 3 do
                local first = ({ 0, 0.5, 1 })[band]
                for index = 1, 15 do
                    -- Each curtain is a row of tall lights, rippling along.
                    local f = (index - 0.5) / 15
                    local x = 12 + 190 * f
                    local wave = sin(f * 5 + t * (0.55 + 0.12 * band) + band * 2.1)
                    local y = 420 + 19 * band + 15 * wave
                    local bright = 0.5 + 0.5 * sin(f * 9 - t * (1.1 + 0.2 * band) + band * 1.7)
                    local mix = smooth(0.5 + 0.5 * sin(f * 3 + t * 0.4 + band))
                    Glow(scene, "curtain" .. band .. "." .. index, -2, x + 5 * wave, y, 34, 76 + 26 * bright, smooth(on * 2 - first) * (0.16 + 0.34 * bright),
                        band == 3 and 0.35 + 0.35 * mix or 0.12, band == 3 and 0.35 or 0.75 + 0.2 * mix, band == 3 and 0.95 or 0.45 + 0.4 * (1 - mix))
                end
            end
            Glow(scene, "snow", 2, DRIFT[1], DRIFT[2] - 8, 200, 44, 0.45 * on * (0.85 + 0.15 * sin(t * 0.9)), 0.2, 0.8, 0.6)
            for index = 1, 16 do
                local shine = max(0, sin(t * (1.3 + scatter(index, 31)) + index * 2.3))
                Glow(scene, "frost" .. index, 5, 22 + 164 * scatter(index, 32), 562 + 30 * scatter(index, 33), 8 * shine, 8 * shine, on * shine, 0.7, 1, 0.9)
            end
        end,
        -- A star settles on the tree and the baubles light up.
        star = function(scene, e, t)
            local f = max(0, min(1, (e - 0.4) / 1.9))
            local fade = 1 - smooth((e - 8.4) / 1.3)
            local x = TREE[1] + 62 * (1 - f) + 12 * sin(f * 9) * (1 - f)
            local y = TREE[2] - 34 * (1 - f) - 8 * sin(pi * f)
            local on = smooth((e - 2.3) * 3)
            Glow(scene, "starlight", 4, x, y - 11, 60 + 45 * on, 60 + 45 * on, fade * smooth(f * 6) * (0.45 + 0.35 * on + 0.08 * sin(t * 3)), 1, 0.78, 0.4)
            Put(scene, "star", "star", 5, x, y, fade * smooth(f * 6), 22 * (1 - f) * cos(f * 9))
            if f < 1 then
                for index = 1, 7 do
                    local g = f - 0.035 * index
                    if g > 0 then
                        Glow(scene, "trail" .. index, 4, TREE[1] + 62 * (1 - g) + 12 * sin(g * 9) * (1 - g), TREE[2] - 42 * (1 - g) - 8 * sin(pi * g) + 5 * index * 0.6,
                            6, 6, 0.8 * (1 - index / 8), 1, 0.85, 0.5)
                    end
                end
            end
            for index, b in ipairs(BAUBLES) do
                local lit = smooth((e - 2.4 - 0.45 * index) * 4) * fade
                Glow(scene, "bauble" .. index, 4, b[1], b[2], 42, 42, lit * (0.8 + 0.15 * sin(t * 2.6 + index * 2)), b[3], b[4], b[5])
            end
            for index, p in ipairs(TIPS) do
                local lit = smooth((e - 4 - 0.12 * index) * 4) * fade
                Glow(scene, "tip" .. index, 4, p[1], p[2], 12, 12, lit * (0.6 + 0.4 * sin(t * 3.4 + index * 2.3)), 1, 0.82, 0.5)
            end
        end,
    },
}

---------------------------------------------------------------- Totem

local BOWL = { 118, 553 }
local SMOKE = { 0.74, 0.79, 0.84 }

local function smoke(scene, id, level, x, y, alpha, angle, size, tall)
    Tint(Put(scene, id, "puff", level, x, y, alpha, angle, size, tall), SMOKE[1], SMOKE[2], SMOKE[3])
end

-- The four totems form in the smoke, drop, and stand in the ground.
local AIR, GROUND = 524, 593          -- where a totem's foot is while it forms, and once it's planted
local FORMED, DOWN, GONE = 1.1, 1.4, 8.3

-- Its foot and how solid it is, `e` seconds in, and how long since it landed.
local function plant(scene, name, e, sway)
    local f = max(0, min(1, (e - FORMED) / (DOWN - FORMED)))
    local since = e - DOWN
    local jolt = since > 0 and exp(-6 * since) * sin(since * 34) or 0
    local y = AIR + (GROUND - AIR) * f * f
    local there = 1 - smooth((e - GONE) / 1.2)
    local solid = smooth(e / FORMED)
    Tint(Put(scene, "totem", name, 4, 107, y, (0.5 + 0.5 * solid) * there, 3 * jolt + (sway or 0), 1, 1 + 0.05 * jolt, GROUND),
        SMOKE[1] + (1 - SMOKE[1]) * solid, SMOKE[2] + (1 - SMOKE[2]) * solid, SMOKE[3] + (1 - SMOKE[3]) * solid)
    for index = 1, 8 do
        -- Dust as it lands, and smoke as it goes.
        local side = index % 2 == 0 and 1 or -1
        if since > 0 and since < 1.2 then
            Tint(Put(scene, "dust" .. index, "puff", 5, 107 + side * (10 + 11 * index * (1 - exp(-3 * since))), 592 - 9 * since, 0.5 * smooth(since * 12) * (1 - since / 1.2),
                70 * index + 60 * since, 0.3 + 0.6 * since), 0.6, 0.5, 0.4)
        end
        local off = e - GONE
        if off > 0 and off < 1.5 then
            smoke(scene, "off" .. index, 5, 107 + 11 * side * (1 + off), 588 - 11 * index - 20 * off, 0.45 * smooth(off * 5) * (1 - off / 1.5), 80 * index + 40 * off, 0.6 + 0.5 * off)
        end
    end
    return since, smooth(since * 3) * there
end

-- An'she and Mu'sha, the sun and the moon, `near` of the way to meeting.
local function sky(scene, t, alpha, turn, reach, lift)
    local c, s = cos(turn), sin(turn)
    local sx, sy, mx, my = 107 + reach * c, lift + 0.5 * reach * s, 107 - reach * c, lift - 0.5 * reach * s
    local beat = 0.92 + 0.08 * sin(t * 2.3)
    Glow(scene, "sunglow", 3, sx, sy, 92, 92, 0.6 * alpha * beat, 1, 0.55, 0.15)
    Glow(scene, "sun", 4, sx, sy, 40, 40, alpha, 1, 0.78, 0.35)
    Glow(scene, "suncore", 5, sx, sy, 22, 22, alpha, 1, 0.95, 0.75)
    Glow(scene, "moonglow", 3, mx, my, 76, 76, 0.5 * alpha * beat, 0.35, 0.55, 1)
    Glow(scene, "moon", 4, mx, my, 32, 32, alpha, 0.6, 0.78, 1)
    Glow(scene, "mooncore", 5, mx, my, 17, 17, alpha, 0.95, 0.98, 1)
    return sx, sy, mx, my
end

Scene.Themes.totem = {
    draw = function(scene, t, fill, e, left)
        local fan = exp(-1.3 * scene.since)
        local parted = 1 - smooth((e - 0.5) / 1.4)
        -- Up out of the bowl.
        for index = 1, 9 do
            local p = (t * (0.085 + 0.002 * index) + index / 9) % 1
            local x = BOWL[1] + 1 - 9 * p + (5 + 24 * p) * sin(index * 2.4 + t * 0.35) * p + 26 * fan * p * sin(index * 5)
            smoke(scene, "up" .. index, 1, x, BOWL[2] - 3 - 64 * p, smooth(p * 6) * (1 - smooth((p - 0.6) / 0.4)) * (0.12 + 0.4 * fill + 0.35 * fan)
                * min(1, fill * 30) * left * parted, index * 83 + 50 * p, 0.26 + 0.75 * p)
        end
        -- Where it gathers.
        for index = 1, 10 do
            local a = index * 2.4 + t * (index % 2 == 0 and 0.13 or -0.1)
            local reach = (0.55 + 0.45 * scatter(index, 41)) * (1 + 0.5 * fan + 1.3 * (1 - parted))
            smoke(scene, "cloud" .. index, 2, 107 + 50 * reach * cos(a), 482 + 17 * reach * sin(a * 1.3),
                smooth(fill * 1.5 - 0.06 * index) * parted * left * (0.3 + 0.1 * sin(t * 0.8 + index)), index * 61 + 8 * t, 1 + 0.5 * scatter(index, 42))
        end
        -- And what it's turning into.
        if e == 0 and fill > 0.25 then
            local shape = smooth((fill - 0.25) / 0.75) * (0.42 + 0.08 * sin(t * 1.4))
            if scene.ending == "sky" then
                sky(scene, t, shape, 0.12 * sin(t * 0.7), 30, 482)
            else
                Tint(Put(scene, "totem", scene.ending, 4, 107 + 1.5 * sin(t * 0.6), AIR + 1.2 * sin(t * 0.9), shape, 0, 1), SMOKE[1], SMOKE[2], SMOKE[3])
            end
        end
        Glow(scene, "bowl", 3, BOWL[1] - 1, BOWL[2] + 3, 40, 18, (0.15 + 0.35 * fill) * left * min(1, fill * 10) * (0.85 + 0.15 * sin(t * 3.1))
            + 0.5 * fan + 0.12 * scene.stir, 1, 0.5, 0.2)
    end,
    endings = {
        -- It shakes the ground.
        earth = function(scene, e)
            local sway = 0
            for index = 1, 4 do
                local s = e - DOWN - 0.1 - 1.45 * index
                if s > 0 and s < 1.4 then
                    sway = sway + 2.2 * exp(-5 * s) * sin(s * 38)
                    Glow(scene, "pulse" .. index, 2, 107, 589, 60 + 190 * (1 - exp(-3 * s)), 22 + 26 * s, 0.9 * exp(-3 * s), 0.55, 0.95, 0.35)
                    for bit = 1, 12 do
                        local luck, side = scatter(bit, 45 + index), bit % 2 == 0 and 1 or -1
                        local x = 107 + side * (16 + 76 * luck) + side * 10 * s
                        Tint(Put(scene, "clod" .. index .. "." .. bit, "puff", 5, x, 592 - (70 + 60 * luck) * s + 120 * s * s, smooth(s * 12) * (1 - smooth((s - 0.7) / 0.5)),
                            90 * bit + 200 * s, 0.14 + 0.16 * luck), 0.62, 0.48, 0.32)
                    end
                end
            end
            local _, on = plant(scene, "earth", e, sway)
            Glow(scene, "gems", 5, 107, GROUND - 52, 46, 84, 0.3 * on * (0.8 + 0.2 * sin(e * 4)), 0.45, 1, 0.35)
        end,
        -- It burns, and lets go a nova or two.
        fire = function(scene, e, t)
            local _, on = plant(scene, "fire", e)
            local flick = 0.88 + 0.08 * sin(t * 13) + 0.04 * sin(t * 29)
            Glow(scene, "heat", 2, 107, 512, 120, 110, 0.55 * on * flick, 1, 0.42, 0.1)
            for index = 1, 22 do
                local at = t * 1.4 + scatter(index, 46)
                local round = floor(at)
                at = at - round
                local lick = Put(scene, "lick" .. index, "puff", 5, 107 + 17 * (scatter(round, index) - 0.5) * (1 - 0.6 * at) + 3 * sin(t * 6 + index) * at, 506 - 38 * at,
                    0.8 * on * smooth(at * 6) * (1 - at), 24 * sin(index), 0.42 * (1 - 0.6 * at), 0.85 * (1 - 0.35 * at))
                if lick then lick:SetBlendMode("ADD") end
                Tint(lick, 1, 0.62 - 0.42 * at, 0.16 - 0.12 * at)
            end
            for index = 1, 3 do
                local s = e - 1.2 - 1.9 * index
                if s > 0 and s < 1.3 then
                    Glow(scene, "nova" .. index, 6, 107, 520, 70 + 110 * s, 60 + 90 * s, 0.9 * exp(-4.5 * s), 1, 0.6, 0.25)
                    for bit = 1, 18 do
                        local a = 2 * pi * bit / 18 + index
                        local reach = 88 * (1 - exp(-2.6 * s)) * (0.8 + 0.3 * scatter(bit, 47))
                        Glow(scene, "spit" .. index .. "." .. bit, 6, 107 + reach * cos(a), 520 + 0.72 * reach * sin(a) + 14 * s * s, 9, 9, 1 - smooth(s / 1.2), 1, 0.55, 0.15)
                    end
                end
            end
        end,
        -- A healing stream.
        water = function(scene, e, t)
            local _, on = plant(scene, "water", e)
            Glow(scene, "cool", 2, 107, 520, 110, 130, 0.45 * on * (0.9 + 0.1 * sin(t * 2.2)), 0.2, 0.6, 1)
            Glow(scene, "pool", 3, 107, 591, 150 * on, 20, 0.7 * on, 0.3, 0.7, 1)
            for index = 1, 40 do
                -- Up out of the top and over, two streams to a side.
                local at = (e * 0.55 + index / 40) % 1
                local side, far = index % 2 == 0 and 1 or -1, index % 4 < 2 and 56 or 34
                local x = 107 + side * far * at ^ 0.8
                local y = 506 - 34 * 4 * at * (1 - at) * (far / 56) + 84 * at * at
                local size = 8 + 4 * sin(pi * at)
                Glow(scene, "stream" .. index, 5, x, y, size, size, on * smooth(at * 9) * smooth((1 - at) * 9) * smooth((e - DOWN) * 1.1 - 1.2 * at), 0.4, 0.8, 1)
            end
            for index = 1, 10 do
                local at = (e * 0.38 + scatter(index, 48)) % 1
                Glow(scene, "mend" .. index, 6, 107 + 130 * (scatter(index, 49) - 0.5), 588 - 70 * at, 9, 9, on * sin(pi * at), 0.45, 1, 0.75)
            end
        end,
        -- The wind gets up around it.
        air = function(scene, e, t)
            local _, on = plant(scene, "air", e, 1.6 * sin(e * 5) * smooth(e - 2))
            Glow(scene, "sky", 2, 107, 520, 110, 130, 0.3 * on, 0.5, 0.8, 1)
            for index = 1, 26 do
                -- Round and round it, in front and then behind.
                local at = (e * 0.3 + index / 26) % 1
                local a = index * 1.9 + e * (5.5 - 1.5 * at)
                local reach = 24 + 46 * at
                local front = sin(a) > 0
                Tint(Put(scene, "gale" .. index .. (front and "f" or "b"), "puff", front and 6 or 3, 107 + reach * cos(a), 588 - 106 * at + 8 * sin(a),
                    0.5 * on * smooth(at * 7) * smooth((1 - at) * 5), 20 * cos(a), 1.05, 0.3), 0.8, 0.92, 1)
            end
            for index = 1, 12 do
                local at = (e * 0.55 + index / 12) % 1
                local a = index * 2.6 + e * 7
                Glow(scene, "glint" .. index, sin(a) > 0 and 7 or 2, 107 + (26 + 46 * at) * cos(a), 588 - 110 * at + 8 * sin(a), 7, 7, on * sin(pi * at), 0.75, 0.95, 1)
            end
        end,
        -- An'she and Mu'sha chase each other round, and meet.
        sky = function(scene, e, t)
            local meet = 5.6
            local near = smooth((e - 3.4) / (meet - 3.4))
            local s = e - meet
            local alpha = (0.5 + 0.5 * smooth(e / FORMED)) * (1 - smooth(s / 0.5))
            local turn = 0.12 * sin(t * 0.7) * (1 - smooth(e)) + 1.1 * e * smooth(e / 1.5) + 7 * near * near
            local reach, lift = (30 + 26 * smooth(e / 2)) * (1 - near), 482
            sky(scene, t, alpha, turn, reach, lift)
            for index = 1, 9 do
                -- Each trails a little of its light.
                local back = turn - 0.13 * index * (1 + near)
                local fade = alpha * smooth(e - 0.6) * (1 - index / 10) * 0.7
                Glow(scene, "gold" .. index, 3, 107 + reach * cos(back), lift + 0.5 * reach * sin(back), 20, 20, fade, 1, 0.65, 0.2)
                Glow(scene, "silver" .. index, 3, 107 - reach * cos(back), lift - 0.5 * reach * sin(back), 17, 17, fade, 0.45, 0.65, 1)
            end
            if s > 0 then
                Glow(scene, "meet", 6, 107, lift, 90 + 130 * s, 90 + 100 * s, exp(-1.9 * s) * smooth(s * 9) * smooth((9.6 - e) / 0.8), 1, 0.9, 0.7)
                for index = 1, 30 do
                    -- Stars, which hang there and go out.
                    local a, luck = index * 2.4, scatter(index, 50)
                    local far = (22 + 70 * luck) * (1 - exp(-1.9 * s))
                    Glow(scene, "star" .. index, 6, 107 + far * cos(a), lift + 0.8 * far * sin(a) + 3 * s * s, 9, 9,
                        smooth(s * 6) * smooth((3.9 - s - luck) / 1) * (0.65 + 0.35 * sin(t * 7 + index * 2)), index % 2 == 0 and 1 or 0.65, 0.85, index % 2 == 0 and 0.5 or 1)
                end
            end
        end,
    },
}

---------------------------------------------------------------- Tusk

local FIRE = { 106.5, 576 }
local LOGS = { { 101, 572, -14 }, { 113, 572.5, 13 }, { 106, 568, 5 }, { 107, 574, -3 } }

-- Sparks thrown up from the fire.
local function sparks(scene, id, s, count, reach, wide)
    if s < 0 or s > 2 then return end
    for index = 1, count do
        local luck, other = scatter(index, 51), scatter(index, 52)
        local life = s / (0.9 + 1.1 * other)
        if life < 1 then
            local x = FIRE[1] + (luck - 0.5) * (14 + wide * s) + 4 * sin(s * 6 + index)
            local y = FIRE[2] - 8 - (40 + 70 * other) * reach * (1 - exp(-1.6 * s))
            local size = 4 + 3 * luck
            Glow(scene, id .. index, 6, x, y, size, size, smooth(s * 10) * (1 - life * life), 1, 0.55 + 0.25 * (1 - life), 0.2)
        end
    end
end

local function flames(scene, t, size, lean, alpha)
    for layer = 1, 3 do
        local side = layer - 2
        local k = t * (5 + 0.6 * layer) + layer * 1.7
        local big = size * (side == 0 and 1 or 0.68) * (1 + 0.06 * sin(t * 7 + layer * 2))
        local mix = smooth(k % 1)
        for step = 0, 1 do
            local name = "flame" .. ((floor(k) + step + layer) % 4 + 1)
            Put(scene, "flame" .. layer .. name, name, side == 0 and 2 or 3, FIRE[1] + side * 9 * min(1, 0.5 + size), FIRE[2] + 1 + math.abs(side),
                alpha * (step == 0 and 1 - smooth((mix - 0.5) * 2) or smooth(mix * 2)), lean * (3 + side) + 2 * sin(t * 3 + layer),
                big * 1.15, big)
        end
    end
end

-- When each shot is loosed, where it lands, which way it flies and how big it is.
local SHOTS = { { 0.5, 160, 588, 1, 0.62 }, { 2.1, 48, 590, -1, 0.72 }, { 3.7, 176, 584, 1, 0.6 }, { 5.2, 70, 590, -1, 0.75 }, { 6.2, 130, 592, 1, 0.9 } }

local function dust(scene, id, x, s)
    if s < 0 or s > 1 then return end
    Tint(Put(scene, id, "puff", 5, x, 590 - 9 * s, 0.4 * smooth(s * 8) * (1 - s), 90 * s, 0.35 + 0.7 * s), 0.62, 0.5, 0.38)
end

Scene.Themes.tusk = {
    draw = function(scene, t, fill, e, left)
        local logs = scene.logs or {}
        scene.logs = logs
        if scene.logRound ~= scene.round then
            scene.logRound = scene.round
            for index = 1, #LOGS do logs[index] = nil end
        end
        for index, slot in ipairs(LOGS) do
            if not logs[index] and fill > 0.04 + (index - 1) * 0.23 then logs[index] = t end
            if logs[index] then
                local s = t - logs[index]
                local fall = min(1, s / 0.45)
                local x, y = slot[1], slot[2] - 60 * (1 - fall * fall)
                local burnt = smooth((s - 1) / 6)
                local shown = smooth(s * 6) * left
                Put(scene, "log" .. index, "log", 1, x, y, shown * (1 - smooth((burnt - 0.6) / 0.4)), slot[3], 0.94)
                Put(scene, "char" .. index, "char", 1, x, y, shown * smooth(burnt / 0.6), slot[3], 0.94)
                sparks(scene, "land" .. index, s - 0.42, 4, 0.45, 26)
            end
        end
        -- A click throws one more on, which goes up in no time.
        local s = scene.since
        if s < 1.6 then
            local f = min(1, s / 0.5)
            Put(scene, "thrown", "log", 3, 178 - 70 * f, FIRE[2] - 7 - 62 * sin(pi * (0.25 + 0.75 * f)), smooth(s * 12) * (1 - smooth((s - 0.7) / 0.7)), -200 * (1 - f), 0.8)
            sparks(scene, "hit", s - 0.48, 14, 0.9, 46)
        end
        local flare = s > 0.45 and 0.22 * exp(-1.8 * (s - 0.45)) or 0
        local size = (0.1 + 0.95 * fill ^ 0.85) * min(1, fill * 12) * left + flare + 0.05 * scene.stir + (scene.swell or 0)
        -- It jumps to the war drums, two beats and a rest.
        local bar = t % 1.6
        local drum = exp(-7 * bar) + (bar > 0.4 and exp(-7 * (bar - 0.4)) or 0)
        size = max(0, size + 0.1 * drum * fill * left)
        flames(scene, t, size, scene.gust or 0, min(1, size * 7))
        local flicker = 0.9 + 0.06 * sin(t * 9) + 0.04 * sin(t * 14.3)
        Glow(scene, "fire", 0, FIRE[1], FIRE[2] - 16 * size, 80 + 90 * size, 40 + 100 * size, min(0.6, 0.55 * size) * flicker, 1, 0.45, 0.15)
        scene.swell, scene.gust = nil, nil
    end,
    endings = {
        -- A war drum, and the fire answers it.
        drum = function(scene, e)
            local x, y = 61, 594
            local fall = max(0, min(1, (e - 0.4) / 0.45))
            local shown = smooth((e - 0.4) * 7) * (1 - smooth((e - 8.5) / 0.9))
            local thump, swell = 0, 0
            for index, at in ipairs({ 1.9, 2.35, 3.1, 3.55, 4.3, 4.75, 5.3, 5.6, 5.9, 6.2, 6.5, 7.1 }) do
                local s = e - at
                if s > 0 and s < 1.5 then
                    local hard = index == 12 and 1.9 or 1
                    thump = thump + hard * exp(-9 * s) * cos(s * 30)
                    swell = swell + 0.2 * hard * exp(-5 * s)
                    Glow(scene, "beat" .. index, 6, x, y - 31, 56 + 130 * s * hard, 56 + 110 * s * hard, 0.55 * exp(-5 * s) * shown, 1, 0.5, 0.2)
                    sparks(scene, "jump" .. index, s, index == 12 and 18 or 5, 0.5 * hard, 40)
                end
            end
            local land = e - 0.85
            if land > 0 then thump = thump + 1.4 * exp(-7 * land) * cos(land * 22) end
            for index = 1, 4 do dust(scene, "land" .. index, x + 17 * (index - 2.5) * (1 + land), land) end
            Put(scene, "drum", "drum", 4, x, y - 70 * (1 - fall * fall), shown, 0, 1 + 0.035 * thump, 1 - 0.05 * thump)
            scene.swell = swell
        end,
        -- An axe comes down out of the dark and bites into the dirt.
        axe = function(scene, e)
            local s = e - 0.7
            if s > 0 then
                local f = min(1, s / 0.55)
                local hit = s - 0.55
                local shake = hit > 0 and 5 * exp(-5 * hit) * sin(hit * 42) or 0
                Put(scene, "axe", "axe", 5, 150 + 60 * (1 - f), 592 - 215 * (1 - f * f), smooth(s * 9) * (1 - smooth((e - 8) / 1.2)),
                    112 - 400 * (1 - f) + shake, 1, 1, 594)
                if hit > 0 then
                    scene.gust = -4 * exp(-2.5 * hit) * cos(hit * 9)
                    scene.swell = 0.3 * exp(-1.6 * hit)
                    for index = 1, 8 do
                        dust(scene, "dust" .. index, 150 + (index - 4.5) * (5 + 13 * hit), hit / (0.9 + 0.5 * scatter(index, 71)))
                    end
                    Glow(scene, "clash", 6, 150, 586, 70, 40, exp(-7 * hit), 1, 0.7, 0.35)
                    sparks(scene, "bite", hit, 18, 1.1, 90)
                    -- Firelight runs along the edge now and then.
                    for index = 1, 2 do
                        Glow(scene, "gleam" .. index, 6, 150 + 14 * sin(e * 1.5), 585, 20, 9, 0.6 * window(hit, 1.4 * index, 1.4 * index + 1, 0.4), 1, 0.75, 0.45)
                    end
                end
            end
        end,
        -- The clan's banner is driven in, and catches the wind.
        banner = function(scene, e)
            local shown = smooth((e - 0.5) / 0.4) * (1 - smooth((e - 8.2) / 1))
            local f = min(1, max(0, (e - 0.5) / 0.6))
            local hit = e - 1.1
            local wind = max(window(e, 2, 4.6, 0.8, 0.9), window(e, 5.4, 8.6, 0.8, 0.9))
            local lean = (hit > 0 and 3 * exp(-4 * hit) * sin(hit * 30) or 0) + wind * (1 + 0.8 * sin(e * 3.1))
            local x, y = 62, 594 - 34 * (1 - f * f)
            Put(scene, "hang", "hang", -1, x, y, shown * (1 - smooth((wind - 0.5) / 0.4)), lean)
            Put(scene, "fly", "fly", -1, x, y, shown * smooth(wind / 0.5), lean, 1 + 0.03 * wind * sin(e * 5.3))
            scene.gust = 2.6 * wind * (1 + 0.3 * sin(e * 4))
            scene.swell = 0.16 * wind + (hit > 0 and 0.2 * exp(-2 * hit) or 0)
            for index = 1, 5 do dust(scene, "dust" .. index, x + (index - 3) * (6 + 8 * max(0, hit)), hit / (0.8 + 0.4 * scatter(index, 72))) end
            -- And blows embers off the fire.
            for index = 1, 14 do
                local age = (e * 0.55 + scatter(index, 73)) % 1
                Glow(scene, "ember" .. index, 6, FIRE[1] + 95 * age, FIRE[2] - 14 - 70 * scatter(index, 74) * age - 5 * sin(age * 9 + index), 5, 5,
                    wind * smooth(age * 8) * (1 - age), 1, 0.6, 0.2)
            end
        end,
        -- Bloodlust.
        bloodlust = function(scene, e, t)
            local lust = window(e, 0.7, 8.4, 0.5, 1.3)
            local beat = e % 0.95
            local pulse = exp(-6 * beat) + (beat > 0.22 and 0.7 * exp(-6 * (beat - 0.22)) or 0)
            scene.swell = lust * (0.2 + 0.2 * pulse)
            scene.gust = lust * 1.2 * sin(e * 9)
            Glow(scene, "red", -1, FIRE[1], 520, 250, 230, lust * (0.4 + 0.35 * pulse), 1, 0.08, 0.05)
            Glow(scene, "blood", 4, FIRE[1], FIRE[2] - 26, 90, 110, lust * (0.5 + 0.4 * pulse), 1, 0.12, 0.05)
            for index = 1, 30 do
                -- It streams upwards on both sides, and the fire pulls it in.
                local at = t * 0.62 + scatter(index, 75)
                local round = floor(at)
                at = at - round
                local luck = scatter(round, index)
                local x = FIRE[1] + 170 * (luck - 0.5) * (1 - 0.55 * at) + 5 * sin(t * 4 + index)
                Glow(scene, "rage" .. index, 6, x, 592 - (110 + 60 * luck) * at, 6, 6 + 16 * at, lust * smooth(at * 8) * (1 - at), 1, 0.2 + 0.25 * (1 - at), 0.1)
            end
            for index, at in ipairs({ 0.8, 4.2 }) do
                local s = e - at
                if s > 0 and s < 1.4 then
                    Glow(scene, "roar" .. index, 6, FIRE[1], FIRE[2] - 20, 90 + 180 * s, 70 + 140 * s, exp(-3.5 * s), 1, 0.25, 0.12)
                    sparks(scene, "fly" .. index, s, 16, 1.1, 70)
                end
            end
        end,
        -- The siege begins.
        siege = function(scene, e)
            for index, shot in ipairs(SHOTS) do
                local s = e - shot[1]
                if s > 0 and s < 1 then
                    -- Over in an arc, nose first.
                    local way = shot[4]
                    local x = shot[2] - way * 190 * (1 - s)
                    local y = shot[3] - 120 * (1 - s * s)
                    Glow(scene, "lit" .. index, 4, x, y, 90, 70, 0.4 * smooth(s * 6), 1, 0.45, 0.12)
                    Put(scene, "rock" .. index, "rock", 5, x, y, smooth(s * 8), way * math.deg(math.atan(240 * s / 190)), way * shot[5], shot[5])
                end
                local hit = s - 1
                if hit > 0 and hit < 2.4 then
                    local x, y = shot[2], shot[3]
                    Glow(scene, "blast" .. index, 6, x, y - 6, 120 * shot[5] + 50 * hit, 80 * shot[5] + 40 * hit, 0.95 * exp(-3.2 * hit), 1, 0.55, 0.2)
                    for bit = 1, 12 do
                        local a, luck = pi * (bit - 0.5) / 12, scatter(bit, 80 + index)
                        local reach = (26 + 44 * luck) * shot[5] * (1 - exp(-2.4 * hit))
                        local size = 5 + 3 * luck
                        Glow(scene, "shard" .. index .. "." .. bit, 6, x + reach * cos(a), min(594, y - reach * sin(a) + 26 * hit * hit), size, size,
                            1 - smooth(hit / (1 + luck)), 1, 0.5 + 0.25 * luck, 0.2)
                    end
                    for bit = 1, 3 do dust(scene, "smoke" .. index .. "." .. bit, x + (bit - 2) * (8 + 14 * hit), hit / 1.8) end
                    scene.gust = (scene.gust or 0) + 5 * exp(-3 * hit) * sin(hit * 14)
                    scene.swell = (scene.swell or 0) + 0.18 * exp(-2.5 * hit)
                end
            end
        end,
    },
}

---------------------------------------------------------------- Voodoo

local POT = { 50, 571.5 }
local RIM = 573
local BREWS = { { 0.25, 0.85, 0.75 }, { 0.4, 0.9, 0.3 }, { 0.62, 0.38, 0.95 }, { 0.95, 0.32, 0.38 } }
local GHOUL, GOLD = { 0.36, 0.78, 0.42 }, { 1, 0.76, 0.25 }
local HERBS = { "bone", "shroom", "herbs" }

local function brew(fill)
    local k = max(0, min(0.999, fill)) * (#BREWS - 1)
    local one, two, f = BREWS[floor(k) + 1], BREWS[floor(k) + 2], smooth((k % 1 - 0.3) / 0.4)
    return one[1] + (two[1] - one[1]) * f, one[2] + (two[2] - one[2]) * f, one[3] + (two[3] - one[3]) * f
end

local function splash(scene, id, s, count, r, g, b)
    if s < 0 or s > 0.9 then return end
    for index = 1, count do
        local luck, other = scatter(index, 71), scatter(index, 72)
        local x = POT[1] + (luck - 0.5) * (12 + 46 * s)
        local y = POT[2] - (32 + 34 * other) * s + 75 * s * s
        Tint(Put(scene, id .. index, "bubble", 5, x, y, 1 - smooth((s - 0.5) / 0.4), 0, 0.16 + 0.16 * other), r, g, b)
    end
end

-- Something for the pot, dropped in `s` seconds ago.
local function drop(scene, id, s, which, r, g, b)
    if s < 0 or s > 1.5 then return end
    local f = s / 0.6
    if f < 1.1 then
        local name = HERBS[which % #HERBS + 1]
        Put(scene, id .. name, name, 4, POT[1] + 44 * (1 - f), POT[2] - 92 * (1 - f * f) + 4, smooth(s * 9), 260 * (1 - f), 1.1, 1.1, RIM)
    end
    splash(scene, id .. "drop", s - 0.55, 7, r, g, b)
end

Scene.Themes.voodoo = {
    draw = function(scene, t, fill, e, left)
        local r, g, b = brew(fill * left)
        local new, much = scene.brew, scene.brewed
        if new then r, g, b = r + (new[1] - r) * much, g + (new[2] - g) * much, b + (new[3] - b) * much end
        scene.r, scene.g, scene.b = r, g, b
        local lit = smooth(fill * 1.2) * left
        local stirred = exp(-1.7 * max(0, scene.since - 0.55)) * (scene.since > 0.55 and 1 or 0)
        local heat = min(1, lit + 0.5 * stirred + 0.15 * scene.stir)
        Glow(scene, "brew", 1, POT[1], POT[2], 27, 9, (0.35 + 0.6 * heat) * min(1, fill * 12), r, g, b)
        Glow(scene, "light", -1, POT[1], POT[2] - 14, 66 + 54 * lit, 50 + 46 * lit, 0.42 * heat * (0.92 + 0.08 * sin(t * 2.3)), r, g, b)
        for index = 1, 8 do
            if index <= 2 + 6 * heat then
                local p = (t * (0.5 + 0.35 * heat + 0.06 * index) + index * 0.37) % 1
                local size = (0.18 + 0.22 * scatter(index, 73)) * (0.5 + 0.5 * p) * (0.8 + 0.4 * heat)
                Tint(Put(scene, "bubble" .. index, "bubble", 3, POT[1] + (scatter(index, 74) - 0.5) * 16, POT[2] + 2 - (5 + 9 * heat) * p,
                    min(1, fill * 12) * smooth(p * 6) * (1 - smooth((p - 0.85) / 0.12)), 0, size, size, RIM), r, g, b)
            end
        end
        for index = 1, 6 do
            local p = (t * 0.13 + index / 6) % 1
            Tint(Put(scene, "steam" .. index, "puff", 0, POT[1] + 4 * p + 9 * p * sin(t * 0.5 + index * 2), POT[2] - 6 - 66 * p,
                0.42 * heat * smooth(p * 5) * (1 - smooth((p - 0.35) / 0.65)), index * 70 + 60 * p, 0.3 + 0.8 * p), r, g, b)
        end
        drop(scene, "click", scene.since, floor(scene.clicked * 7), r, g, b)
        if e == 0 and fill > 0.06 then
            local round = floor(t / 8)
            drop(scene, "own", t % 8 - 1, round, r, g, b)
        end
        scene.brew = nil
    end,
    endings = {
        -- The spirit in the mask comes out and says its piece.
        mask = function(scene, e)
            local up = smooth((e - 0.9) / 1.1) * (1 - smooth((e - 7) / 1.1))
            local there = smooth((e - 0.6) / 0.3) * (1 - smooth((e - 8.1) / 0.4))
            local size = 0.62 + 0.5 * up
            local x, y = 104 + 6 * up + 3 * sin(e * 1.3) * up, 584 - 82 * up + 3 * sin(e * 2.1) * up
            local angle = 9 * (1 - up) + 5 * sin(e * 1.7) * up
            local talk = window(e, 2.1, 6.9, 0.3) * max(0, min(1, 0.4 + 1.2 * sin(e * 2.4)))
            local open = (1 + 7 * talk * math.abs(sin(e * 11))) * size
            local c, s = cos(angle * pi / 180), sin(angle * pi / 180)
            Glow(scene, "aura", 1, x, y - 24 * size, 110 * size, 130 * size, 0.3 * there * up, 0.15, 0.8, 0.7)
            for index = 1, 7 do
                local p = (e * 0.45 + index / 7) % 1
                Tint(Put(scene, "rise" .. index, "puff", 2, 105 + (x - 105) * p + 5 * sin(index * 2.2 + e), 562 + (y + 6 - 562) * p,
                    0.5 * there * up * smooth(p * 5) * (1 - smooth((p - 0.7) / 0.3)), 70 * index + 50 * p, 0.35 + 0.6 * p), 0.3, 0.9, 0.8)
            end
            Tint(Put(scene, "mouth", "halo", 2, x, y, 0.8 * there * up, 0, 3.4 * size, 3 * size), 0, 0, 0)
            Tint(Put(scene, "chin", "chin", 3, x - open * s, y + open * c, there * (0.35 + 0.45 * up), angle, size), 0.6, 1, 0.92)
            Tint(Put(scene, "mask", "mask", 4, x, y, there * (0.35 + 0.5 * up), angle, size), 0.6, 1, 0.92)
            for side = -1, 1, 2 do
                local ex, ey = 11.5 * side * size, -38.5 * size
                Glow(scene, "eye" .. side, 5, x + ex * c - ey * s, y + ex * s + ey * c, 30 * size, 17 * size,
                    there * (0.35 + 0.65 * up) * (0.8 + 0.2 * sin(e * 8)), 0.25, 1, 0.85)
            end
            for index = 1, 5 do
                local p = (e * 0.7 + index / 5) % 1
                Tint(Put(scene, "word" .. index, "puff", 5, x + 10 * size + 46 * p, y + 4 - 14 * p + 6 * sin(index * 3 + e),
                    0.5 * window(e, 2.3, 7.2, 0.5) * smooth(p * 5) * (1 - p), 90 * p + 60 * index, 0.25 + 0.6 * p), 0.3, 0.9, 0.8)
            end
        end,
        -- A flask of it, corked and ready to sell.
        potion = function(scene, e)
            local out, land, r, g, b = 0.9, 1.75, 0.45, 1, 0.3
            scene.brew, scene.brewed = GHOUL, window(e, 0.2, 8.6, 0.6, 1)
            splash(scene, "out", e - out, 11, r, g, b)
            local s = e - out
            if s < 0 then return end
            local f, since = min(1, s / (land - out)), e - land
            local x, y = POT[1] + 62 * f, RIM + 4 + 14 * f - 74 * 4 * f * (1 - f) * 0.9
            local rock = since > 0 and 13 * exp(-2.6 * since) * sin(since * 11) or 0
            local there = smooth(s * 9) * (1 - smooth((e - 8) / 0.9))
            local glow = window(e, 2.2, 8.2, 1, 0.8)
            local beat = 0.85 + 0.15 * sin(e * 3.4)
            Glow(scene, "shine", 2, x, y - 16, 70 + 40 * glow, 66 + 40 * glow, 0.65 * there * (0.4 + 0.6 * glow) * beat, r, g, b)
            Put(scene, "flask", "flask", 4, x, y - 14, there, -360 * (1 - f) + rock, 1, 1, f < 0.25 and RIM or nil)
            Glow(scene, "liquid", 5, x, y - 13, 26, 24, 0.6 * there * glow * beat, r, g, b)
            for index = 1, 9 do
                local at = (e * 0.42 + index / 9) % 1
                Tint(Put(scene, "fizz" .. index, "bubble", 5, x + 26 * (scatter(index, 75) - 0.5) + 4 * sin(e * 2 + index), y - 26 - 62 * at, glow * smooth(at * 6) * (1 - smooth((at - 0.8) / 0.2)),
                    0, 0.14 + 0.22 * at * scatter(index, 76)), r, g, b)
            end
            for index = 1, 7 do
                -- Gone in a puff.
                local gone = e - 7.9 - 0.05 * index
                if gone > 0 and gone < 1.4 then
                    Tint(Put(scene, "gone" .. index, "puff", 6, x + 9 * (index - 4) * (0.6 + gone), y - 10 - 4 * (index % 3) - 22 * gone, 0.6 * smooth(gone * 8) * (1 - gone / 1.4), 70 * index + 50 * gone,
                        0.4 + 0.6 * gone), r, g, b)
                end
            end
        end,
        -- The steam pulls a face.
        skull = function(scene, e)
            local up = smooth((e - 0.6) / 1.9)
            local alpha = smooth((e - 0.6) / 0.8) * (1 - smooth((e - 6.9) / 1.5))
            local size = 0.12 + 1.03 * up + 0.12 * smooth((e - 6.9) / 1.5)
            local x, y = POT[1] + 54 * up + 3 * sin(e * 1.1), 560 - 58 * up + 2 * sin(e * 1.7)
            local laugh = window(e, 2.8, 6.6, 0.4) * max(0, min(1, 0.5 + 1.4 * sin(e * 1.9)))
            local open = (1 + 8 * laugh * math.abs(sin(e * 9.5))) * size
            local angle = 5 * sin(e * 1.2)
            local c, s = cos(angle * pi / 180), sin(angle * pi / 180)
            local r, g, b = 0.45, 0.95, 0.5
            scene.brew, scene.brewed = GHOUL, window(e, 0.2, 8.6, 0.6, 1)
            local down = open - 7 * size
            Tint(Put(scene, "jaw", "jaw", 3, x - down * s, y + down * c, 0.8 * alpha, angle, size), r, g, b)
            Tint(Put(scene, "skull", "skull", 4, x, y - 2 * laugh, 0.9 * alpha, angle, size), r, g, b)
            Glow(scene, "ghoulish", 1, x, y - 24, 150 * size, 140 * size, 0.28 * alpha, 0.25, 0.8, 0.35)
            for index = 1, 7 do
                local p = (e * 0.5 + index / 7) % 1
                Tint(Put(scene, "neck" .. index, "puff", 2, POT[1] + (x - POT[1]) * p + 5 * sin(index * 2 + e), 562 + (y + 10 - 562) * p,
                    0.5 * alpha * smooth(p * 5) * (1 - smooth((p - 0.7) / 0.3)), 70 * index + 50 * p, 0.35 + 0.8 * p), r, g, b)
            end
        end,
        -- Too much of everything.
        boil = function(scene, e)
            local up = smooth((e - 0.5) / 1.6) * (1 - smooth((e - 6.6) / 1.6))
            local r, g, b = 0.42, 0.68, 0.36
            scene.brew, scene.brewed = GHOUL, window(e, 0.2, 8.6, 0.6, 1)
            local wobble = 0.05 * sin(e * 9)
            Tint(Put(scene, "head", "froth", 4, POT[1], RIM + 1, min(1, up * 3), 0, 0.72 + 0.4 * up, (0.3 + 1.7 * up) * (1 + wobble)), r, g, b)
            Tint(Put(scene, "head2", "froth", 5, POT[1] + 3, RIM + 2, min(1, up * 2), 0, -(0.6 + 0.4 * up), (0.2 + 0.9 * up) * (1 - wobble)), r, g, b)
            for index = 1, 5 do
                local run = smooth((e - 1.1 - 0.23 * index) / 1.3)
                local fade = 1 - smooth((e - 6.8) / 1.2)
                Tint(Put(scene, "drip" .. index, "drip", 5, POT[1] - 15 + 5 * index, RIM - 1 + math.abs(index - 3), run * fade, 0,
                    0.9 + 0.3 * scatter(index, 81), (0.4 + 2 * scatter(index, 82)) * run), r, g, b)
            end
            for index = 1, 7 do
                local spread = smooth((e - 1.9 - 0.18 * index) / 1.1) * (1 - smooth((e - 6.9 - 0.08 * index) / 1.1))
                local side = index % 2 == 0 and 1 or -1
                Tint(Put(scene, "pool" .. index, "froth", 6, POT[1] + side * 4.2 * (index - 1) * spread + 3, 595 + 2 * scatter(index, 86), min(1, spread * 2), 0,
                    side * (0.4 + 0.35 * scatter(index, 83)) * (0.4 + 0.6 * spread), (0.35 + 0.4 * scatter(index, 87)) * spread * (1 + 0.08 * sin(e * 6 + index * 2))), r, g, b)
            end
            for index = 1, 12 do
                local p = (e * (0.35 + 0.02 * index) + index * 0.29) % 1
                local size = 0.35 + 0.65 * scatter(index, 84)
                Tint(Put(scene, "free" .. index, "bubble", 6, POT[1] + (scatter(index, 85) - 0.35) * 110 * p + 5 * sin(e * 2 + index), RIM - 14 - 110 * p,
                    up * smooth(p * 6) * (1 - smooth((p - 0.8) / 0.1)), 0, size), r, g, b)
            end
        end,
        -- It worked!
        gold = function(scene, e)
            scene.brew, scene.brewed = GOLD, window(e, 0.3, 9, 0.7, 1)
            local bright = window(e, 0.5, 8.4, 0.6, 1.2)
            Glow(scene, "gilt", 0, POT[1], POT[2] - 18, 150, 130, 0.42 * bright * (0.9 + 0.1 * sin(e * 5)), 1, 0.72, 0.25)
            for index = 1, 26 do
                local s = e - 0.8 - 0.13 * index
                if s > 0 then
                    local luck, other = scatter(index, 91), scatter(index, 92)
                    local floorY = 586 + 9 * scatter(index, 93)
                    -- Up out of the pot, down to the ground, one small bounce.
                    local lift, pull = 105 + 45 * other, 190
                    local drift = -26 + 112 * luck
                    local land = (lift + math.sqrt(lift * lift + 2 * pull * (floorY - POT[2]))) / pull
                    local hop = 0.32
                    local x, y = POT[1] + drift * min(s, land + hop) / 1.0, floorY
                    if s < land then y = POT[2] - lift * s + pull * s * s / 2
                    elseif s < land + hop then local f = (s - land) / hop; y = floorY - 26 * f * (1 - f) end
                    x = max(17, min(196, x))
                    local still = s >= land + hop
                    local turn = still and 1 or cos(s * 13 + index)
                    local low = s < 0.2 and RIM or nil
                    Tint(Put(scene, "coin" .. index, "coin", still and 5 or 6, x, y, 1 - smooth((e - 8 - 0.8 * other) / 0.7), still and 0 or 30 * sin(s * 4),
                        (math.abs(turn) < 0.12 and 0.12 or turn) * 0.95, still and 0.42 or 0.95, low), 1, 1, 1)
                    if still then
                        Glow(scene, "glint" .. index, 7, x + 1, y - 1, 9, 9, 0.8 * bright * max(0, sin(e * 3 + index * 1.9) - 0.75) * 4, 1, 0.9, 0.6)
                    end
                end
            end
        end,
    },
}
