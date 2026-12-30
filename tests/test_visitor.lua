package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function start(saved, skins)
    wow.Install({ TestAddon = { Version = "1.0.0" } })
    local HC = wow.LoadHammerCore("src", "TestAddon").HammerCore
    HC:Init({ name = "TestAddon", command = "testaddon", icon = "icon", skins = skins, db = function() return saved end })
    HC.Settings:NewPage({ name = "General", description = "The basics." }, function(_, y) return y end)
    HC.Settings:Show("General")
    for page, message in pairs(HC.Settings.errors) do error(page .. ": " .. message, 0) end
    return HC, function() return HC.Settings.buttons["More addons"].visitor end
end

local function run(frame, seconds, each)
    for _ = 1, seconds * 60 do
        local tick = frame:IsShown() and frame.scripts.OnUpdate
        if not tick then return end
        tick(frame, 1 / 60)
        if each then each() end
    end
end

-- It arrives, sits still, and goes when the page is opened.
do
    local saved = {}
    local HC, visitor = start(saved)
    local frame = visitor()
    equal(frame.kind, HC.Visitor.KINDS.glint, "a glint without a painted theme")
    equal(frame:IsShown(), true, "here the first time")
    equal(frame.texture.alpha, 0, "but not at once")
    run(frame, 6)
    equal(frame.scripts.OnUpdate, nil, "still once it's arrived")
    assert(frame.texture.alpha > 0.9, "and in plain view")
    HC.Settings.window:Hide()
    HC.Settings:Show("General")
    assert(frame.scripts.OnUpdate, "arrives again the next time settings open")
    run(frame, 6)
    HC.Settings:Show("More addons")
    run(frame, 1)
    equal(frame:IsShown(), false, "opening the page sends it away")
    HC.Settings.window:Hide()
    HC.Settings:Show("General")
    equal(frame:IsShown(), false, "and it stays away")

    -- Until the list gains an addon.
    local state = HC.State()
    state.moreAddonsSeen[HC.AddonsData[#HC.AddonsData].name] = nil
    HC.Settings.window:Hide()
    HC.Settings:Show("General")
    equal(frame:IsShown(), true, "a new addon brings it back")
    HC.Visitor.SetOn(false)
    equal(frame:IsShown(), false, "its own setting hides it")
    HC.Visitor.SetOn(true)
    equal(frame:IsShown(), true, "and brings it back")
end

-- Settings that open on the page never show it.
do
    local HC, visitor = start({})
    HC.Settings.window:Hide()
    HC.Settings:Show("More addons")
    equal(visitor():IsShown(), false, "nothing to point at")
end

-- With theme effects off it's just there.
do
    local _, visitor = start({ hammerCore = { skin = "ivy", themeEffects = false } }, { default = "ivy" })
    equal(visitor().scripts.OnUpdate, nil, "no movement")
    assert(visitor().texture.alpha > 0.9, "but still in view")
end

-- Every theme has its own, which stays on the menu and ends up at rest beside the words.
do
    local HC = start({}, { default = "ivy" })
    for _, key in ipairs(HC.Skin.ORDER) do
        if key ~= "plain" then assert(HC.Visitor.KINDS[key], key .. " has a visitor") end
    end
    for key, kind in pairs(HC.Visitor.KINDS) do
        local last
        for i = 0, 200 do
            local x, y, angle, alpha, cell, size = kind.move(kind.time * i / 200)
            assert(alpha >= 0 and alpha <= 1, key .. " strength")
            assert(x > -24 and x < 80 and y > -30 and y < 80, key .. " stays near the words")
            assert(not cell or cell >= 1 and cell <= 15, key .. " picture")
            assert(not size or size > 0.5 and size < 1.5, key .. " size")
            last = { x, y, angle, alpha }
        end
        assert(math.abs(last[1]) < 0.3 and math.abs(last[2]) < 0.3, key .. " ends at rest")
        equal(last[4], 1, key .. " ends in full view")
    end
end

print("visitor tests passed")
