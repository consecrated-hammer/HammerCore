package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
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

-- An addon that doesn't opt in never sees a theme, whatever is saved.
do
    local HC = addon({ hammerCore = { skin = "stable" } })
    local settings = open(HC)
    equal(HC.Skin.Offered(), false, "themes are opt-in")
    equal(HC.Theme.Skin(), nil, "no theme without opting in")
    equal(settings.themeSelect, nil, "and no dropdown")
end

-- Every theme builds the window, and says so in the dropdown.
local OFFER = { default = "stable" }
equal(#addon({}, OFFER).Skin.ORDER, 8, "eight themes")
for _, key in ipairs(addon({}, OFFER).Skin.ORDER) do
    local HC = addon({ hammerCore = { skin = key } }, OFFER)
    local settings = open(HC)
    equal(HC.Skin.Key(), key, key .. " is latched")
    equal(HC.Theme.Skin() ~= nil, key ~= "plain", key .. " is painted unless it's plain")
    equal(settings.themeSelect.text, HC.Skin.Label(key), key .. " shows in the dropdown")
    equal(settings.reloadButton:IsShown(), false, key .. " needs no reload to begin with")
end

-- The default applies until the player picks, and covers a theme that's gone.
equal(addon({}, OFFER).Skin.Chosen(), "stable", "the addon's default")
equal(addon({ hammerCore = { skin = "tinfoil" } }, OFFER).Skin.Chosen(), "stable", "an unknown theme is the default")
equal(addon({}, { default = "tinfoil" }).Skin.Chosen(), "plain", "an unknown default is plain")

-- A new choice is saved at once, waits for a reload, and can be undone.
do
    local saved = {}
    local HC = addon(saved, OFFER)
    local settings = open(HC)
    HC.Skin.Choose("forge")
    equal(saved.hammerCore.skin, "forge", "the choice is saved")
    equal(HC.Skin.Key(), "stable", "the open window keeps its theme")
    equal(settings.reloadButton:IsShown(), true, "Reload UI appears")
    HC.Skin.Choose("stable")
    equal(settings.reloadButton:IsShown(), false, "and goes when the choice is undone")
    HC.Skin.Choose("forge")
    equal(addon(saved, OFFER).Skin.Chosen(), "forge", "the choice survives a reload")
end

-- Painted controls follow their state; floating buttons are never painted.
do
    local HC = addon({}, OFFER)
    open(HC)
    local T = HC.Theme
    local card = T.Surface(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"), "raised", "edge")
    equal(card.hcSkin ~= nil, true, "a panel is painted")
    T.Border(card, "selected")
    equal(card.hcSkin.lit ~= nil, true, "selection lights the art")
    card:SetBackdropColor(T.Unpack("hover"))
    equal(card.hcSkin.fill, "hover", "so does hover")
    local flat = T.Surface(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"), "field", "edge", "flat")
    equal(flat.hcSkin, nil, "a flat surface keeps its backdrop")
end

print("test_skins: ok")
