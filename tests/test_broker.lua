package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

-- A LibDataBroker that counts writes, as bars redraw on each one.
local writes, objects
local function library()
    writes, objects = 0, {}
    local lib = { NewDataObject = function(_, name, data)
        if objects[name] then return nil end
        objects[name] = setmetatable({}, { __index = data, __newindex = function(_, key, value)
            writes = writes + 1; data[key] = value
        end })
        return objects[name]
    end }
    LibStub = { GetLibrary = function(_, name) return name == "LibDataBroker-1.1" and lib or nil end }
end

local function addon(overrides)
    wow.Install({ TestAddon = { Version = "1.0.0" } })
    local saved = {}
    local HC = wow.LoadHammerCore("src", "TestAddon").HammerCore
    local spec = { name = "TestAddon", command = "testaddon", icon = "icon", db = function() return saved end }
    for key, value in pairs(overrides or {}) do spec[key] = value end
    HC:Init(spec)
    HC:Start()
    return HC
end

local function lines(object)
    local out = {}
    object.OnTooltipShow({ AddLine = function(_, text) out[#out + 1] = text end })
    return table.concat(out, "|")
end

-- Nothing without a bar, or without asking for it.
LibStub = nil
local HC = addon({ broker = { text = true } })
equal(HC.Broker.object, nil, "no library, no entry")
HC.Broker:SetText("early")
LibStub = { GetLibrary = function() error("broken") end }
HC.Broker.events.scripts.OnEvent(HC.Broker.events, "PLAYER_LOGIN")
equal(HC.Broker.object, nil, "a broken LibStub is harmless")

-- The library can arrive after the addon.
library()
HC.Broker.events.scripts.OnEvent(HC.Broker.events, "PLAYER_LOGIN")
equal(objects.TestAddon.type, "data source", "text needs a data source")
equal(objects.TestAddon.text, "early", "text set before it exists is kept")
HC.Broker:SetText("early"); equal(writes, 0, "the same text isn't written again")
HC.Broker:SetText("late"); equal(writes, 1, "a change is")
equal(objects.TestAddon.text, "late", "and shows")


-- Even well after login, from a bar that loads on demand.
LibStub = nil
HC = addon({ broker = {} })
HC.Broker.events.scripts.OnEvent(HC.Broker.events, "PLAYER_LOGIN")
library()
HC.Broker.events.scripts.OnEvent(HC.Broker.events, "ADDON_LOADED", "SomeBar")
assert(objects.TestAddon, "a late bar gets one")

library(); HC = addon()
equal(next(objects), nil, "addons opt in")

-- A launcher shares the minimap button's clicks.
library(); HC = addon({ broker = {} })
local toggled, right = 0, 0
HC.Minimap.OpenSettings = function() toggled = toggled + 1 end
HC.Minimap.RightClick = function() right = right + 1 end
local entry = objects.TestAddon
equal(entry.type, "launcher", "no text"); equal(entry.icon, "icon", "the addon's icon")
entry.OnClick(nil, "LeftButton"); equal(toggled, 1, "settings by default")
entry.OnClick(nil, "RightButton"); equal(right, 1, "right-click is the minimap's")
equal(lines(entry), "TestAddon|Click: settings|Right-click: menu", "the tooltip says so")

-- An addon that hides itself in combat doesn't open from a bar either.
library(); HC = addon({ broker = {}, hideInCombat = true })
toggled, right = 0, 0
HC.Minimap.OpenSettings = function() toggled = toggled + 1 end
HC.Minimap.RightClick = function() right = right + 1 end
local calm = InCombatLockdown
InCombatLockdown = function() return true end
objects.TestAddon.OnClick(nil, "LeftButton"); objects.TestAddon.OnClick(nil, "RightButton")
equal(toggled + right, 0, "no clicks in combat")
InCombatLockdown = calm
objects.TestAddon.OnClick(nil, "LeftButton"); equal(toggled, 1, "and back after it")

local mini, own = 0, 0
library(); HC = addon({ broker = {}, minimap = { leftClick = function() mini = mini + 1 end, leftClickLabel = "lock" } })
objects.TestAddon.OnClick(nil, "LeftButton"); equal(mini, 1, "the minimap's own left-click")
equal(lines(objects.TestAddon), "TestAddon|Click: lock|Right-click: menu", "and its label")

-- An addon can have its own, and a broken tooltip still says how to click.
local errors = 0
geterrorhandler = function() return function() errors = errors + 1 end end
library(); HC = addon({ broker = { leftClick = function() own = own + 1 end, leftClickLabel = function() return "fold" end,
    tooltip = function(tip) tip:AddLine("step"); error("oops") end } })
objects.TestAddon.OnClick(nil, "LeftButton"); equal(own, 1, "the entry's own left-click")
equal(lines(objects.TestAddon), "TestAddon|step| |Click: fold|Right-click: menu", "the addon's lines"); equal(errors, 1, "errors are reported")

-- Something else already has the name.
library(); objects.TestAddon = {}
HC = addon({ broker = { text = true } })
equal(HC.Broker.object, nil, "a taken name is left alone"); HC.Broker:SetText("fine")
print("Broker tests passed")
