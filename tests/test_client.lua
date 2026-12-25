-- The simulated client in client.lua: it has to catch the mistakes it's there for.

local wow = dofile("tests/wow.lua")
wow.Install()
local client = dofile("tests/client.lua")
client.Install(wow, { class = "DRUID", classID = 11 })

local function problem(kind, text)
    for index, item in ipairs(client.problems) do
        if item.kind == kind and item.text:find(text, 1, true) then return table.remove(client.problems, index) end
    end
end
local function expect(kind, text)
    assert(problem(kind, text), ("expected a %s about %q"):format(kind, text))
    client.AssertClean()
end

-- Secrets can be stored, joined and printed, and nothing else.
local secret = client.Secret("number")
local name = "Health: " .. secret
assert(issecretvalue(secret) and issecretvalue(name) and issecretvalue(("%d"):format(secret)))
assert(not issecretvalue(5) and not canaccessvalue(secret))
assert(type(secret) == "number" and type(name) == "string")
for what, fn in pairs({
    arithmetic = function() return secret + 1 end,
    comparing = function() return secret > 5 end,
    equality = function() return secret == client.Secret() end,
    indexing = function() return name.len end,
    length = function() return #name end,
}) do
    local ok, message = pcall(fn)
    assert(not ok and (message:find("secret value") or message:find("userdata")), what .. " on a secret should fail")
end

-- Protected frames, and whatever holds or anchors them, are locked in combat.
local holder = CreateFrame("Frame", "Holder", UIParent)
local anchor = CreateFrame("Frame", "Anchor", UIParent)
local plain = CreateFrame("Frame", "Plain", UIParent)
local button = CreateFrame("Button", "Cast", holder, "SecureActionButtonTemplate")
button:SetPoint("CENTER", anchor, "CENTER", 0, 0)
button:Hide()
client.AssertClean()
client.EnterCombat()
plain:Hide()
client.AssertClean()
button:Show()
expect("blocked", "Cast:Show()")
assert(not button:IsShown(), "a blocked call must do nothing")
button:SetAttribute("spell", 1)
expect("blocked", "Cast:SetAttribute()")
holder:SetPoint("TOP")
expect("blocked", "Holder:SetPoint()")
anchor:Hide()
expect("blocked", "Anchor:Hide()")
client.LeaveCombat()
button:Show()
assert(button:IsShown())
client.AssertClean()

-- Events reach only the frames that asked, and errors are caught with the step.
local heard = {}
local listener = CreateFrame("Frame")
listener:RegisterEvent("PLAYER_DEAD")
listener:RegisterUnitEvent("UNIT_AURA", "player")
listener:SetScript("OnEvent", function(_, event, unit)
    heard[#heard + 1] = event .. (unit or "")
    if event == "PLAYER_DEAD" then error("broke on death") end
end)
client.Fire("UNIT_AURA", "party1")
client.Fire("UNIT_AURA", "player")
assert(table.concat(heard) == "UNIT_AURAplayer")
client.Die()
assert(client.problems[1].step == "Die")
expect("error", "broke on death")
assert(UnitIsDeadOrGhost("player"))
listener:UnregisterAllEvents()
client.Release()
client.Resurrect()

-- Timers.
local ticks, once = 0, 0
local ticker = C_Timer.NewTicker(1, function() ticks = ticks + 1 end)
C_Timer.After(2, function() once = once + 1 end)
client.Advance(3.5)
assert(ticks == 3 and once == 1, ticks .. " ticks")
ticker:Cancel()
client.Advance(3)
assert(ticks == 3 and once == 1)

-- Actions that need a click.
local used = 0
RunMacroText = function() used = used + 1 end
client.WrapGlobals({ "RunMacroText" }, function(call)
    if not client.world.hardware then client.Report("blocked", call); return true end
end)
RunMacroText("/use 13")
expect("blocked", "RunMacroText")
local clicker = CreateFrame("Button")
clicker:SetScript("OnClick", function() RunMacroText("/use 13") end)
wow.Click(clicker)
assert(used == 1)
client.AssertClean()

print("client ok")
