local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life
local Scene = Life.Scene

-- The Stable, Castle, Cog and Zephyr scenes.  SkinScenes.lua explains how they work.

local sin, cos, exp, floor, pi, min, max, abs = math.sin, math.cos, math.exp, math.floor, math.pi, math.min, math.max, math.abs
local smooth, scatter = Life.Smooth, Life.Scatter
local Put, Glow, Tint = Scene.Put, Scene.Glow, Scene.Tint
local window, bird = Scene.Window, Scene.Bird

-- Seconds since the last frame, for what speeds up and slows down.
local function passed(scene, t)
    local since = max(0, min(0.1, t - (scene.before or t)))
    scene.before = t
    return since
end

local function puff(scene, id, level, x, y, alpha, angle, size, shade)
    Tint(Put(scene, id, "puff", level, x, y, alpha, angle, size), shade[1], shade[2], shade[3])
end

---------------------------------------------------------------- Stable

local WHEEL = { 51.5, 533 }
local RIM = 55                        -- the wheel's radius
local MOUSE = 1.7
local NAIL = { 189.2, 458.6 }

-- Bits of straw thrown up from x, y, `s` seconds ago.
local function chaff(scene, id, s, x, y, count, reach)
    if s < 0 or s > 1.6 then return end
    for index = 1, count do
        local luck, other = scatter(index, 91), scatter(index, 92)
        local px = x + (luck - 0.5) * (12 + 110 * reach * s)
        local py = y - (60 + 90 * other) * reach * s + 105 * s * s
        Put(scene, id .. index, "straw" .. (index % 2 + 1), 6, px, py, smooth(s * 12) * smooth((1.4 - s) / 0.5),
            360 * luck + 300 * (other - 0.5) * s, 1.1 + 0.4 * other)
    end
end

-- Two pictures of the same animal, a quick change apart.
local function swap(scene, id, one, two, level, x, y, alpha, angle, size, mix, low)
    Put(scene, id .. 1, one, level, x, y, alpha * (1 - smooth((mix - 0.5) / 0.3)), angle, size, abs(size), low)
    Put(scene, id .. 2, two, level, x, y, alpha * smooth((mix - 0.2) / 0.3), angle, size, abs(size), low)
end

-- A mouse on the rim, `a` degrees round from the top.
local function onrim(scene, a, way, beat)
    local c, s = cos(a * pi / 180), sin(a * pi / 180)
    swap(scene, "rider", "mouse1", "mouse2", -3, WHEEL[1] + (RIM + 1) * s, WHEEL[2] - (RIM + 1) * c, 1, a, way, 0.5 - 0.5 * cos(beat * 2 * pi))
end

Scene.Themes.stable = {
    draw = function(scene, t, fill, e, left)
        local since = passed(scene, t)
        local speed = 10 + (300 * fill ^ 1.6 * left + 130 * exp(-1.3 * scene.since) + 25 * scene.stir) * (scene.rate or 1)
        scene.turned = ((scene.turned or 0) + speed * since) % 360
        scene.rate = nil
        -- A cart wheel that isn't quite true rattles as it gets going.
        local shake = 0.5 * fill ^ 2 * left
        local x, y = WHEEL[1] + shake * sin(t * 31), WHEEL[2] + shake * sin(t * 37 + 1)
        Put(scene, "back", "back", -5, WHEEL[1], WHEEL[2], 1)
        Put(scene, "wheel", "wheel", -4, x, y, 1, -scene.turned)
        Put(scene, "front", "front", -2, 7, 456, 1)
        -- Straw off the bottom of it, more the faster it goes.
        for index = 1, 12 do
            local much = smooth(fill * 14 - index - 0.5) * left
            if much > 0 then
                local at = t * 0.85 + scatter(index, 93)
                local round = floor(at)
                at = at - round
                local luck, other = scatter(round, index), scatter(index, round + 7)
                Put(scene, "chaff" .. index, "straw" .. (index % 2 + 1), 4, 84 + (24 + 80 * luck) * at * (0.5 + 0.5 * fill),
                    578 - (90 + 110 * other) * fill * at + 125 * fill * at * at, much * smooth(at * 9) * smooth((1 - at) * 4), 360 * luck + 420 * at, 1.1 + 0.5 * other)
            end
        end
        chaff(scene, "kick", scene.since, 92, 574, 9, 0.7)
    end,
    endings = {
        -- A hen had been sitting in there.
        hen = function(scene, e)
            local x, y = 124, 584
            for index = 0, 1 do
                Put(scene, "nest" .. index, "tuft", 6, x - 9 + 18 * index, y - 3 + 1.5 * sin(e * 40 + index * 2) * window(e, 0.3, 1.2, 0.3, 0.05),
                    smooth(e * 5) * smooth((1.5 - e) / 0.3), 12 * index)
            end
            chaff(scene, "burst", e - 1.15, x, y - 8, 18, 1.1)
            local f = e - 1.1
            if f < 0 then return end
            if f < 2.9 then
                -- Up in a panic, and down in a flutter.
                local up = f < 0.8 and 92 * sin(f / 0.8 * pi / 2) or 92 * (1 - smooth((f - 0.8) / 2.1))
                local px = x - 26 * smooth(f / 2.7) + 9 * sin(f * 3.3)
                swap(scene, "hen", "henup", "hendown", 5, px, y + 12 * (1 - smooth(f * 3)) - up, 1, -14 * exp(-f) + 6 * sin(f * 5), -1.2,
                    0.5 - 0.5 * cos(f * 2 * pi * (f < 0.8 and 6 or 4.4)), y + 1)
                return
            end
            f = f - 2.9
            -- She collects herself, has a peck, and struts off.
            local go = max(0, f - 2)
            local px = x - 26 + 9 * sin(2.9 * 3.3) * (1 - smooth(f * 2)) + 62 * go * smooth(go * 2)
            local way = f > 1.7 and 1.2 or -1.2
            local peck = way * 24 * window(f, 0.7, 1.1, 0.13) + way * 24 * window(f, 1.15, 1.5, 0.13)
            Put(scene, "stand", "hen", 5, px, y - 3 * abs(sin(go * 9)), 1, peck + 5 * sin(go * 9) * min(1, go), way, 1.2)
            scene.rate = 0.4
        end,
        -- A cat was asleep in the straw, and goes back to it.
        cat = function(scene, e, t)
            local up = smooth((e - 0.6) / 0.8)
            if up <= 0 then return end
            local x, y, gone = 128, 587, smooth((9.6 - e) / 0.7)
            local stretch, sleep = smooth((e - 3.4) / 0.25), smooth((e - 6) / 0.3)
            local arch = 0.03 * sin(max(0, min(1, (e - 3.6) / 2.2)) * pi)
            local low = 584
            -- Its head turns to see who did that: a small tip each way.
            Put(scene, "awake", "awake", 5, x, y + 42 * (1 - up), gone * (1 - stretch), 1.5 * sin(max(0, e - 1.6) * 2.4), 1.08, 1.08, low)
            Put(scene, "stretch", "stretch", 5, x, y, stretch * (1 - smooth((e - 6.2) / 0.3)) * gone, 0, 1.08 + arch, 1.08 - arch, low)
            local breath = 0.02 * sin(t * 2)
            Put(scene, "asleep", "asleep", 5, x, y, sleep * gone, 0, 1.08 - breath * 0.4, 1.08 + breath, low)
            for index = -1, 1 do
                Put(scene, "nest" .. index, "tuft", 6, x + 19 * index, 584 + abs(index), up * gone, 14 * index, 1.05)
            end
            chaff(scene, "rustle", e - 0.7, x, 578, 10, 0.6)
            scene.rate = 1 - 0.85 * smooth((e - 1.2) / 1.5)
        end,
        -- A mouse thinks it's an exercise wheel.
        mouse = function(scene, e)
            local on, slip = 1.9, 5.9
            local beat = e * 5
            if e > 0.4 and e < on then
                local f = (e - 0.4) / (on - 0.4)
                swap(scene, "mouse", "mouse1", "mouse2", 5, 222 - 116 * f, 582 - 15 * smooth((f - 0.8) / 0.2), 1, 0, -MOUSE, 0.5 - 0.5 * cos(beat * 2 * pi))
            elseif e >= on and e < on + 0.9 then
                onrim(scene, 122 - 106 * smooth((e - on) / 0.9), -MOUSE, beat)
            elseif e >= on + 0.9 and e < slip then
                -- Faster and faster, until its feet can't keep up.
                local f = (e - on - 0.9) / (slip - on - 0.9)
                onrim(scene, 16 + 7 * sin(e * 2.3) * (1 - f) - 14 * f ^ 4, MOUSE, beat + 6 * f * f)
                scene.rate = 0.8 + 0.8 * f
            end
            local f = e - slip
            if f < 0 then return end
            scene.rate = 1.6 - 1.2 * smooth(f / 2)
            -- Round it goes, then off.
            local round = 2 - 600 * f
            if round > -590 then onrim(scene, round, MOUSE, 0.1) return end
            f = f - 592 / 600
            local g = f / 0.8
            if g < 1 then
                Put(scene, "flung", "mouse1", 5, 98 + 34 * g, 562 + 16 * g - 200 * g * (1 - g), 1, 500 * g, MOUSE)
                return
            end
            f = f - 0.8
            chaff(scene, "land", f, 132, 582, 12, 0.7)
            if f > 0.9 then
                swap(scene, "mouse", "mouse1", "mouse2", 5, 132 + 100 * (f - 0.9), 584, smooth((f - 0.9) * 8), 0, MOUSE, 0.5 - 0.5 * cos(beat * 2.4 * pi))
            end
        end,
        -- A horse has noticed the hay.
        horse = function(scene, e)
            local inside = window(e, 0.4, 9.6, 1.6, 1.5)
            if inside <= 0 then return end
            local down = window(e, 2.2, 3.9, 0.7, 0.6)
            local bite = smooth((e - 3.05) / 0.15)
            local chew = smooth((e - 4) / 0.4)
            local angle = 15 - 16 * down + 1.2 * sin(e * 1.7) + 1.6 * chew * sin(e * 11) * smooth((7.9 - e) / 0.4)
            local x, y = 221 + 130 * (1 - inside), 517 + 0.8 * chew * sin(e * 11 + 1)
            Put(scene, "horse", "horse", 5, x, y, 1 - bite, angle)
            Put(scene, "chew", "chew", 5, x, y, smooth((e - 2.95) / 0.15), angle)
            chaff(scene, "bite", e - 3, 124, 578, 7, 0.45)
            for index = 1, 5 do
                -- It isn't a tidy eater.
                local f = e - 4.2 - 0.6 * index
                if f > 0 and f < 1 then
                    Put(scene, "crumb" .. index, "straw" .. (index % 2 + 1), 6, 130 + 7 * sin(index * 5) - 3 * f, 555 + 32 * f * f, smooth(f * 8) * smooth((1 - f) * 5), 200 * f + 70 * index, 0.8)
                end
            end
            scene.rate = 0.35
        end,
        -- All that rattling shakes the horseshoe off its nail.
        shoe = function(scene, e)
            local there = smooth(e / 0.25) * smooth((9.8 - e) / 0.6)
            Put(scene, "wall", "wall", 1, 184.5, 472, there, 0, 1, 0.92)
            Put(scene, "corner", "wall", 1, 196.5, 494, there, 0, 0.42, 0.3)
            local drop, hit, land = 2.6, 2.95, 3.75
            local angle = -7 + 26 * sin(e * 8.5) * smooth(e / 2.2) * smooth(e / 0.6)
            if e < drop then
                Put(scene, "shoe", "shoe", 3, NAIL[1], NAIL[2] - 3, smooth(e / 0.25), angle)
            elseif e < hit then
                local f = (e - drop) / (hit - drop)
                Put(scene, "shoe", "shoe", 3, NAIL[1] - 6 * f, NAIL[2] - 3 + 24 * f * f, 1, -7 - 20 * f)
            else
                -- Clang, off the lantern, and into the straw.
                local f = min(1, (e - hit) / (land - hit))
                Put(scene, "shoe", "shoe", 5, NAIL[1] - 6 - 58 * f, NAIL[2] + 21 + 73 * f - 150 * f * (1 - f), there, -27 - 310 * f + 7 * exp(-3 * max(0, e - land)) * sin((e - land) * 20) * smooth((e - land) * 9))
                Glow(scene, "clang", 6, 180, 503, 60, 44, exp(-5 * (e - hit)), 1, 0.8, 0.4)
            end
            Put(scene, "nail", "nail", 4, NAIL[1], NAIL[2], there)
            chaff(scene, "land", e - land, 126, 572, 14, 0.7)
            -- Lucky, that.
            for index = 1, 7 do
                local s = (e - 4.3 - 0.5 * index) / 0.65
                if s > 0 and s < 1 then
                    Glow(scene, "luck" .. index, 6, 104 + 42 * scatter(index, 94), 550 + 32 * scatter(index, 95), 15 * sin(pi * s), 15 * sin(pi * s), sin(pi * s), 1, 0.85, 0.45)
                end
            end
        end,
    },
}

---------------------------------------------------------------- Castle

local SLOT = { 111.5, 574.4 }         -- where the blade goes into the stone
local LONG = 96                       -- the sword, end to end
local DEEP, PROUD = 44, 14            -- how much of it is in the stone, to start with and once loose
local STONE = { 0.55, 0.52, 0.45 }

-- The sword with its point `deep` units down in the stone.
local function sword(scene, deep, angle, x)
    Put(scene, "sword", "sword", 1, SLOT[1] + (x or 0), SLOT[2] + deep, 1, angle, 1, 1, deep > 0 and SLOT[2] or nil, scene.keep)
end

-- Grit from the slot, `s` seconds after it was disturbed.
local function grit(scene, id, s, count, reach)
    if s < 0 or s > 1.2 then return end
    for index = 1, count do
        local luck, other = scatter(index, 101), scatter(index, 102)
        puff(scene, id .. index, 3, SLOT[1] + (luck - 0.5) * (12 + 90 * reach * s), SLOT[2] - (30 + 50 * other) * reach * s + 60 * s * s,
            0.7 * smooth(s * 14) * (1 - smooth(s / 1.2)), 200 * luck, 0.1 + 0.22 * reach * other + 0.25 * s, STONE)
    end
end

Scene.Themes.castle = {
    rest = function(scene) sword(scene, DEEP) end,
    draw = function(scene, t, fill, e, left)
        local loose = DEEP - (DEEP - PROUD) * fill * left
        -- It works itself free a little at a time, and a click gives it a good tug.
        local tug = exp(-2.6 * scene.since) * sin(scene.since * 24)
        local fit = t % 3.7
        local work = (0.5 + 1.1 * fill) * exp(-2.8 * fit) * sin(fit * 21) * left
        local light = smooth(fill * 1.2) * left
        Glow(scene, "slot", 0, SLOT[1], SLOT[2] - 2, 56 + 20 * light, 20 + 8 * light, 0.65 * light * (0.88 + 0.12 * sin(t * 2.1)) + 0.15 * scene.stir, 1, 0.82, 0.45)
        grit(scene, "tug", scene.since, 7, 0.6)
        if e == 0 then grit(scene, "work", fit, 4, 0.25 + 0.25 * fill) end
        if not scene.away then
            Glow(scene, "aura", -1, SLOT[1], SLOT[2] - 34, 74, 120, 0.3 * light, 1, 0.8, 0.45)
            sword(scene, loose - 3 * exp(-3 * scene.since) * sin(min(pi, scene.since * 9)), 2.4 * tug + work + (scene.shiver or 0))
            -- Light runs up the blade now and then.
            local run = (t % 6.1) / 0.8
            if run < 1 then
                Glow(scene, "gleam", 3, SLOT[1], SLOT[2] - (LONG - loose) * run, 20, 20, sin(pi * run) * (0.35 + 0.5 * fill), 1, 0.95, 0.8)
            end
        end
        scene.away, scene.shiver = nil, nil
    end,
    endings = {
        -- Free at last, it shows off, then goes back where it was.
        free = function(scene, e)
            scene.away = true
            local up = smooth((e - 0.9) / 1.4)
            local back = max(0, min(1, (e - 7.7) / 0.32)) ^ 2
            local lift = (62 + 2.5 * sin(e * 2)) * up
            local deep = (PROUD + (DEEP - PROUD) * (1 - smooth(e / 0.9))) * (1 - up) - lift
            deep = deep + (DEEP - deep) * back
            -- Turned about its middle: one lazy spin each way.
            local angle = 360 * smooth((e - 3) / 1.3) + 360 * smooth((e - 5.2) / 1)
            local a = angle * pi / 180
            local jolt = e > 8.02 and 4 * exp(-4 * (e - 8.02)) * sin((e - 8.02) * 30) or 0
            sword(scene, deep + LONG / 2 * (cos(a) - 1), angle + jolt, -LONG / 2 * sin(a))
            local fade = up * (1 - smooth((e - 7.5) / 0.4))
            local y = SLOT[2] + deep - LONG / 2
            Glow(scene, "glory", -2, SLOT[1], y, 170, 170, 0.6 * fade, 1, 0.8, 0.4)
            for index = 1, 10 do
                local age = (e * 0.5 + scatter(index, 103)) % 1
                Glow(scene, "spark" .. index, 4, SLOT[1] + 74 * (scatter(index, 104) - 0.5), y + 45 - 95 * age, 7, 7, fade * sin(pi * age), 1, 0.9, 0.6)
            end
            grit(scene, "out", e - 1.2, 12, 1)
            grit(scene, "in", e - 8.02, 14, 1.1)
            Glow(scene, "thud", 4, SLOT[1], SLOT[2], 120, 46, e > 8.02 and 0.9 * exp(-4 * (e - 8.02)) or 0, 1, 0.85, 0.55)
        end,
        -- Whoever left it there comes to pay their respects.
        ghost = function(scene, e, t)
            local here = window(e, 0.6, 8.9, 1.4, 1.6)
            if here <= 0 then return end
            local salute = window(e, 3.1, 6.3, 0.35)
            local x, y = 51, 592 - 10 * smooth((e - 0.6) / 2) - 14 * smooth((e - 7.2) / 1.8) + 1.6 * sin(t * 1.6)
            local alpha = here * (0.8 + 0.08 * sin(t * 2.7))
            Glow(scene, "pall", 3, x, y - 48, 100, 150, 0.42 * here, 0.35, 0.55, 0.9)
            Put(scene, "ghost", "ghost", 4, x, y, alpha * (1 - salute))
            Put(scene, "salute", "salute", 4, x, y, alpha * salute)
            Glow(scene, "answer", 2, SLOT[1], SLOT[2] - 40, 60, 130, 0.75 * window(e, 3.6, 7.4, 0.7), 0.45, 0.65, 1)
            for index = 1, 8 do
                local age = (e * 0.35 + scatter(index, 105)) % 1
                Glow(scene, "wisp" .. index, 5, x + 70 * (scatter(index, 106) - 0.5) + 5 * sin(e * 2 + index), y - 110 * age, 7, 7, here * sin(pi * age) * 0.8, 0.6, 0.8, 1)
            end
        end,
        -- A gryphon on its rounds.
        gryphon = function(scene, e)
            local f = (e - 0.7) / 3.3
            if f > 0 and f < 1 then
                local x = -65 + 340 * f
                bird(scene, "near", "gryphon", "down", x, 476 - 26 * f + 16 * sin(f * 5), -7 + 6 * sin(f * 5 + 1), 1.15, e * 1.7, 1)
                scene.shiver = 3.5 * exp(-((x - 130) / 45) ^ 2) * sin(e * 19)
            end
            f = (e - 4.9) / 3.6
            if f > 0 and f < 1 then
                bird(scene, "far", "gryphon", "down", 240 - 275 * f, 430 - 22 * sin(pi * f), 3, -0.6, e * 2, 0.85)
            end
            -- One feather left behind would be a clue; dust off the stones will do.
            for index = 1, 7 do
                local s = e - 1.6 - 0.12 * index
                if s > 0 and s < 1.6 then
                    puff(scene, "swirl" .. index, 5, 30 + 22 * index + 34 * s, 592 - 13 * s, 0.35 * smooth(s * 5) * (1 - s / 1.6), 90 * s, 0.35 + 0.4 * s, STONE)
                end
            end
        end,
        -- Three enchants, one after another: fire, frost, then the Crusader's.
        enchant = function(scene, e, t)
            local fire, frost, holy = window(e, 0.5, 3.5, 0.7, 0.5), window(e, 3.3, 6.2, 0.7, 0.5), window(e, 6, 8.9, 0.6, 0.9)
            local x, foot, long = SLOT[1], SLOT[2], 54      -- the blade showing, stone to crossguard
            local middle = foot - long / 2
            if fire > 0 then
                local flick = 0.88 + 0.08 * sin(t * 13) + 0.04 * sin(t * 31)
                Glow(scene, "heat", 0, x, middle - 4, 90, 120, 0.6 * fire * flick, 1, 0.4, 0.1)
                Glow(scene, "ember", 2, x, middle, 20, 74, 0.7 * fire * flick, 1, 0.45, 0.12)
                for index = 1, 34 do
                    local at = t * 1.5 + scatter(index, 107)
                    local round = floor(at)
                    at = at - round
                    local luck, other = scatter(round, index), scatter(index, round + 5)
                    local lick = Put(scene, "lick" .. index, "puff", index % 3 == 0 and 0 or 3, x + 9 * (luck - 0.5) + 3.5 * sin(t * 6 + index) * at,
                        foot - 2 - long * other - 24 * at, 0.75 * fire * smooth(at * 6) * (1 - at), 24 * (luck - 0.5), 0.36 * (1 - 0.65 * at), 0.75 * (1 - 0.35 * at))
                    if lick then lick:SetBlendMode("ADD") end
                    Tint(lick, 1, 0.62 - 0.42 * at, 0.16 - 0.12 * at)
                end
                for index = 1, 9 do
                    local at = (t * 0.6 + scatter(index, 108)) % 1
                    Glow(scene, "cinder" .. index, 4, x + 34 * (scatter(index, 109) - 0.5) + 5 * sin(t * 3 + index), foot - 20 - 95 * at, 5, 5, fire * sin(pi * at), 1, 0.6, 0.2)
                end
            end
            if frost > 0 then
                Glow(scene, "chill", 0, x, middle, 92, 124, 0.65 * frost * (0.92 + 0.08 * sin(t * 2.3)), 0.3, 0.6, 1)
                Glow(scene, "rime", 2, x, middle, 20, 78, 0.95 * frost, 0.5, 0.8, 1)
                for index = 1, 14 do
                    -- Cold air runs down the blade and out over the stone.
                    local at = (t * 0.42 + index / 14) % 1
                    local side = index % 2 == 0 and 1 or -1
                    local out = max(0, at - 0.45) / 0.55
                    puff(scene, "cold" .. index, 3, x + side * (3 + 44 * out), foot - long * (1 - smooth(at / 0.5)) + 14 * out * out, 0.36 * frost * sin(pi * at),
                        50 * index + 40 * t * side, 0.28 + 0.6 * at, { 0.7, 0.88, 1 })
                end
                for index = 1, 10 do
                    local at = t * 0.9 + scatter(index, 110)
                    local round = floor(at)
                    local shine = sin(pi * (at - round))
                    Glow(scene, "ice" .. index, 4, x + 15 * (scatter(round, index) - 0.5), foot - 4 - (long - 4) * scatter(index, round + 3), 11 * shine, 11 * shine, frost * shine, 0.8, 0.95, 1)
                end
            end
            if holy > 0 then
                local beat = 0.8 + 0.2 * sin(e * 4.5)
                Glow(scene, "grace", 0, x, middle - 6, 110, 150, 0.6 * holy * beat, 1, 0.93, 0.72)
                Glow(scene, "white", 2, x, middle, 19, 82, holy * beat, 1, 0.98, 0.9)
                for index = 0, 2 do
                    -- Light runs up from the stone.
                    local at = (e * 0.9 + index / 3) % 1
                    Glow(scene, "surge" .. index, 3, x, foot - 80 * at, 26, 34, holy * sin(pi * at), 1, 0.95, 0.78)
                end
                for index = 1, 14 do
                    local at = (e * 0.45 + scatter(index, 113)) % 1
                    Glow(scene, "mote" .. index, 4, x + 66 * (scatter(index, 114) - 0.5), foot - 110 * at, 7, 7, holy * sin(pi * at), 1, 0.95, 0.75)
                end
            end
            for index, at in ipairs({ 0.6, 3.4, 6.1 }) do
                -- Each one takes with a flash and a shiver.
                local s = e - at
                if s > 0 and s < 1.5 then
                    local shade = ({ { 1, 0.6, 0.25 }, { 0.6, 0.85, 1 }, { 1, 0.97, 0.85 } })[index]
                    Glow(scene, "take", 5, x, middle, 60 + 90 * s, 90 + 80 * s, exp(-4.5 * s) * smooth(s * 12), shade[1], shade[2], shade[3])
                    scene.shiver = 2.6 * exp(-4 * s) * sin(s * 28)
                end
            end
        end,
        -- They don't make them like they used to.
        snap = function(scene, e)
            local crack, mend = 1.7, 6
            if e < crack then
                scene.shiver = 5 * smooth(e / crack) * sin(e * 22)
                return
            end
            if e > mend + 0.35 then
                Glow(scene, "mended", 4, SLOT[1], 541, 110, 90, exp(-2.4 * (e - mend - 0.35)), 0.6, 0.8, 1)
                return
            end
            scene.away = true
            Put(scene, "stump", "stump", 1, SLOT[1], SLOT[2] + PROUD, 1, 2 * exp(-3 * (e - crack)) * sin((e - crack) * 30), 1, 1, SLOT[2])
            local home = SLOT[2] + PROUD - LONG + 29
            local f = min(1, (e - crack) / 1.15)
            local back = smooth((e - mend + 1.2) / 1.2)
            local x = SLOT[1] - 52 * f
            local y = home + (590 - home) * f - 230 * f * (1 - f)
            local angle = -450 * f + (f == 1 and 9 * exp(-4 * (e - crack - 1.15)) * sin((e - crack - 1.15) * 22) or 0)
            -- It pulls itself together.
            x, y, angle = x + (SLOT[1] - x) * back, y + (home - y) * back - 24 * sin(pi * back), angle + (-360 - angle) * back
            Put(scene, "hilt", "hilt", 3, x, y, 1, angle)
            Glow(scene, "magic", 2, x, y, 90, 90, 0.8 * window(e, mend - 1.6, mend + 0.6, 0.5, 0.25), 0.5, 0.7, 1)
            Glow(scene, "crack", 5, SLOT[1], 541, 100, 80, exp(-6 * (e - crack)), 1, 0.9, 0.65)
            for index = 1, 9 do
                local s = (e - crack) / 0.8
                if s < 1 then
                    local a = 2 * pi * index / 9
                    Glow(scene, "chip" .. index, 5, SLOT[1] + 48 * s * cos(a), 541 + 40 * s * sin(a) + 26 * s * s, 6, 6, 1 - s, 1, 0.85, 0.5)
                end
            end
        end,
    },
}

---------------------------------------------------------------- Cog

local GAUGE = { 176.1, 534 }
local VALVE = { 176, 519 }            -- where the steam gets out
local SMALL = { 70.9, 582.7 }         -- the third gear, which can come loose
local STEAM = { 0.86, 0.84, 0.8 }
local PAPERS = { { 0.95, 0.75, 0.25 }, { 0.8, 0.28, 0.2 }, { 0.3, 0.65, 0.75 }, { 0.92, 0.88, 0.78 }, { 0.5, 0.7, 0.35 } }

local function hen(scene, id, x, y, size, beat, alpha, angle)
    swap(scene, id, "hen1", "hen2", 5, x, y - 3 * abs(sin(beat * 2 * pi)), alpha or 1, angle or 0, size, 0.5 - 0.5 * cos(beat * 2 * pi))
end

Scene.Themes.cog = {
    draw = function(scene, t, fill, e, left)
        local since = passed(scene, t)
        -- The gears turn by themselves; this is how much further they've been driven.
        scene.wound = (scene.wound or 0) + since * ((5 * fill ^ 1.4 * left + 5 * exp(-1.8 * scene.since)) * (scene.rate or 1) + (scene.reverse or 0))
        local shiver = (sin(t * 17) + sin(t * 29.3)) * (0.004 + 0.022 * fill ^ 2 * left)
        scene.pressure = 0.06 + 0.86 * fill * left * (scene.vent or 1) + shiver + 0.14 * exp(-2.2 * scene.since) * smooth(scene.since * 8)
        local hot = smooth((fill - 0.55) / 0.45) * left * (scene.vent or 1)
        Glow(scene, "hot", 4, GAUGE[1], GAUGE[2], 66, 66, hot * (0.4 + 0.2 * sin(t * 7)), 1, 0.35, 0.12)
        -- It leaks more the more there is.
        local leak = (0.12 + 0.6 * fill) * left * (scene.vent or 1)
        for index = 1, 6 do
            local at = (t * 0.42 + index / 6) % 1
            puff(scene, "leak" .. index, 5, VALVE[1] + (index % 2 == 0 and 5 or -5) * at * 3 + 3 * sin(t + index), VALVE[2] - (26 + 44 * fill) * at,
                leak * smooth(at * 6) * (1 - at) ^ 1.3, 60 * index + 80 * at, 0.4 + 0.9 * at, STEAM)
        end
        local s = scene.since
        for index = 1, 5 do
            if s < 1.1 then
                puff(scene, "toot" .. index, 5, VALVE[1] + (index - 3) * 13 * s, VALVE[2] - (34 + 9 * index) * (1 - exp(-3 * s)), 0.6 * smooth(s * 12) * (1 - s / 1.1), 70 * index, 0.3 + 0.6 * s, STEAM)
            end
        end
        scene.rate, scene.reverse, scene.vent = nil, nil, nil
        scene.lost, scene.gone = scene.gone, nil
    end,
    endings = {
        -- Off goes the valve.
        steam = function(scene, e, t)
            local blow = window(e, 1.1, 5.4, 0.18, 1.4)
            scene.vent = 1 - smooth((e - 1.1) / 3.8)
            scene.rate = 1.4 * scene.vent
            if blow > 0 then
                for index = 0, 1 do
                    local flick = 0.9 + 0.1 * sin(t * 43 + index * 2)
                    Tint(Put(scene, "jet" .. index, "jet", 5, VALVE[1] + 0.8 * sin(t * 61), VALVE[2] + 1, blow * (index == 0 and 0.85 or 0.5) * flick,
                        -5 + 3 * sin(t * 5 + index * 3), (index == 0 and 0.95 or -1.15) * (0.4 + 0.6 * blow), (0.92 + 0.08 * sin(t * 27)) * (0.4 + 0.6 * blow)), STEAM[1], STEAM[2], STEAM[3])
                end
            end
            -- It rolls out across the ceiling and thins away.
            for index = 1, 22 do
                local s = e - 1.25 - 0.17 * index
                if s > 0 and s < 4.2 then
                    local luck, other = scatter(index, 111), scatter(index, 112)
                    local x = VALVE[1] - 6 - (30 + 130 * luck) * (1 - exp(-0.9 * s))
                    local y = VALVE[2] - 66 - 24 * other * smooth(s) + 5 * sin(s + index)
                    puff(scene, "cloud" .. index, 5, x, y, 0.5 * smooth(s * 2.5) * (1 - smooth(s / 4.2)), 360 * luck + 22 * s, 0.9 + 0.32 * s, STEAM)
                end
            end
        end,
        -- Somebody wound this one up as well.
        chicken = function(scene, e)
            local stop, go = 3.4, 6.7
            local x, beat, angle = 0, 0, 0
            if e < 0.5 then return end
            if e < stop then
                -- It runs down as it goes.
                local f = (e - 0.5) / (stop - 0.5)
                local g = 1 - (1 - f) ^ 2
                x, beat = -30 + 146 * g, 8 * g
            elseif e < go then
                x, beat = 116, 8
                angle = 13 * smooth((e - stop) / 0.4) * smooth((go - e) / 0.2) + 1.2 * sin(e * 45) * smooth((e - go + 1.5) / 1.4)
            else
                local f = e - go
                x, beat = 116 + 150 * f * smooth(f * 4), 8 + 5 * f
            end
            hen(scene, "hen", x, 595, 1.1, beat, 1, angle)
            for index = 1, 6 do
                local s = e - go - 0.05 * index
                if s > 0 and s < 1.2 then
                    puff(scene, "poof" .. index, 6, 100 - 9 * index * s, 590 - 26 * s * scatter(index, 113), 0.6 * (1 - s / 1.2), 70 * index, 0.35 + 0.7 * s, STEAM)
                end
            end
        end,
        -- The little gear makes a run for it.
        runaway = function(scene, e, t)
            local from, turn, back, home = 1, 3.9, 7.3, 8.2
            if e < from or e >= home then
                scene.rate = 1
                return
            end
            scene.gone = 3
            scene.rate = 0.4
            local ground, x, y = 587, 0, 0
            if e < turn then
                local f = e - from
                x = SMALL[1] + (194 - SMALL[1]) * min(1, f / 2.3)
                -- Out with a leap, then smaller and smaller hops.
                local hop = f < 0.9 and 46 * sin(pi * f / 0.9) or f < 1.5 and 20 * sin(pi * (f - 0.9) / 0.6) or f < 1.9 and 8 * sin(pi * (f - 1.5) / 0.4) or 0
                y = ground - hop - (ground - SMALL[2]) * (1 - min(1, f / 0.9))
                Glow(scene, "clink", 6, 204, ground, 46, 46, f > 2.3 and exp(-6 * (f - 2.3)) or 0, 1, 0.8, 0.45)
            elseif e < back then
                x, y = 194 - (194 - 104) * smooth((e - turn) / (back - turn)), ground
            else
                local f = (e - back) / (home - back)
                x, y = 104 + (SMALL[1] - 104) * f, ground + (SMALL[2] - ground) * f - 34 * sin(pi * f)
            end
            Put(scene, "loose", "wheel", 5, x, y, 1, (t + (scene.wound or 0)) * 21 + (x - SMALL[1]) / 12 * 180 / pi)
            for index = 1, 8 do
                local s = e - from - 0.03 * index
                if s < 0.6 and s > 0 then
                    local a = pi * index / 9
                    Glow(scene, "fly" .. index, 6, SMALL[1] + 60 * s * cos(a), SMALL[2] - 60 * s * sin(a) + 60 * s * s, 6, 6, 1 - s / 0.6, 1, 0.75, 0.3)
                end
            end
        end,
        -- It was a party popper all along.
        confetti = function(scene, e)
            scene.vent = 1 - smooth((e - 1) / 0.5)
            Glow(scene, "pop", 6, VALVE[1], VALVE[2], 120, 100, e > 1 and exp(-5 * (e - 1)) or 0, 1, 0.85, 0.5)
            for index = 1, 64 do
                local luck, other, third = scatter(index, 114), scatter(index, 115), scatter(index, 116)
                local s = e - 1 - 0.12 * third - (index > 40 and 1.5 or 0)
                if s > 0 then
                    local x = VALVE[1] - (165 * luck - 18) * (1 - exp(-2.2 * s)) + 7 * sin(s * 2.6 + index)
                    local y = VALVE[2] - (60 + 95 * other) * (1 - exp(-3 * s)) + (24 + 13 * third) * max(0, s - 0.35)
                    local colour = PAPERS[index % #PAPERS + 1]
                    -- It lands, and lies there until it's swept up.
                    local down = 597 - 5 * third
                    local still = y >= down
                    Tint(Put(scene, "bit" .. index, "paper", 6, x, min(y, down), smooth(s * 12) * smooth((9.7 - e) / 0.9),
                        still and 40 * other - 20 or 360 * luck + 210 * s * (other - 0.5), 0.85 + 0.35 * third, still and 0.45 or max(0.35, abs(cos(s * (5 + 4 * luck) + index)))),
                        colour[1], colour[2], colour[3])
                end
            end
        end,
        -- Somebody put it in reverse.
        backwards = function(scene, e)
            local wind = window(e, 0.9, 7.6, 0.5, 1.2)
            scene.rate = 1 - smooth(e / 0.8)
            scene.reverse = -9 * wind
            scene.vent = 0.5 + 0.5 * cos(e * 2.6)
            if e < 0.9 then scene.vent = 1 end
            -- Steam goes back in.
            for index = 1, 26 do
                local at = 1 - (e * 0.75 + scatter(index, 117)) % 1
                puff(scene, "suck" .. index, 6, VALVE[1] - (90 * scatter(index, 118) + 6) * at * at, VALVE[2] - 105 * at, wind * 0.5 * smooth((1 - at) * 5) * smooth(at * 6), -200 * at, 0.2 + 1.1 * at, STEAM)
            end
            if e > 1.6 then hen(scene, "hen", 235 - 47 * (e - 1.6), 595, 1.1, -1.9 * e) end
        end,
    },
}

---------------------------------------------------------------- Zephyr

local MIDDLE = { 108, 575 }
local LOOSE = { "white", "blue", "down", "white", "down", "blue", "white", "down", "blue" }
local CHIME = { 184, 498.3 }          -- where the wind chime hangs
local WISPS = { { 0.45, 0.8, 1 }, { 0.5, 1, 0.85 }, { 0.75, 0.72, 1 } }
local CLOUD, DARK = { 0.8, 0.88, 0.95 }, { 0.3, 0.35, 0.44 }

-- A streak of wind crossing from the left, `f` of the way over.
local function streak(scene, id, f, y, alpha, size, tilt)
    if f <= 0 or f >= 1 then return end
    Tint(Put(scene, id, "gust", 3, -40 + 290 * f, y + 7 * sin(f * 5 + y), alpha * sin(pi * f), tilt or 0, size, 1), 0.8, 0.92, 1)
end

Scene.Themes.zephyr = {
    draw = function(scene, t, fill, e, left)
        local since = passed(scene, t)
        local puffed = exp(-1.4 * scene.since)
        scene.phase = (scene.phase or 0) + since * (0.5 + 1.9 * fill * left + 2 * puffed)
        scene.blown = (scene.blown or 0) + since * (0.22 + 0.5 * fill * left + 0.5 * puffed)
        for index = 1, 7 do
            local at = scene.blown + index / 7 * 1.7
            local round = floor(at)
            streak(scene, "gust" .. index, at - round, 425 + 160 * scatter(round, index + 120), (0.14 + 0.5 * fill) * left * smooth(fill * 9 - index + 3) + 0.4 * puffed,
                0.65 + 0.6 * scatter(index, round), 5 * sin(round + index))
        end
        -- Feathers lift off one by one and go round, higher and faster as it blows up.
        local x0, reach, high = MIDDLE[1], 1, 0
        if scene.around then x0, reach, high = scene.around[1], scene.around[2], scene.around[3] end
        for index, name in ipairs(LOOSE) do
            local up = smooth(fill * (#LOOSE + 1) - index + 0.3) * left * (scene.calm or 1)
            if up > 0 then
                local luck = scatter(index, 121)
                local a = scene.phase * (0.8 + 0.4 * luck) + index * 2.4
                local wide = (26 + 58 * luck) * (0.65 + 0.35 * fill)
                local y = MIDDLE[2] - (18 + (30 + 95 * scatter(index, 122)) * fill) * up
                local near = 0.5 + 0.5 * sin(a)
                Put(scene, "loose" .. index, name, 4, x0 + wide * reach * cos(a), y + 9 * sin(a) + 5 * sin(scene.phase * 2.1 + index) - high,
                    up * (0.55 + 0.45 * near), 90 + 55 * cos(a) + 25 * sin(scene.phase * 1.7 + index * 3), 0.7 + 0.35 * near)
            end
        end
        scene.around, scene.calm, scene.ring = nil, nil, 0
    end,
    endings = {
        -- It gets itself in a spin.
        whirlwind = function(scene, e, t)
            local here = window(e, 0.5, 9, 0.9, 1.2)
            local x = -45 + 153 * smooth((e - 0.4) / 2.4) + 165 * smooth((e - 6.6) / 2.2) + 20 * sin(e * 1.3) * window(e, 2.2, 6.8, 1)
            scene.around = { MIDDLE[1] + (x - MIDDLE[1]) * smooth((e - 0.4) / 1.6), 1 - 0.55 * smooth(e / 2), 0 }
            scene.phase = (scene.phase or 0) + 0.02 * here
            for index = 0, 2 do
                -- Its near side, then its far side, over and over: it looks like turning.
                local at = (t * 2.2 + index / 3) % 1
                Tint(Put(scene, "whirl" .. index, "whirl", index == 1 and 3 or 5, x + 3 * sin(t * 6 + index), 597, here * 0.95 * sin(pi * at), 3 * sin(t * 3 + index),
                    (index == 1 and -1 or 1) * (0.75 + 0.5 * at), 1 + 0.05 * sin(t * 5)), 0.85, 0.94, 1)
            end
            for index = 1, 9 do
                local a = e * 6 + index * 0.7
                puff(scene, "dust" .. index, 5, x + 26 * cos(a), 595 - 5 * sin(a) - 3, here * 0.4, 90 * index + 100 * e, 0.4 + 0.12 * sin(a), CLOUD)
            end
        end,
        -- A storm rolls in.
        storm = function(scene, e, t)
            local here = window(e, 0.2, 9.3, 1.2, 1.6)
            local flash = 0
            for index, strike in ipairs({ { 2.2, 62 }, { 3.7, 146 }, { 5.3, 104 }, { 5.55, 84 } }) do
                local s = e - strike[1]
                if s > 0 and s < 0.75 then
                    -- It flickers twice before it goes.
                    local power = exp(-5 * s) * (0.65 + 0.35 * cos(s * 60)) + 0.7 * exp(-((s - 0.24) / 0.06) ^ 2)
                    flash = max(flash, power)
                    Put(scene, "bolt" .. index, "bolt" .. (index % 2 + 1), 4, strike[2], 588, min(1, 1.5 * power), 0, index > 2 and -1 or 1, 1.05)
                    Glow(scene, "strike" .. index, 5, strike[2], 588, 110, 54, power, 0.7, 0.85, 1)
                end
            end
            Glow(scene, "sky", 2, MIDDLE[1], 470, 330, 330, 0.5 * flash, 0.55, 0.72, 1)
            for index = 1, 24 do
                local luck, other = scatter(index, 123), scatter(index, 124)
                local lit = 0.55 * flash
                puff(scene, "cloud" .. index, 5, 2 + 8.6 * index + 7 * sin(t * 0.5 + index) - 60 * (1 - here), 417 + 13 * luck, 0.85 * here, 360 * other + 6 * t, 1 + 0.35 * luck,
                    { DARK[1] + lit, DARK[2] + lit, DARK[3] + lit })
            end
            scene.calm = 1 - 0.6 * here
        end,
        -- An isle drifts by, a long way from Nagrand.
        isle = function(scene, e, t)
            local f = (e - 0.4) / 8.9
            if f <= 0 or f >= 1 then return end
            -- It slows down through the middle, so there's time to look.
            local function at(when) return 108 + 175 * (0.42 * when + 0.58 * when ^ 3) end
            local f2 = 2 * f - 1
            local x, y = at(f2), 492 + 4 * sin(e * 1.3)
            local tilt = 1.6 * sin(e * 0.9)
            for index = 1, 3 do
                -- Loose rocks keep it company.
                local side = ({ -58, 52, 26 })[index]
                Put(scene, "rock" .. index, "rock" .. index, index == 3 and 2 or 4, at(f2 - 0.05 * index) + side + 3 * sin(e + index * 2),
                    ({ 522, 530, 566 })[index] + 5 * sin(e * 1.5 + index * 2.2), 0.95, 7 * sin(e * 0.8 + index * 1.7), ({ 0.9, 0.75, 0.55 })[index])
            end
            Put(scene, "isle", "isle", 3, x, y, 1, tilt, 1)
            for index = 1, 26 do
                -- The stream runs over the edge and the wind takes it.
                local s = (t * 0.55 + index / 26) % 1
                local down = 74 * s * (0.45 + 0.55 * s)
                local back = 30 * s ^ 2.2 + 3 * s * sin(t * 3 + s * 6)
                local wx, wy = x - 43 - back, y - 9 + down
                Glow(scene, "water" .. index, 4, wx, wy, 5 + 9 * s, 12 + 10 * s, 0.75 * (1 - s) * smooth(s * 12), 0.65, 0.85, 1)
                if index % 3 == 0 then
                    puff(scene, "spray" .. index, 4, wx - 4 * s, wy, 0.3 * sin(pi * s), 90 * index + 40 * t, 0.25 + 0.6 * s, CLOUD)
                end
            end
            for index = 1, 6 do
                -- Cloud gathers underneath it.
                puff(scene, "under" .. index, 2, at(f2 - 0.12) - 50 + 20 * index, 566 + 8 * sin(index * 2.1), 0.28 * sin(pi * f), 70 * index + 8 * t, 1 + 0.4 * scatter(index, 129), CLOUD)
            end
            scene.calm = 1 - 0.55 * window(e, 0.4, 9.2, 1, 1)
        end,
        -- The wind pulls itself together, and it has something to say.
        elemental = function(scene, e, t)
            local come, go = smooth((e - 0.5) / 1.7), smooth((e - 7.3) / 1.5)
            local roar = window(e, 3.3, 6.2, 0.3, 0.6)
            local x = MIDDLE[1] + 4 * sin(e * 1.1) + 1.2 * roar * sin(t * 47)
            local size = (0.35 + 0.65 * come) * (1 + 0.012 * sin(t * 2.2) + 0.07 * roar + 0.3 * go)
            swap(scene, "air", "calm", "roar", 3, x, 596 - 14 * go, come * (1 - go) * 0.97, 2.5 * sin(e * 1.3), size, roar)
            -- The whirlwind it stands on keeps turning.
            for index = 0, 2 do
                local at = (t * 1.9 + index / 3) % 1
                Tint(Put(scene, "spin" .. index, "whirl", 4, x + 2 * sin(t * 6 + index), 598, come * (1 - go) * 0.5 * sin(pi * at), 0,
                    (index == 1 and -1 or 1) * (0.42 + 0.2 * at), 0.5), 0.85, 0.94, 1)
            end
            for index = 1, 10 do
                -- Mist it's made from, drawn in and later let go.
                local a = index * 2.4 + e * 2.2
                local out = 75 * (1 - come) + 8 + 70 * go
                puff(scene, "mist" .. index, 5, x + out * cos(a), 555 - 26 * scatter(index, 130) + 0.55 * out * sin(a), 0.5 * window(e, 0.2, 9.2, 0.7, 1) * max(1 - come, go, 0.12),
                    70 * index + 60 * e, 0.8 + 0.6 * scatter(index, 131), CLOUD)
            end
            for index = 1, 14 do
                -- Its breath, out to both sides.
                local side = index % 2 == 0 and 1 or -1
                local f = (e - 3.4 - 0.19 * index) / 0.7
                if f > 0 and f < 1 then
                    Tint(Put(scene, "roar" .. index, "gust", 5, x + side * (18 + 105 * f), 430 + 130 * scatter(index, 132), 0.9 * sin(pi * f), side * (16 * scatter(index, 133) - 8), side * 0.75, 1.2), 0.85, 0.94, 1)
                end
            end
            scene.around = { MIDDLE[1], 1 + 1.1 * roar, 0 }
            scene.phase = (scene.phase or 0) + 0.03 * roar
        end,
        -- Three wisps of wind find something to play with.
        wisps = function(scene, e, t)
            local function at(index, when)
                local lag = 0.34 * (index - 1)
                -- In from the left and round in loops, each on the next one's tail.
                local s = when - lag
                local a = 2.5 * s - 2.6
                local x, y = 96 + 66 * cos(a), 492 + 44 * sin(a * 2)
                local come = smooth((s - 0.4) / 1.1)
                x, y = -45 + (x + 45) * come, 455 + (y - 455) * come
                -- Then round and round the chimes.
                local b = 5.6 * when - index * 2.1
                local near = smooth((s - 3) / 0.9)
                x = x + (CHIME[1] - 5 + 21 * cos(b) - x) * near
                y = y + (CHIME[2] + 27 + 25 * sin(when * 1.7 + index * 2.1) + 7 * sin(b) - y) * near
                -- And away over the top.
                local f = max(0, (s - 6.9) / 1.3)
                return x - 260 * f * f, y - 120 * f * (1 - 0.4 * f)
            end
            for index = 1, 3 do
                local shade = WISPS[index]
                local here = window(e, 0.5, 9.4, 0.4, 0.5)
                for tail = 26, 1, -1 do
                    local left = 1 - tail / 27
                    local x, y = at(index, e - 0.016 * tail)
                    -- The tail frays into two strands that wind round each other.
                    local twist = 4 * (1 - left) * sin(t * 11 - tail * 0.45 + index)
                    local wide = 7 + 12 * left
                    Glow(scene, "tail" .. index .. "." .. tail, 4, x + twist, y + twist, wide, wide, here * 0.42 * left, shade[1], shade[2], shade[3])
                    if tail % 2 == 0 then
                        Glow(scene, "strand" .. index .. "." .. tail, 4, x - twist, y - twist, wide, wide, here * 0.4 * left, shade[1], shade[2], shade[3])
                    end
                end
                local x, y = at(index, e)
                local pulse = 1 + 0.12 * sin(t * 7 + index * 2)
                Glow(scene, "aura" .. index, 4, x, y, 46 * pulse, 46 * pulse, here * 0.5, shade[1], shade[2], shade[3])
                Glow(scene, "body" .. index, 5, x, y, 20 * pulse, 20 * pulse, here, shade[1], shade[2], shade[3])
                Glow(scene, "heart" .. index, 5, x, y, 9, 9, here, 1, 1, 1)
            end
            -- The chimes ring, and it shows.
            scene.chime, scene.ring = 6, window(e, 3.7, 9.2, 0.5, 2.2)
            for index = 1, 12 do
                local s = (e - 3.8 - 0.32 * index) / 1.1
                if s > 0 and s < 1 then
                    local luck = scatter(index, 134)
                    local size = 13 * sin(pi * s)
                    Glow(scene, "note" .. index, 5, CHIME[1] - 24 + 40 * luck + 5 * sin(s * 6 + index), CHIME[2] + 40 - 62 * s - 14 * scatter(index, 135), size, size, sin(pi * s), 0.9, 0.97, 1)
                end
            end
            Glow(scene, "chimes", 2, CHIME[1], CHIME[2] + 28, 70, 90, 0.3 * scene.ring * (0.75 + 0.25 * sin(t * 9)), 0.6, 0.85, 1)
            scene.calm = 1 - 0.5 * window(e, 0.4, 9, 1, 1)
        end,
    },
}
