package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function marked(settings, HC)
    settings.pages.Themes.hcRefreshAll()
    for _, card in ipairs(settings.pages.Themes.bodies.All.cards) do
        if card.selected then return HC.Skin.Label(card.key) end
    end
end

local function addon(saved, skins)
    wow.Install({ TestAddon = { Version = "1.0.0" } })
    local ns = wow.LoadHammerCore("src", "TestAddon")
    local HC = ns.HammerCore
    local on, size, colour = true, 1, "RED"
    HC:Init({ name = "TestAddon", command = "testaddon", icon = "icon", skins = skins,
        db = function() return saved end })
    HC.Settings:NewPage({ name = "General", description = "The basics." }, function(panel, y)
        _, y = HC.UI.Check(panel, "Play sound", "Chime.", y, function() return on end, function(v) on = v end)
        _, y = HC.UI.Slider(panel, "Icon scale", "Size.", y, 0.5, 2, 0.1,
            function() return size end, function(v) size = v end)
        _, y = HC.UI.Dropdown(panel, "Bar colour", "Colour.", y, { "RED", "BLUE" }, { "Red", "Blue" },
            function() return colour end, function(v) colour = v end)
        return y
    end)
    return HC
end

local function open(HC)
    HC.Settings:Show("General")
    for page, message in pairs(HC.Settings.errors) do error(page .. ": " .. message, 0) end
    return HC.Settings
end

local OFFER = { default = "stable" }

-- A holiday's theme takes over while it's on, and what the player had comes
-- back by itself.
do
    local real, race, project, mainline = C_DateAndTime, UnitRace, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE
    WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1
    local date
    C_DateAndTime = { GetCurrentCalendarTime = function() return date end }
    local function on(year, month, day) date = { year = year, month = month, monthDay = day } end
    local function reopen(HC)
        HC.Settings:Hide()
        return open(HC)
    end

    local Skin = addon({}, OFFER).Skin
    for _, day in ipairs({ { 2026, 12, 15 }, { 2026, 12, 31 }, { 2027, 1, 1 }, { 2027, 1, 2 } }) do
        local key, id = Skin.SeasonOn(unpack(day))
        equal(key, "winterveil", "on for " .. table.concat(day, "-"))
        equal(id, "winterveil2026", "and the same one across New Year")
    end
    for _, day in ipairs({ { 2026, 12, 14 }, { 2027, 1, 3 }, { 2026, 7, 1 } }) do
        equal(Skin.SeasonOn(unpack(day)), nil, "off for " .. table.concat(day, "-"))
    end
    equal(select(2, Skin.SeasonOn(2027, 12, 20)), "winterveil2027", "next year's is another one")

    -- Whatever the player had, on either client.
    for _, client in ipairs({ 1, 99 }) do
        WOW_PROJECT_ID = client
        UnitRace = function() return "Orc", "Orc" end
        for _, had in ipairs({ "none", "plain", "ivy", "random", "race" }) do
            local label = had .. " on client " .. client
            local saved = { hammerCore = { skin = had ~= "none" and had ~= "race" and had or nil } }
            local before = saved.hammerCore.skin
            on(2026, 12, 14)
            local HC = addon(saved, OFFER)
            local settings = open(HC)
            local shown, first = marked(settings, HC), HC.Skin.Key()
            equal(first ~= "winterveil", true, label .. ": not before the holiday")
            equal(HC.Skin.Picked() ~= "winterveil", true, label .. ": or picked")
            on(2026, 12, 15)
            settings:Show("General")
            equal(HC.Skin.Key(), first, label .. ": an open window keeps its theme")
            settings = reopen(HC)
            equal(HC.Skin.Key(), "winterveil", label .. ": the holiday takes over")
            equal(marked(settings, HC), "Winter Veil", label .. ": the Themes page says so")
            equal(saved.hammerCore.skin, before, label .. ": the pick is untouched")
            reopen(HC)
            equal(HC.Skin.Key(), "winterveil", label .. ": and it stays")
            on(2027, 1, 3)
            settings = reopen(HC)
            equal(marked(settings, HC), shown, label .. ": then back to what it was")
            if had ~= "random" then equal(HC.Skin.Key(), first, label .. ": in the same theme") end
            equal(HC.Skin.Key() ~= "winterveil", true, label .. ": never the holiday's")
        end
    end
    WOW_PROJECT_ID = 1

    -- A pick during the holiday wins until next year.
    on(2026, 12, 20)
    local saved = {}
    local HC = addon(saved, OFFER)
    open(HC)
    equal(HC.Skin.Key(), "winterveil", "the first window is in it")
    HC.Skin.Choose("forge")
    equal(HC.Skin.Key(), "forge", "a pick wins")
    on(2027, 1, 1)
    reopen(HC)
    equal(HC.Skin.Key(), "forge", "past New Year")
    equal(addon(saved, OFFER).Skin.Chosen(), "forge", "and after a reload")
    on(2027, 12, 15)
    reopen(HC)
    equal(HC.Skin.Key(), "winterveil", "next year's comes round again")
    HC.Skin.Choose("ivy")
    HC.Skin.Choose("winterveil")
    equal(HC.Skin.Key(), "winterveil", "and can be picked again")
    equal(saved.hammerCore.skin, "ivy", "which leaves the player's own pick alone")

    -- The setting.
    equal(HC.Skin.SeasonalOn(), true, "it's on to begin with")
    HC.Skin.SetSeasonal(false)
    equal(HC.Skin.Key(), "ivy", "off goes straight back")
    reopen(HC)
    equal(HC.Skin.Key(), "ivy", "and stays back")
    equal(addon(saved, OFFER).Skin.SeasonalOn(), false, "after a reload too")
    HC.Skin.SetSeasonal(true)
    equal(HC.Skin.Key(), "winterveil", "on brings it straight back")
    HC.Skin.Choose("random")
    equal(HC.Skin.Key() ~= "winterveil" and HC.Skin.Key() ~= "plain", true, "Random never draws a holiday theme")

    -- One that won't build puts everything back.
    HC.Skin.Choose("ivy")
    local before, swap = saved.hammerCore.seasonSkipped, HC.Skin.Swap.To
    HC.Skin.Swap.To = function() return false, "no art" end
    HC.Skin.Choose("winterveil")
    equal(saved.hammerCore.seasonSkipped, before, "a failed change is undone")
    equal(HC.Skin.Chosen(), "ivy", "and the theme with it")
    HC.Skin.Swap.To = swap

    -- A calendar that isn't ready is no holiday, and is asked again.
    date = { year = 0, month = 0, monthDay = 0 }
    local early = addon({}, OFFER)
    equal(early.Skin.Chosen(), "stable", "no date yet")
    on(2026, 12, 25)
    equal(early.Skin.Chosen(), "winterveil", "then there is")

    C_DateAndTime, UnitRace, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = real, race, project, mainline
end
