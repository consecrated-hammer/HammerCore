local _, ns = ...
local HC = ns.HammerCore
local Life = HC.Skin.Life

-- At the foot of the menu, something slowly builds up by itself, then ends one of
-- five ways and starts again.  Clicking hurries it along, and from a third of the
-- way a click sets off the ending.  This file has the pace they all share, and
-- runs the painted scenes in SkinScenes.lua and SkinScenes2.lua.  Ivy's leaves are in SkinHeap.lua.

local sin, cos, pi, min, max = math.sin, math.cos, math.pi, math.min, math.max
local smooth = Life.Smooth

Life.FIRST, Life.LATER = 40, 90       -- seconds to build up, the first time and after that
Life.CLEAR = 10                       -- seconds an ending takes
Life.RIPE = 0.33                      -- how far along before a click ends it
Life.TOP = 385                        -- where the menu's words end
local GROUND = 600
local HURRY = 0.1                     -- how much a click adds before that
local LEFT, RIGHT = 7, 207            -- the menu's edges

-- The next ending, from a bag so all are seen before any comes round again.
function Life.Draw(bag, endings, last)
    if #bag == 0 then
        for name in pairs(endings) do bag[#bag + 1] = name end
        table.sort(bag)
        for index = #bag, 2, -1 do
            local other = math.random(index)
            bag[index], bag[other] = bag[other], bag[index]
        end
        -- A new bag doesn't open with what the last one ended on.
        if bag[#bag] == last then bag[1], bag[#bag] = bag[#bag], bag[1] end
    end
    return table.remove(bag)
end

-- What catches the clicks.  Level with the rail, so menu buttons stay in front of it.
function Life.Button(frame, y, tall, owner, click)
    local button = CreateFrame("Button", nil, frame)
    button:SetFrameLevel(frame:GetFrameLevel())
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -y)
    button:SetSize(188, tall)
    button:SetScript("OnEnter", function() owner.over = true end)
    button:SetScript("OnLeave", function() owner.over = false end)
    button:SetScript("OnHide", function() owner.over = false end)
    button:SetScript("OnClick", function() click(owner) end)
    return button
end

-- Each theme's scene: draw(scene, t, fill, e, left) and its endings, each called
-- first with (scene, e, t).  `fill` is how built up it is, `e` seconds into the
-- ending or 0, and `left` fades from 1 as the ending clears up.
local Scene = { Themes = {} }
Life.Scene = Scene

-- Draws a sprite with its anchor at x, y on the rail.  Anything not drawn in a
-- frame is hidden.  A negative width flips it, nothing shows below `low`,
-- and `make` creates it if it isn't an ordinary piece.
function Scene.Put(scene, id, name, level, x, y, alpha, angle, wide, tall, low, make)
    if alpha <= 0.004 or wide == 0 or tall == 0 then return end
    local art, texture = scene.art.sprites[name], scene.pieces[id]
    if not texture then
        texture = (make or scene.make)(scene.frame, "BACKGROUND", level, "Parts.blp")
        scene.pieces[id] = texture
    end
    wide = wide or 1
    tall = tall or math.abs(wide)
    local u, v, scale = art[5], art[6], art[7]
    local c, s = cos((angle or 0) * pi / 180), sin((angle or 0) * pi / 180)
    local l, r = (art[1] - u) / scale * wide, (art[3] - u) / scale * wide
    local up, down = (art[2] - v) / scale * tall, (art[4] - v) / scale * tall
    -- The box round it once turned, kept inside the menu.
    local x0 = max(LEFT - x, min(l * c, r * c) + min(-up * s, -down * s))
    local x1 = min(RIGHT - x, max(l * c, r * c) + max(-up * s, -down * s))
    local y0 = max(Life.TOP - y, min(l * s, r * s) + min(up * c, down * c))
    local y1 = min((low or GROUND) - y, max(l * s, r * s) + max(up * c, down * c))
    if x1 - x0 < 0.2 or y1 - y0 < 0.2 then return end
    local across, along = scale / wide, scale / tall
    local w, h = scene.w, scene.h
    local function at(a, b) return (u + (a * c + b * s) * across) / w, (v + (b * c - a * s) * along) / h end
    local ax, ay = at(x0, y0)
    local bx, by = at(x0, y1)
    local cx, cy = at(x1, y0)
    local dx, dy = at(x1, y1)
    texture:SetTexCoord(ax, ay, bx, by, cx, cy, dx, dy)
    texture:SetSize(x1 - x0, y1 - y0)
    texture:SetPoint("TOPLEFT", scene.frame, "TOPLEFT", x + x0, -(scene.y + y + y0))
    texture.strength = min(1, alpha)
    texture:SetAlpha(texture.strength)
    texture.drawn = scene.frames
    return texture
end

-- Colouring a texture can reset its alpha, so that's set again after.
function Scene.Tint(texture, r, g, b)
    if not texture then return end
    texture:SetVertexColor(r, g, b)
    texture:SetAlpha(texture.strength)
end

-- A soft light, added over whatever's there, `wide` by `tall` units.
function Scene.Glow(scene, id, level, x, y, wide, tall, alpha, r, g, b, name)
    local texture = Scene.Put(scene, id, name or "halo", level, x, y, alpha, 0, wide / 10, tall / 10)
    if texture then texture:SetBlendMode("ADD") end
    Scene.Tint(texture, r, g, b)
end

local function begin(scene)
    scene.round, scene.level, scene.owed, scene.ended = (scene.round or 0) + 1, 0, 0, nil
    scene.full = scene.round == 1 and Life.FIRST or Life.LATER
    scene.ending = Life.Draw(scene.bag, scene.theme.endings, scene.ending)
end

-- Ends it early if it's far enough along.  Says whether it did.
function Scene.Pop(scene)
    if scene.ended or scene.level < Life.RIPE then return false end
    scene.ended = scene.now
    return true
end

function Scene.Click(scene)
    if scene.ended then return end
    scene.clicked = scene.now
    if not Scene.Pop(scene) then scene.owed = scene.owed + HURRY end
end

function Scene.Step(scene, t)
    local passed = t - (scene.now or t)
    scene.now, scene.frames = t, scene.frames + 1
    if scene.ended and t - scene.ended >= Life.CLEAR then begin(scene) end
    if not scene.ended then
        local hurry = min(scene.owed, passed * 0.2)
        scene.owed = scene.owed - hurry
        scene.level = scene.level + passed / scene.full + hurry
        if scene.level >= 1 then scene.level, scene.ended = 1, t end
    end
    scene.stir = max(0, min(1, scene.stir + (scene.over and 4 or -3) * min(passed, 0.1)))
    local e = scene.ended and t - scene.ended or 0
    scene.since = t - scene.clicked
    -- Clicked early, the rest of it comes on in a rush.
    local fill = scene.level + (1 - scene.level) * smooth(e / 1.2)
    if scene.ended then scene.theme.endings[scene.ending](scene, e, t) end
    scene.theme.draw(scene, t, fill, e, 1 - smooth((e - 8) / 1.7))
    for _, texture in pairs(scene.pieces) do
        if texture.drawn ~= scene.frames then texture:SetAlpha(0) end
    end
end

-- With effects off, only what belongs to the picture stays.
function Scene.Rest(scene)
    if scene.theme.rest then scene.theme.rest(scene) end
end

-- `make` creates a texture that hides when effects are off, `keep` one that
-- doesn't, and `down` is where the rail's art starts in its frame.
function Scene.Build(art, sheet, frame, down, make, keep)
    local scene = { art = art, w = sheet[1], h = sheet[2], frame = frame, y = down, theme = Scene.Themes[art.theme],
        make = make, keep = keep, pieces = {}, bag = {}, frames = 0, stir = 0, clicked = -60, seed = math.random(1000) }
    begin(scene)
    Scene.Rest(scene)
    scene.button = Life.Button(frame, down + Life.TOP, GROUND - Life.TOP - 8, scene, Scene.Click)
    return scene
end
