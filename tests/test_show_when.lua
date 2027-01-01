package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")
local count = 0
local function eq(a, b, label)
    count = count + 1
    assert(a == b, label .. ": " .. tostring(a) .. " ~= " .. tostring(b))
end

wow.Install()
local kind, difficulty, resting, leader, housing = "none", 0, false, false, false
IsInInstance = function() return kind ~= "none", kind end
GetInstanceInfo = function() return "Somewhere", kind, difficulty end
IsResting = function() return resting end
UnitIsGroupLeader = function() return leader end
C_Housing = { IsInsideHouseOrPlot = function() return housing end, IsOnNeighborhoodMap = function() return false end }
WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1
local ns = wow.LoadHammerCore("src", "Test")
local HC = ns.HammerCore
local SW = HC.ShowWhen
local function rules(show, hide, match)
    local r = SW.Clean({ match = match })
    for key in (show or ""):gmatch("%a+") do r.show[key] = true end
    for key in (hide or ""):gmatch("%a+") do r.hide[key] = true end
    return r
end
local function drive(...) return SW.Driver(rules(...)) end
HC:Init({ name = "Test", command = "test", db = function() return {} end })

-- Drivers
eq(drive(), "show", "nothing ticked always shows")
eq(drive("inCombat"), "[combat] show; hide", "one condition")
eq(drive("solo party"), "[nogroup] show; [group:party,nogroup:raid] show; hide", "same section means either")
eq(drive("inCombat solo raidGroup"), "[combat,nogroup] show; [combat,group:raid] show; hide", "sections combine")
eq(drive("inCombat solo", nil, "ANY"), "[combat] show; [nogroup] show; hide", "match any")
eq(drive(nil, "vehicle petBattle"), "[vehicleui] hide; [petbattle] hide; show", "hides alone")
eq(drive("dungeon"), "hide", "not in a dungeon")
eq(drive("dungeon mounted", nil, "ANY"), "[mounted] show; hide", "a place that doesn't apply leaves the rest")
kind, difficulty = "party", 1
eq(drive("dungeon raid"), "show", "a place that applies")
eq(drive("dungeon inCombat"), "[combat] show; hide", "place and combat")
eq(drive("dungeon inCombat", "mounted", "ANY"), "[mounted] hide; show", "any place is enough, hides still count")
eq(drive("dungeon", "keystone"), "show", "a normal dungeon isn't Mythic+")
difficulty = 8
eq(drive("dungeon", "keystone"), "hide", "hide wins over show")
eq(drive("mythic"), "hide", "a running key isn't a Mythic dungeon")
difficulty = 23
eq(drive("mythic"), "show", "Mythic dungeon")
kind, difficulty, housing = "none", 0, true
eq(drive("world"), "hide", "housing isn't the open world")
eq(drive("housing"), "show", "housing")
housing = false
eq(drive("world"), "show", "open world")
leader = true
eq(drive("leader party"), "show", "leading, in the same section as party")
leader = false

-- What each client offers
local function offers(key)
    for _, condition in ipairs(SW.Available()) do if condition.key == key then return true end end
    return false
end
eq(offers("keystone"), true, "Retail has Mythic+")
eq(offers("flight"), false, "flights only for addons that track them")
HC.spec.flights = { estimates = false }
eq(offers("flight"), true, "flights offered")
HC.spec.flights = nil
WOW_PROJECT_ID = 2
for _, key in ipairs({ "keystone", "mythic", "delve", "arena", "petBattle", "housing" }) do eq(offers(key), false, "Forever has no " .. key) end
eq(offers("dungeon"), true, "Forever has dungeons")
eq(drive("keystone"), "show", "a tick this client can't offer is ignored")
WOW_PROJECT_ID = 1

-- Words
eq(SW.Summary(rules()), "Always", "summary always")
eq(SW.Summary(rules("dungeon"), true), "Never", "summary never")
eq(SW.Summary(rules("dungeon", "keystone")), "Dungeon, not Mythic+", "summary")
eq(SW.Summary(rules("inCombat solo dungeon raid delve")), "5 conditions", "long summary")
eq(SW.Summary(rules(nil, "vehicle petBattle mounted")), "Always, 3 exceptions", "many hides")
local shows, hides = SW.Sentences(rules("dungeon raid inCombat", "keystone"))
eq(shows, "Shows when you're in combat, and in a dungeon or in a raid.", "sentence")
eq(hides, "Hides when you're in Mythic+.", "hide sentence")
eq(select("#", SW.Sentences(rules())), 2, "sentences always return two")
eq((SW.Sentences(rules())), nil, "no sentence without shows")

-- Watching
local calls = 0
local made, create = nil, CreateFrame
CreateFrame = function(...) local f = create(...); made = made or f; return f end
SW.Watch(function() calls = calls + 1 end)
CreateFrame = create
local fire = made.scripts.OnEvent
fire(made, "PLAYER_ENTERING_WORLD")
local base = calls
fire(made, "GROUP_ROSTER_UPDATE")
eq(calls, base, "nothing changed, nothing called")
kind = "raid"
fire(made, "ZONE_CHANGED_NEW_AREA")
eq(calls, base + 1, "entering a raid is passed on")
kind = "none"

-- Menu, in both looks
for _, theme in ipairs({ "modern", "classic" }) do
    HC.Theme.registry.classic.available = true
    local state = { hammerCore = { theme = theme } }
    HC:Init({ name = "Test", command = "test", db = function() return state end })
    eq(HC.Theme.IsClassic() and true or false, theme == "classic", theme .. " look is on")
    local saved, never, changes = rules("dungeon", "vehicle"), false, 0
    local panel = CreateFrame("Frame", nil, UIParent)
    panel.hcColumns, panel.hcRefresh = 1, {}
    local button = HC.UI.ShowWhen(panel, "When to show", "Hint", 0, {
        rules = function() return saved end,
        changed = function() changes = changes + 1 end,
        never = function(value) if value ~= nil then never = value end; return never end,
        without = { leader = true },
    })
    button.scripts.OnClick(button)
    local items = button.hcMenu.items
    eq(items.leader, nil, theme .. " leaves out what doesn't fit")
    local function click(item) item.scripts.OnClick(item) end
    eq(items.dungeon.show.check:GetChecked(), true, "ticked")
    eq(items.always.check:GetChecked(), false, "not always with a Show tick")
    click(items.dungeon.hide)
    eq(saved.show.dungeon, nil, "hide clears show")
    eq(saved.hide.dungeon, true, "hide set")
    eq(items.always.check:GetChecked(), true, "always, with exceptions")
    click(items.raid.show); click(items.any)
    eq(saved.match, "ANY", "match any")
    click(items.never)
    eq(never, true, "never")
    eq(saved.show.raid, true, "never keeps the ticks")
    click(items.never)
    eq(never, false, "never again goes back")
    click(items.never); click(items.party.show)
    eq(never, false, "a tick turns never off")
    click(items.always)
    eq(next(saved.show), nil, "always clears shows")
    eq(saved.hide.vehicle, true, "and keeps hides")
    eq(changes, 8, "the addon hears each change")
    eq(button.text, "Always, 2 exceptions", "button says it")
end
io.write("show when: " .. count .. " checks passed\n")
