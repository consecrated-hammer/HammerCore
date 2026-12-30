local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life
local Scene = Life.Scene

-- What builds up at the foot of the menu in each theme that has a scene, and the
-- five ways each can end.  Positions are units on the rail's art, as in LIFE in
-- tools/build_skins.py, and `e` is seconds since the ending began.

local sin, cos, exp, floor, pi, min, max = math.sin, math.cos, math.exp, math.floor, math.pi, math.min, math.max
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

-- A bird on the wing: `up` and `down` are its two pictures.
local function bird(scene, id, up, down, x, y, angle, size, beat, alpha)
    -- The wings change over quickly, so it never looks like two birds.
    local low = 0.5 - 0.5 * cos(beat * 2 * pi)
    local dip = math.abs(size)
    Put(scene, id .. 1, up, 5, x, y, alpha * (1 - smooth((low - 0.62) / 0.2)), angle, size, dip)
    Put(scene, id .. 2, down, 5, x, y - 3 * low * dip, alpha * smooth((low - 0.42) / 0.2), angle, size, dip)
end
Scene.Bird = bird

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
                bird(scene, "owl", "owl", "down", x, y, 11 * cos(pi * f), 1, e * 1.9 * (1 - glide) + 0.02, 1)
                Put(scene, "image", "owl", -1, x, POOL[2] + 1, 0.3 * exp(-((x - POOL[1]) / 22) ^ 2), 0, 0.6, -0.2)
            end
            f = (e - 5) / 3.2
            if f > 0 and f < 1 then
                bird(scene, "far", "owl", "down", 240 - 262 * f, 446 - 30 * f, 5, -0.55, e * 2.2, 0.8)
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
        -- Greatfather Winter's sleigh goes over, and again far off.
        sleigh = function(scene, e)
            local function pass(id, f, from, to, y, rise, size, level)
                if f <= 0 or f >= 1 then return end
                local x = from + (to - from) * f
                local way = size < 0 and -1 or 1
                local high = y - rise * sin(pi * f * 0.8) + 2 * sin(e * 5) * math.abs(size)
                local angle = -way * (5 * cos(pi * f * 0.8) + 1)
                Put(scene, id, "sleigh", level, x, high, 1, angle, size, math.abs(size))
                Glow(scene, id .. "light", level + 1, x - 32 * size, high + 2 * math.abs(size), 34 * math.abs(size), 34 * math.abs(size), 0.8, 1, 0.7, 0.3)
                for index = 1, 12 do
                    -- Sparkles hang where it's been.
                    local ago = 0.05 + 0.09 * index
                    local g = f - ago * 0.28
                    if g > 0 then
                        local sx = from + (to - from) * g - 62 * size
                        local sy = y - rise * sin(pi * g * 0.8) + (12 + 10 * scatter(index, 6)) * math.abs(size) + 16 * ago
                        local s = (3 + 3 * scatter(index, 9)) * (0.5 + 0.5 * math.abs(size))
                        Glow(scene, id .. index, level, sx, sy, s, s, (1 - index / 13) * (0.6 + 0.4 * sin(e * 14 + index * 2)), 1, 0.85, 0.5)
                    end
                end
            end
            pass("near", (e - 0.4) / 4.2, -75, 330, 478, 38, 1, 5)
            pass("far", (e - 5) / 3.8, 235, -50, 428, 18, -0.36, -1)
        end,
        -- A robin drops in to see what's under the snow.
        robin = function(scene, e)
            local x, y = DRIFT[1] - 2, DRIFT[2] - DEEP + 1
            if e < 2.2 then
                local f = max(0, min(1, (e - 0.5) / 1.7))
                local glide = smooth(f)
                if f > 0 and f < 1 then
                    bird(scene, "bird", "up", "down", -20 + (x + 20) * glide, 440 + (y - 11 - 440) * f * f * (3 - 2 * f) - 6 * sin(pi * f), 14 * (1 - f) - 8 * f, 1, e * 4.6, 1)
                end
            elseif e < 6.8 then
                local s = e - 2.2
                local down = false
                for index, when in ipairs({ 0.9, 1.35, 2.9, 3.25, 3.6 }) do
                    if s > when and s < when + 0.2 then down = true end
                    poof(scene, "peck" .. index, s - when - 0.1, x + 11 + (index > 2 and 9 or 0), y, 4, 0.45)
                end
                local hop = max(0, min(1, (s - 2.1) / 0.4))
                Put(scene, down and "peck" or "stand", down and "peck" or "stand", 5, x + 9 * hop, y + 2 * hop - 6 * sin(pi * hop) + 1.5 * exp(-6 * s) * sin(s * 20), 1, 0)
            else
                local f = (e - 6.8) / 1.7
                if f < 1 then
                    bird(scene, "bird", "up", "down", x + 9 + 130 * f * (0.4 + 0.6 * f), y - 11 - 95 * f, -24 + 8 * f, 1, e * 4.8, 1)
                end
                poof(scene, "off", e - 6.8, x + 8, y, 6, 0.7)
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

-- One of the smoke animals, from its two pictures.
local function beast(scene, name, x, y, alpha, angle, size, beat)
    local one, two = name .. 1, name .. 2
    if name == "serpent" then
        -- Its coils draw up and stretch out as it goes.
        Tint(Put(scene, "beast1", name, 4, x, y - 18, alpha, angle, size, math.abs(size) * (1 + 0.32 * sin(beat * 2 * pi))),
            SMOKE[1], SMOKE[2], SMOKE[3])
        return
    end
    local f = 0.5 - 0.5 * cos(beat * 2 * pi)
    Tint(Put(scene, "beast1", one, 4, x, y, alpha * (1 - smooth((f - 0.45) / 0.3)), angle, size, math.abs(size)), SMOKE[1], SMOKE[2], SMOKE[3])
    Tint(Put(scene, "beast2", two, 4, x, y, alpha * smooth((f - 0.25) / 0.3), angle, size, math.abs(size)), SMOKE[1], SMOKE[2], SMOKE[3])
end

-- stand: where it forms.  run: how fast it goes.  beat: strides a second.
local BEASTS = {
    wolf = { stand = 500, low = 566, run = 118, back = 90, beat = 1.9, bob = 5 },
    bear = { stand = 502, low = 570, run = 92, beat = 1.5, bob = 4 },
    kodo = { stand = 504, low = 574, run = 76, beat = 1.15, bob = 1.5 },
    eagle = { stand = 488, low = 470, run = 96, beat = 1.3, bob = 6, flies = true },
    serpent = { stand = 503, low = 552, run = 72, beat = 0.7, bob = 0 },
}
local FORMED = 1.6

-- Where it is `e` seconds in: off to the right, then back across the other way.
local function trail(b, e)
    local f = max(0, e - FORMED)
    local out = 107 + b.run * f * smooth(f / 1.1)
    if out < 290 then
        return out, b.stand - (b.flies and 16 * smooth(f / 1.2) or 0), 1, f
    end
    local since = f - 183 / b.run - 0.5
    if since < 0 then return end
    local x = 285 - (b.back or b.run * 1.05) * since
    if x < -75 then return end
    return x, b.low + (b.flies and 26 * sin((x - 20) / 60) or 0), -1.08, f
end

local function bolt(name)
    local b = BEASTS[name]
    return function(scene, e)
        local x, y, way, f = trail(b, e)
        if x then
            local bounce = b.bob * math.abs(sin(f * b.beat * pi)) * min(1, f)
            beast(scene, name, x, y - bounce, 0.5 + 0.42 * smooth(e / FORMED), 0, way * (0.96 + 0.04 * smooth(e)), f * b.beat)
        end
        for index = 1, 9 do
            -- Smoke left hanging where it's been.
            local age = (e * 5 + index) % 9 / 5
            local px, py, side = trail(b, e - age)
            if px and e - age > FORMED + 0.2 then
                smoke(scene, "wake" .. index, 3, px - 34 * side - 6 * side * age, py - (name == "eagle" and 6 or 13) - 9 * age,
                    0.5 * smooth(age * 5) * (1 - smooth(age / 1.75)), index * 77 + 30 * age, 0.55 + 0.45 * age)
            end
        end
    end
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
            local b = BEASTS[scene.ending]
            local shape = smooth((fill - 0.25) / 0.75)
            beast(scene, scene.ending, 107 + 1.5 * sin(t * 0.6), b.stand + 1.2 * sin(t * 0.9), shape * (0.42 + 0.08 * sin(t * 1.4)), 0, 0.9 + 0.06 * shape, 0)
        end
        Glow(scene, "bowl", 3, BOWL[1] - 1, BOWL[2] + 3, 40, 18, (0.15 + 0.35 * fill) * left * min(1, fill * 10) * (0.85 + 0.15 * sin(t * 3.1))
            + 0.5 * fan + 0.12 * scene.stir, 1, 0.5, 0.2)
    end,
    endings = {
        wolf = bolt("wolf"), bear = bolt("bear"), kodo = bolt("kodo"), eagle = bolt("eagle"), serpent = bolt("serpent"),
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
        -- A war wolf stalks in to the light, snarls, and calls the pack.
        wolf = function(scene, e)
            local shown = smooth((e - 0.4) / 0.8) * (1 - smooth((e - 8.2) / 0.9))
            local howl = max(window(e, 3.2, 5.2, 0.3), window(e, 5.7, 7.7, 0.3))
            local stalk = smooth((e - 0.4) / 1.8)
            local snarl = window(e, 1.9, 3.1, 0.2)
            local x = 60 - 26 * (1 - stalk) + 0.7 * snarl * sin(e * 47)
            local y = 594 - 1.2 * math.abs(sin(e * 7)) * (1 - stalk)
            local breath = 1 + 0.012 * sin(e * 2.6) + 0.012 * howl
            Put(scene, "snarl", "snarl", 4, x, y, shown * (1 - smooth((howl - 0.55) / 0.35)), 1.5 * snarl, 1, breath)
            Put(scene, "howl", "howl", 4, x, y, shown * smooth(howl / 0.55), howl * sin(e * 9) * 0.5, 1, breath)
            scene.swell = 0.14 * howl
            sparks(scene, "call", e - 3.4, 14, 1, 50)
            sparks(scene, "pack", e - 5.9, 14, 1, 50)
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
        -- A war boar goes straight past, then comes round again.
        boar = function(scene, e)
            local function at(s)
                if s < 0 then return end
                if s < 2.2 then return -65 + 155 * s, 1 end
                if s > 3.6 then return 285 - 170 * (s - 3.6), -1 end
            end
            local x, way = at(e - 0.9)
            if x and x > -70 and x < 290 then
                local beat = 0.5 - 0.5 * cos(e * 2 * pi * 2.5)
                local y = 594 - 4 * math.abs(sin(e * pi * 2.5))
                Put(scene, "boar1", "boar1", 5, x, y, 1 - smooth((beat - 0.45) / 0.3), -2 * way, way, 1)
                Put(scene, "boar2", "boar2", 5, x, y, smooth((beat - 0.25) / 0.3), -2 * way, way, 1)
                scene.gust = way * 3.2 * exp(-((x - 130 * way - (way < 0 and 210 or 0)) / 45) ^ 2)
            end
            for index = 1, 12 do
                local age = (e * 9 + index) % 12 / 12
                local px, side = at(e - 0.9 - age)
                if px then dust(scene, "dust" .. index, px - 44 * side, age) end
            end
            sparks(scene, "brush", e - 2, 14, 0.8, 60)
            sparks(scene, "again", e - 5.5, 14, 0.8, 60)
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
local HERBS = { "bone", "shroom", "lizard", "herbs" }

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
        -- That one wasn't an ingredient.
        frog = function(scene, e)
            local hops = { { 0.9, 0.75, 50, 574, 90, 591, 62 }, { 2.9, 0.55, 90, 591, 130, 592, 34 },
                { 4.3, 0.55, 130, 592, 168, 591, 36 }, { 5.7, 0.7, 168, 591, 245, 588, 40 } }
            splash(scene, "out", e - 0.9, 9, scene.r or 1, scene.g or 1, scene.b or 1)
            local x, y, air, since
            for _, hop in ipairs(hops) do
                local s = e - hop[1]
                if s >= 0 then
                    local f = min(1, s / hop[2])
                    x, y = hop[3] + (hop[5] - hop[3]) * f, hop[4] + (hop[6] - hop[4]) * f - hop[7] * 4 * f * (1 - f)
                    air, since = f < 1 and f, s - hop[2]
                end
            end
            if not x or x > 240 then return end
            local low = e < 1.2 and RIM or nil
            if air then
                Put(scene, "leap", "leap", 5, x, y, 1, -34 + 68 * air, 1, 1, low)
            else
                local squash = 1 - 0.22 * exp(-7 * since) * cos(since * 16) + 0.02 * sin(e * 7)
                Put(scene, "frog", "frog", 5, x, y, 1, 0, 2 - squash, squash)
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
