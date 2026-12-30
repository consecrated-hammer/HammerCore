-- Plays one theme's scene through.  Each has its own test file so they run side by side.
package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function open(key)
    wow.Install({ TestAddon = { Version = "1.0.0" } })
    local HC = wow.LoadHammerCore("src", "TestAddon").HammerCore
    local saved = { hammerCore = { skin = key } }
    HC:Init({ name = "TestAddon", command = "testaddon", icon = "icon", skins = { default = "stable" },
        db = function() return saved end })
    HC.Settings:NewPage({ name = "General", description = "The basics." }, function(_, y) return y end)
    HC.Settings:Show("General")
    for page, message in pairs(HC.Settings.errors) do error(page .. ": " .. message, 0) end
    return HC
end

local real = wow.methods.SetTexCoord
wow.methods.SetTexCoord = function(texture, ...)
    texture.coords = { ... }
    if real then return real(texture, ...) end
end

-- What stays when effects are off.
local KEPT = { forge = "hammer", castle = "sword" }

return function(key)
    local HC = open(key)
    local life = HC.Skin.Life.all[1]
    local scene = life.scene
    local tick = life.driver.scripts.OnUpdate
    local pictures = {}
    for name, box in pairs(scene.art.sprites) do pictures[name] = box end
    local function look(name)
        for id, texture in pairs(scene.pieces) do
            if texture.alpha > 0.01 then
                local c, p = texture.coords, texture.points[#texture.points]
                local x, y, w, h = p[4], -p[5] - scene.y, texture:GetWidth(), texture:GetHeight()
                assert(x > 6.9 and x + w < 207.1 and y > 384.9 and y + h < 600.1, name .. ": " .. id .. " stays in the menu, below the words")
                -- Everything it reads is on the sheet and clear of the other sprites.
                local l, r = math.min(c[1], c[3], c[5], c[7]) * scene.w, math.max(c[1], c[3], c[5], c[7]) * scene.w
                local u, d = math.min(c[2], c[4], c[6], c[8]) * scene.h, math.max(c[2], c[4], c[6], c[8]) * scene.h
                assert(l > -1 and u > -1 and r < scene.w + 1 and d < scene.h + 1, name .. ": " .. id .. " reads inside the sheet")
                -- The read box is turned, so ask about points across it.
                local own
                for i = 0, 8 do
                    for j = 0, 8 do
                        local px = (c[1] + (c[5] - c[1]) * i / 8 + (c[3] - c[1]) * j / 8) * scene.w
                        local py = (c[2] + (c[6] - c[2]) * i / 8 + (c[4] - c[2]) * j / 8) * scene.h
                        for sprite, box in pairs(pictures) do
                            if px > box[1] + 0.6 and px < box[3] - 0.6 and py > box[2] + 0.6 and py < box[4] - 0.6 then
                                assert(not own or own == sprite, name .. ": " .. id .. " shows only one sprite, not " .. sprite .. " with " .. tostring(own))
                                own = sprite
                            end
                        end
                    end
                end
            end
        end
    end
    equal(scene.full, 40, key .. " is quick the first time")
    local endings, before, tally = {}, nil, 0
    for go = 1, 11 do
        local name = scene.ending
        assert(name ~= before, key .. " never ends the same way twice running")
        before = name
        if go <= 5 then
            assert(not endings[name], key .. " shows each ending once first")
            endings[name], tally = true, tally + 1
        end
        local from = life.time
        local mode = go % 2 == 1 and "wait" or "click"
        if mode == "wait" then
            while not scene.ended do
                tick(life.driver, 0.2)
                look(key)
            end
            local took = life.time - from
            assert(math.abs(took - (go == 1 and 40 or 90)) < 1, key .. " ends by itself on time")
        else
            local clicks = 0
            while scene.level < 0.33 do
                if life.time > from + 0.5 + clicks * 0.7 then
                    clicks = clicks + 1
                    scene.button.scripts.OnClick()
                    equal(scene.ended, nil, "too early to end")
                end
                tick(life.driver, 0.04)
                look(key)
            end
            assert(life.time - from < 6, key .. " hurries when clicked")
            scene.button.scripts.OnClick()
            assert(scene.ended, "and ends on a click once it's ripe")
            local at = scene.ended
            scene.button.scripts.OnClick()
            equal(scene.ended, at, "a second click does nothing")
        end
        local round = scene.round
        while scene.round == round do
            tick(life.driver, 0.04)
            if scene.round == round then look(key .. " " .. name) end
        end
        equal(scene.full, 90, key .. " takes its time after that")
        assert(scene.level < 0.01, "and starts from nothing")
    end
    equal(tally, 5, key .. " has five endings")
    HC.Skin.Life.SetOn(false)
    equal(scene.button:IsShown(), false, "off, there's nothing to click")
    for id, texture in pairs(scene.pieces) do
        equal(texture:IsShown(), id == KEPT[key], key .. ": off leaves only what belongs to the picture")
    end
    if KEPT[key] then
        equal(scene.pieces[KEPT[key]].alpha, 1, "and that can be seen")
    end
    HC.Skin.Life.SetOn(true)
    tick(life.driver, 0.04)
    assert(scene.button:IsShown(), "back on, it can be clicked")

    print("test_skin_" .. key .. ": ok")
end
