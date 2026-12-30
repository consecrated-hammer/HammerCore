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
        -- A squire hurries in with a helmet, and finds the cloth on the floor.
        squire = function(scene, e)
            local trip, down, up = 3.1, 3.6, 6.9
            local floorY = 597
            if e > 0.3 and e < trip then
                local f = (e - 0.3) / (trip - 0.3)
                swap(scene, "squire", "stride", "pace", 4, 232 - 140 * f, floorY - 2 * abs(sin(e * 2 * pi * 1.25)), 1, 0, -1, 0.5 - 0.5 * cos(e * 2 * pi * 1.25))
            elseif e >= trip and e < down + 0.12 then
                local f = min(1, (e - trip) / (down - trip))
                Put(scene, "trip", "trip", 4, 92 - 18 * f, floorY, smooth((e - trip) * 14) * (1 - smooth((e - down) / 0.12)), -34 * f * f, -1, 1)
            end
            if e >= down and e < up then
                local f = e - down
                Put(scene, "flat", "flat", 4, 58, floorY - 5 * abs(sin(f * 9)) * exp(-4 * f), smooth(f * 14) * smooth((up - e) / 0.15), 0, -1, 1)
                for index = 1, 6 do
                    if f < 1.3 then puff(scene, "flop" .. index, 5, 58 + (index - 3.5) * (9 + 12 * f), floorY - 3 - 9 * f, 0.4 * smooth(f * 14) * (1 - f / 1.3), 60 * index + 70 * f, 0.3 + 0.5 * f, STONE) end
                end
            elseif e >= up then
                -- Best not to be here when anyone asks.
                swap(scene, "squire", "stride", "pace", 4, 55 - 80 * (e - up), floorY - 3 * abs(sin(e * 2 * pi * 2.2)), smooth((e - up) / 0.15), -5, -1, 0.5 - 0.5 * cos(e * 2 * pi * 2.2))
            end
            local f = (e - trip - 0.15) / 1.35
            if f > 0 then
                -- The helmet finds a better place to be.
                local top = SLOT[2] + PROUD - LONG - 1
                local x, y, angle = 74 + (SLOT[1] - 74) * f, 548 + (top - 548) * f - 260 * f * (1 - f), -720 * (1 - f)
                if f >= 1 then
                    local s = e - trip - 1.5
                    local fall = max(0, e - 7.9)
                    x, y, angle = SLOT[1] + 26 * fall, top + 170 * fall * fall, 16 * exp(-1.6 * s) * sin(s * 11) + 330 * fall
                    scene.shiver = 3 * exp(-3 * s) * sin(s * 24)
                    Glow(scene, "ting", 6, SLOT[1], top, 50, 50, 0.8 * exp(-5 * s), 1, 0.9, 0.7)
                end
                Put(scene, "helmet", "helmet", 5, x, y, smooth(f * 12) * smooth((8.9 - e) / 0.3), angle, 1.35)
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
                Put(scene, "loose" .. index, name, 4, x0 + (scene.sweep or 0) * (0.6 + luck) + wide * reach * cos(a), y + 9 * sin(a) + 5 * sin(scene.phase * 2.1 + index) - high,
                    up * (0.55 + 0.45 * near), 90 + 55 * cos(a) + 25 * sin(scene.phase * 1.7 + index * 3), 0.7 + 0.35 * near)
            end
        end
        scene.around, scene.sweep, scene.calm = nil, nil, nil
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
        -- A cloud serpent, on its way home.
        serpent = function(scene, e)
            local function fly(id, f, x, y, tilt, size, alpha)
                if f <= 0 or f >= 1 then return end
                -- A wave in its body flattens out, then goes the other way.
                local wave = cos(e * 2 * pi * 0.7)
                local tall = abs(size) * (0.5 + 0.5 * abs(wave))
                Put(scene, id .. 1, "serpent1", 5, x, y, alpha * smooth(0.5 + wave * 4), tilt, size, tall)
                Put(scene, id .. 2, "serpent2", 5, x, y, alpha * smooth(0.5 - wave * 4), tilt, size, tall)
            end
            local f = (e - 0.6) / 4
            fly("near", f, -80 + 370 * f, 500 - 40 * f + 22 * sin(f * 9), 9 * cos(f * 9) - 5, 1.15, 1)
            local x = -80 + 370 * f
            -- It trails a bit of cloud.
            for index = 1, 14 do
                local s = e - 0.6 - 0.28 * index
                if s > 0 and s < 1.8 then
                    local g = 0.07 * index
                    puff(scene, "trail" .. index, 3, -135 + 370 * g, 502 - 40 * g + 22 * sin(g * 9), 0.32 * smooth(s * 3) * (1 - s / 1.8), 80 * index, 0.7 + 0.5 * s, CLOUD)
                end
            end
            scene.sweep = f > 0 and f < 1 and 26 * exp(-((x - 120) / 70) ^ 2) or 0
            f = (e - 5.2) / 3.6
            fly("far", f, 260 - 320 * f, 432 + 10 * sin(f * 8), -5 * cos(f * 8), -0.65, 0.85)
        end,
        -- A windrider, saddled and in a hurry.
        windrider = function(scene, e)
            local f = (e - 0.7) / 2.9
            if f > 0 and f < 1 then
                local x = -60 + 335 * f
                bird(scene, "near", "rider", "sweep", x, 520 - 62 * f + 10 * sin(f * 6), -12 + 6 * f, 1.25, e * 1.8, 1)
                scene.sweep = 34 * exp(-((x - 135) / 60) ^ 2)
            end
            for index = 1, 6 do streak(scene, "wake" .. index, (e - 0.9 - 0.13 * index) / 1.8, 440 + 24 * index, 0.8, 1.1, -8) end
            f = (e - 4.5) / 3.8
            if f > 0 and f < 1 then
                bird(scene, "far", "rider", "sweep", 245 - 285 * f, 438 - 26 * sin(pi * f), 4, -0.62, e * 2.1, 0.9)
            end
        end,
        -- And then the sun comes out.
        rainbow = function(scene, e, t)
            local here = window(e, 1, 9.2, 1.6, 1.4)
            Glow(scene, "sun", 1, MIDDLE[1], 560, 300, 220, 0.16 * here, 1, 0.85, 0.55)
            Put(scene, "rainbow", "rainbow", 2, MIDDLE[1], 592 + 26 * (1 - smooth((e - 1) / 2)), 0.72 * here, 0, 0.98)
            for index = 1, 10 do
                -- A cloud at each end.
                local side = index % 2 == 0 and 1 or -1
                puff(scene, "foot" .. index, 5, MIDDLE[1] + side * (86 - 7 * floor(index / 2)) + 3 * sin(t * 0.6 + index), 588 - 6 * scatter(index, 125), 0.75 * here, 70 * index + 4 * t, 0.85 + 0.5 * scatter(index, 126), CLOUD)
            end
            for index = 1, 12 do
                local s = (e - 2.2 - 0.42 * index) / 0.8
                if s > 0 and s < 1 then
                    local a = pi * (0.12 + 0.76 * scatter(index, 127))
                    Glow(scene, "glint" .. index, 5, MIDDLE[1] - 85 * cos(a), 592 - 85 * sin(a), 14 * sin(pi * s), 14 * sin(pi * s), sin(pi * s), 1, 1, 0.9)
                end
            end
            scene.calm = 1 - 0.5 * here
        end,
    },
}
