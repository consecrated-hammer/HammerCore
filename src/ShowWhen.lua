local addonName, ns = ...
local HC = ns.HammerCore
local UI, T = HC.UI, HC.Theme

-- When something shows: one set of conditions, one menu and one set of rules
-- for every addon.
--
-- rules = { match = "ALL" | "ANY", show = { [key] = true }, hide = { [key] = true } }
--   * any Hide that applies wins;
--   * Show ticks in the same group mean "either";
--   * match says whether every group with a Show tick must apply, or any one;
--   * no Show ticks at all means always, apart from the Hides.
--
-- ☠ PROTECTED FRAMES. Only a secure state driver may show or hide one in
--   combat, and a driver understands macro conditionals alone. Conditions
--   with `cond` therefore follow along mid-fight. Those with `test` (where
--   you are, leading, flights) are read while the driver is built, so an
--   addon rebuilds its driver from ShowWhen.Watch, out of combat.
--   Unprotected frames can ask ShowWhen.Matches(rules) at any time.

local ShowWhen = {}
HC.ShowWhen = ShowWhen

local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok or (issecretvalue and (issecretvalue(a) or issecretvalue(b))) then return nil end
    return a, b
end

local function retail() return not WOW_PROJECT_ID or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE end

local function inHousing()
    local api = C_Housing
    if type(api) ~= "table" then return false end
    return ask(api.IsInsideHouseOrPlot) or ask(api.IsOnNeighborhoodMap) or false
end

-- "none" out in the world, else party, raid, pvp, arena or scenario.
local function place()
    local inside, kind = ask(IsInInstance)
    return inside and kind or "none"
end
local function at(kind) return function() return place() == kind end end
local function difficulty(id)
    return function()
        if place() ~= "party" or type(GetInstanceInfo) ~= "function" then return false end
        local ok, _, _, current = pcall(GetInstanceInfo)
        return ok and current == id
    end
end

local function hasFlights() return HC.spec and HC.spec.flights and HC.Flights and true or false end

ShowWhen.GROUPS = { "Combat", "Group", "Place", "You", "Target" }

-- `when` completes "Shows when you're ...". `has` says whether this client,
-- or this addon, can offer the condition.
ShowWhen.CONDITIONS = {
    { key = "inCombat", group = "Combat", label = "In combat", when = "in combat", cond = "combat" },
    { key = "outOfCombat", group = "Combat", label = "Out of combat", when = "out of combat", cond = "nocombat" },

    { key = "solo", group = "Group", label = "Solo", when = "solo", cond = "nogroup" },
    -- ☠ [group:party] alone is also true in a raid.
    { key = "party", group = "Group", label = "Party", when = "in a party", cond = "group:party,nogroup:raid" },
    { key = "raidGroup", group = "Group", label = "Raid group", when = "in a raid group", cond = "group:raid" },
    { key = "leader", group = "Group", label = "Group leader", when = "leading the group",
        test = function() return ask(UnitIsGroupLeader, "player") end },

    { key = "world", group = "Place", label = "Open world", when = "in the open world", hint = "Outside instances and housing.",
        test = function() return place() == "none" and not inHousing() end },
    { key = "resting", group = "Place", label = "Resting", when = "resting", hint = "In an inn or a city.",
        test = function() return ask(IsResting) end },
    { key = "dungeon", group = "Place", label = "Dungeon", when = "in a dungeon", hint = "Any difficulty.", test = at("party") },
    { key = "mythic", group = "Place", label = "Mythic dungeon", when = "in a Mythic dungeon", hint = "Before or without a key.",
        has = retail, test = difficulty(23) },
    { key = "keystone", group = "Place", label = "Mythic+", when = "in Mythic+", hint = "From when the key starts.",
        has = retail, test = difficulty(8) },
    { key = "raid", group = "Place", label = "Raid", when = "in a raid", test = at("raid") },
    { key = "delve", group = "Place", label = "Delve or scenario", when = "in a delve or scenario", has = retail, test = at("scenario") },
    { key = "battleground", group = "Place", label = "Battleground", when = "in a battleground", test = at("pvp") },
    { key = "arena", group = "Place", label = "Arena", when = "in an arena", has = retail, test = at("arena") },
    { key = "housing", group = "Place", label = "Housing", when = "in housing", hint = "Houses, plots and neighbourhoods.",
        has = function() return retail() and type(C_Housing) == "table" end, test = inHousing },

    { key = "mounted", group = "You", label = "Mounted", when = "mounted", cond = "mounted" },
    { key = "notMounted", group = "You", label = "Not mounted", when = "not mounted", cond = "nomounted" },
    { key = "flight", group = "You", label = "On a flight", when = "on a flight", hint = "From takeoff to landing on a flight path.",
        has = hasFlights, test = function() return HC.Flights:Flying() end },
    { key = "vehicle", group = "You", label = "In a vehicle", when = "in a vehicle", hint = "While the vehicle bar is up.", cond = "vehicleui" },
    { key = "petBattle", group = "You", label = "Pet battle", when = "in a pet battle", has = retail, cond = "petbattle" },

    { key = "anyTarget", group = "Target", label = "Any target", when = "targeting something", cond = "@target,exists" },
    { key = "enemy", group = "Target", label = "Enemy target", when = "targeting an enemy", cond = "@target,harm" },
    { key = "friend", group = "Target", label = "Friendly target", when = "targeting a friend", cond = "@target,help" },
    { key = "noTarget", group = "Target", label = "No target", when = "without a target", cond = "@target,noexists" },
}

-- Fills in whatever a saved rules table is missing.
function ShowWhen.Clean(rules)
    if type(rules) ~= "table" then rules = {} end
    if type(rules.show) ~= "table" then rules.show = {} end
    if type(rules.hide) ~= "table" then rules.hide = {} end
    if rules.match ~= "ANY" then rules.match = "ALL" end
    return rules
end

-- The conditions this client can offer, less any keys in `without`.
function ShowWhen.Available(without)
    local list = {}
    for _, condition in ipairs(ShowWhen.CONDITIONS) do
        if (not condition.has or condition.has()) and not (without and without[condition.key]) then
            list[#list + 1] = condition
        end
    end
    return list
end

-- Ticked conditions on one side, as { { condition, ... }, ... } by group.
-- A tick this client can't offer is ignored, since its menu can't show it.
local function ticked(set)
    local groups, byName = {}, {}
    for _, condition in ipairs(ShowWhen.Available()) do
        if set and set[condition.key] then
            local group = byName[condition.group]
            if not group then
                group = {}
                byName[condition.group], groups[#groups + 1] = group, group
            end
            group[#group + 1] = condition
        end
    end
    return groups
end

-- How many groups have a Show tick: match only matters from two.
function ShowWhen.ShowGroups(rules) return #ticked(rules.show) end

-- The state driver for these rules, as things stand now.
function ShowWhen.Driver(rules)
    local clauses = {}
    for _, group in ipairs(ticked(rules.hide)) do
        for _, condition in ipairs(group) do
            if condition.cond then clauses[#clauses + 1] = "[" .. condition.cond .. "] hide"
            elseif condition.test() then return "hide" end
        end
    end
    local function finish(last)
        clauses[#clauses + 1] = last
        return table.concat(clauses, "; ")
    end
    local groups = ticked(rules.show)
    if #groups == 0 then return finish("show") end
    local any = rules.match == "ANY"
    -- Each entry is one way to satisfy the rules, as joined conditionals.
    local ways = any and {} or { "" }
    for _, group in ipairs(groups) do
        local open, conds = false, {}
        for _, condition in ipairs(group) do
            if condition.cond then conds[#conds + 1] = condition.cond
            elseif condition.test() then open = true end
        end
        if any then
            if open then return finish("show") end
            for _, cond in ipairs(conds) do ways[#ways + 1] = cond end
        elseif not open then
            local joined = {}
            for _, way in ipairs(ways) do
                for _, cond in ipairs(conds) do
                    joined[#joined + 1] = way == "" and cond or way .. "," .. cond
                end
            end
            ways = joined
        end
    end
    for _, way in ipairs(ways) do
        if way == "" then return finish("show") end
        clauses[#clauses + 1] = "[" .. way .. "] show"
    end
    return finish("hide")
end

-- Whether the rules say to show right now, for frames that aren't protected.
function ShowWhen.Matches(rules)
    return SecureCmdOptionParse(ShowWhen.Driver(rules)) == "show"
end

-- ── In words ───────────────────────────────────────────────────────────────

local function joined(list, last)
    if #list < 2 then return list[1] or "" end
    return table.concat(list, ", ", 1, #list - 1) .. last .. list[#list]
end

-- "Shows when you're in a dungeon or in a raid, and in combat." and
-- "Hides when you're in Mythic+.", the second nil without any Hides.
function ShowWhen.Sentences(rules)
    local parts, groups = {}, ticked(rules.show)
    for _, group in ipairs(groups) do
        local words = {}
        for _, condition in ipairs(group) do words[#words + 1] = condition.when end
        parts[#parts + 1] = joined(words, " or ")
    end
    local shows
    if #parts > 0 then
        shows = "Shows when you're " .. joined(parts, rules.match == "ANY" and ", or " or ", and ") .. "."
    end
    local words = {}
    for _, group in ipairs(ticked(rules.hide)) do
        for _, condition in ipairs(group) do words[#words + 1] = condition.when end
    end
    return shows, #words > 0 and "Hides when you're " .. joined(words, " or ") .. "." or nil
end

-- Short enough for the menu's button: "Dungeon, Raid, not Mythic+".
local SUMMARY_LENGTH = 32
function ShowWhen.Summary(rules, never)
    if never then return "Never" end
    local function labels(set)
        local list = {}
        for _, group in ipairs(ticked(set)) do
            for _, condition in ipairs(group) do list[#list + 1] = condition.label end
        end
        return list
    end
    local shows, hides = labels(rules.show), labels(rules.hide)
    local first = #shows == 0 and "Always" or table.concat(shows, ", ")
    local last = ""
    if #hides > 0 then
        last = ", not " .. table.concat(hides, " or ")
        if #first + #last > SUMMARY_LENGTH then last = #hides == 1 and ", 1 exception" or (", %d exceptions"):format(#hides) end
    end
    if #first + #last > SUMMARY_LENGTH then first = #shows .. " conditions" end
    return first .. last
end

-- ── Keeping up ─────────────────────────────────────────────────────────────

local watchers, watching, last = {}, nil, nil

local function facts()
    local list = {}
    for _, condition in ipairs(ShowWhen.CONDITIONS) do
        if condition.test then
            list[#list + 1] = (not condition.has or condition.has()) and condition.test() and "1" or "0"
        end
    end
    return table.concat(list)
end

function ShowWhen.Check()
    local now = facts()
    if now == last then return end
    last = now
    for _, fn in ipairs(watchers) do fn() end
end

-- Calls fn when a condition only Lua can see has changed. It may come in
-- combat: the addon defers anything protected, as it does elsewhere.
function ShowWhen.Watch(fn)
    watchers[#watchers + 1] = fn
    if watching then return end
    watching = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
        "PLAYER_UPDATE_RESTING", "PLAYER_DIFFICULTY_CHANGED", "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED",
        "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE", "HOUSE_PLOT_ENTERED", "HOUSE_PLOT_EXITED" }) do
        if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
            watching:RegisterEvent(event)
        end
    end
    watching:SetScript("OnEvent", function(_, event)
        ShowWhen.Check()
        -- The difficulty and the house can settle a moment after the event.
        if event ~= "GROUP_ROSTER_UPDATE" and C_Timer and C_Timer.After then C_Timer.After(1, ShowWhen.Check) end
    end)
    if HC.Flights then
        HC.Flights:OnTakeoff(ShowWhen.Check)
        HC.Flights:OnLanding(ShowWhen.Check)
    end
end

-- ── The menu ───────────────────────────────────────────────────────────────

local ROW_H, LIST_ROWS, MENU_WIDTH, GUTTER = 26, 12, 264, 28

-- spec = {
--   rules = function() return rules end,   saved by the addon, kept Clean
--   changed = function() end,              after any change
--   never = function(value) end,           returns Never; sets it when given a value
--   without = { key = true },              conditions that make no sense here
-- }
-- Returns the button and the y for the next row.
function UI.ShowWhen(panel, label, hint, y, spec, width)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint)
    local button = UI.SelectButton(row, math.min(width or 240, math.floor(row.hcWidth * 0.6)), 28)
    button:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    if row.Title then row.Title:SetPoint("RIGHT", button, "LEFT", -12, 0) end
    local menu, dismiss
    local paints = {}
    local function render() button:SetText(ShowWhen.Summary(spec.rules(), spec.never())) end
    local function refresh()
        render()
        for _, paint in ipairs(paints) do paint() end
    end
    local function change(fn)
        fn(spec.rules())
        spec.changed()
        for _, other in ipairs(panel.hcRefresh or {}) do other() end
        refresh()
    end

    local function tick(parent, text, x, top, wide, get, click, title, tip, dim)
        local item = CreateFrame("Button", nil, parent, "BackdropTemplate")
        item:SetSize(wide, ROW_H - 2)
        item:SetPoint("TOPLEFT", x, top)
        T.Surface(item, T.Quiet("rail"))
        item.check = UI.CheckButton(item)
        item.check:SetPoint("LEFT", text and 8 or (wide - 18) / 2, 0)
        item.check:EnableMouse(false)
        item.check.Text:SetText(text or "")
        item:SetScript("OnClick", function() change(click) end)
        item:HookScript("OnEnter", function(self) self:SetBackdropColor(T.Unpack("menuActive")) end)
        item:HookScript("OnLeave", function(self) self:SetBackdropColor(T.Unpack(T.Quiet("rail"))) end)
        if tip then UI.AttachHint(item, title, tip) end
        paints[#paints + 1] = function()
            item.check:SetChecked(get() and true or false)
            T.Text(item.check.Text, (dim and dim()) and "muted" or "text")
        end
        return item
    end
    local function words(parent, text, point, x, top)
        local heading = UI.FontString(parent, "GameFontDisableSmall", "muted")
        heading:SetPoint(point, x, top)
        heading:SetText(text)
        return heading
    end

    local function build()
        dismiss = CreateFrame("Button", nil, UIParent)
        dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
        dismiss:SetFrameLevel(199)
        dismiss:SetAllPoints(UIParent)
        dismiss:EnableMouse(true)
        menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(200)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        T.Surface(menu, "menu", "menuEdge")
        local inset = UI.MenuInset()
        local wide = math.max(MENU_WIDTH, button:GetWidth())
        local inner = wide - inset * 2
        local half = math.floor(inner / 2)
        local top = -inset
        menu.items = {}
        menu.items.always = tick(menu, "Always", inset, top, half,
            function() return not spec.never() and ShowWhen.ShowGroups(spec.rules()) == 0 end,
            function(rules) spec.never(false); rules.show = {} end,
            "Always", "Clears the Show ticks. Hide ticks still count.")
        -- Never keeps the ticks, and clicking it again brings them back.
        menu.items.never = tick(menu, "Never", inset + half, top, half,
            function() return spec.never() end, function() spec.never(not spec.never()) end,
            "Never", "Keeps your ticks for later. Click again to go back to them.")
        top = top - ROW_H
        local function single() return ShowWhen.ShowGroups(spec.rules()) < 2 end
        menu.items.all = tick(menu, "Match all", inset, top, half,
            function() return spec.rules().match ~= "ANY" end, function(rules) rules.match = "ALL" end,
            "Match all", "Every section with a Show tick has to match, such as in combat and in a dungeon.", single)
        menu.items.any = tick(menu, "Match any", inset + half, top, half,
            function() return spec.rules().match == "ANY" end, function(rules) rules.match = "ANY" end,
            "Match any", "One matching section is enough, such as in combat or in a dungeon.", single)
        top = top - ROW_H - 4

        local scroll = CreateFrame("ScrollFrame", nil, menu, "UIPanelScrollFrameTemplate")
        local content = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(content)
        local listWidth = inner - GUTTER
        words(menu, "Show", "TOPLEFT", inset + 8, top - 3)
        local hide = words(menu, "Hide", "TOP", 0, top - 3)
        hide:ClearAllPoints()
        hide:SetPoint("TOP", menu, "TOPLEFT", inset + listWidth - 20, top - 3)
        top = top - 20
        local down, group = 0, nil
        for _, condition in ipairs(ShowWhen.Available(spec.without)) do
            local key = condition.key
            if condition.group ~= group then
                group = condition.group
                words(content, group, "TOPLEFT", 8, down - 6)
                down = down - 22
            end
            local function side(mine, other)
                return function(rules)
                    spec.never(false)
                    rules[mine][key] = not rules[mine][key] or nil
                    if rules[mine][key] then rules[other][key] = nil end
                end
            end
            local function dim() return spec.never() end
            menu.items[key] = {
                show = tick(content, condition.label, 0, down, listWidth - 42,
                    function() return spec.rules().show[key] end, side("show", "hide"), condition.label, condition.hint, dim),
                hide = tick(content, nil, listWidth - 40, down, 40,
                    function() return spec.rules().hide[key] end, side("hide", "show"), condition.label, "Hide here, whatever else matches.", dim),
            }
            down = down - ROW_H
        end
        local tall = math.min(-down, LIST_ROWS * ROW_H)
        content:SetSize(listWidth, -down)
        scroll:SetPoint("TOPLEFT", inset, top)
        scroll:SetSize(listWidth, tall)
        menu:SetSize(wide, -top + tall + inset)
        menu.scroll = scroll
        menu:SetScript("OnHide", function() dismiss:Hide() end)
        dismiss:SetScript("OnClick", function() menu:Hide() end)
        menu:Hide()
        button.hcMenu = menu
    end
    button:SetScript("OnClick", function(self)
        if not menu then build() end
        if menu:IsShown() then menu:Hide(); return end
        menu:ClearAllPoints()
        menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -5)
        refresh()
        dismiss:Show()
        menu:Show()
    end)
    button:HookScript("OnHide", function() if menu then menu:Hide() end end)
    UI.AttachHint(button, label, hint)
    UI.OnRefresh(panel, render)
    render()
    return button, row.hcNextY
end
