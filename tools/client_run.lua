-- Loads one whole addon into the simulated client. Run by client_check.py:
--   lua5.1 client_run.lua <request.lua>
-- Prints one tab-separated record per finding.

local request = dofile(arg[1])
local wow = dofile(request.tests .. "/wow.lua")
local client = dofile(request.tests .. "/client.lua")

local stdout = io.stdout
local function clean(text) return (tostring(text):gsub("[%c]+", " ")) end
local function emit(kind, step, text, trace)
    -- The addon's own line is the useful one: the first in the trace outside HammerCore.
    local own, any
    for path, line in (tostring(text) .. "\n" .. (trace or "")):gmatch("([@%w_%./%-]+%.lua):(%d+)") do
        local file = path:match("@addon/(.+)$")
        if file then
            any = any or (file .. ":" .. line)
            if not file:find("Libs/", 1, true) then own = own or (file .. ":" .. line) end
        end
    end
    stdout:write(table.concat({ kind, step or "", own or any or "", clean((tostring(text):gsub("@addon/", ""))) }, "\t"), "\n")
end

wow.Install(request.metadata)
client.Install(wow, { class = request.class, classID = request.classID, interface = request.interface,
    version = request.version, level = request.level, docs = request.docs, names = request.names })
client.world.knowsSpells = request.knowsSpells
C_AddOns.IsAddOnLoaded = function(name) return name == request.name, name == request.name end
if request.saved then dofile(request.saved) end

-- An addon can fake what it needs, such as another addon it works with.
if request.setup then assert(loadfile(request.setup))(wow, client, request) end

-- ── Load the addon as its TOC does ────────────────────────────────────────

local ns = {}
local function load(path)
    local file = assert(io.open(request.addon .. "/" .. path, "rb"))
    local text = file:read("*a"):gsub("^\239\187\191", "")
    file:close()
    if path:match("%.xml$") then
        local folder = path:match("^(.*/)") or ""
        for kind, target in text:gsub("<!%-%-.-%-%->", ""):gmatch('<(%a+)%s+file="([^"]+)"') do
            if kind == "Script" or kind == "Include" then load(folder .. target:gsub("\\", "/")) end
        end
        return
    end
    local chunk, err = loadstring(text, "@@addon/" .. path)
    if not chunk then client.Report("error", err) return end
    client.Try(chunk, request.name, ns)
end
-- Which of the addon's functions ever ran, so a quiet run can't pass for a good one.
-- The hook is most of a run's time, so only some runs are asked to count.
local ran, counted = {}, {}
if request.count then
    local getinfo = debug.getinfo
    debug.sethook(function()
        local fn = getinfo(2, "f").func
        if counted[fn] then return end
        counted[fn] = true
        local info = getinfo(fn, "S")
        if info.what == "Lua" and info.source:sub(1, 8) == "@@addon/" then
            ran[info.source:sub(9) .. ":" .. info.linedefined] = true
        end
    end, "c")
end
for _, path in ipairs(request.files) do load(path) end

-- ── Saved variables ───────────────────────────────────────────────────────

local function serialise(value, path, depth)
    local kind = client.IsSecret(value) and "secret" or type(value)
    if kind == "number" and value ~= value then return "0/0" end
    if kind == "number" or kind == "boolean" then return tostring(value) end
    if kind == "string" then return ("%q"):format(value) end
    if kind == "table" and depth < 40 then
        local parts = {}
        for key, item in pairs(value) do
            local text = serialise(item, path .. "." .. tostring(key), depth + 1)
            if text and (type(key) == "string" or type(key) == "number") then
                parts[#parts + 1] = "[" .. (type(key) == "number" and tostring(key) or ("%q"):format(key)) .. "]=" .. text
            end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    client.Report("saved", ("%s holds a %s, which the game can't save"):format(path, kind), "")
end

local function save(path)
    local out = assert(io.open(path, "w"))
    for _, name in ipairs(request.savedVariables) do
        local value = rawget(_G, name)
        if value ~= nil then out:write(name, " = ", serialise(value, name, 0) or "nil", "\n") end
    end
    out:close()
end

-- ── Settings ──────────────────────────────────────────────────────────────

local function settings()
    local HC = ns.HammerCore
    if not (HC and HC.Settings and HC.UI) then return end
    client.step = "Settings"
    local UI, register = HC.UI, HC.UI.RegisterRow
    UI.RegisterRow = function(parent, row, label)
        local text = type(label) == "function" and label() or label
        local owner = parent.hcHeaderOwner or parent
        local previous = owner.hcRows and owner.hcRows[text]
        if previous and previous ~= row then client.Report("settings", ("two settings on one page are called %q"):format(tostring(text)), "") end
        row.clientRow = true
        return register(parent, row, label)
    end
    client.Try(function()
        if not HC.Settings:Show() then client.Report("settings", "settings didn't open: " .. wow.LastPrint(), "") end
    end)
    if not HC.Settings.window then return end
    local states = {}
    for _, spec in ipairs(HC.Settings.order or {}) do
        local page = HC.Settings.pages[spec.name]
        for _, tab in ipairs(page and page.tabs or {}) do
            client.Try(HC.Settings.Show, HC.Settings, spec.name, tab)
            client.Advance(0.5)
            local body = page.bodies[tab]
            local where = spec.name .. (#page.tabs > 1 and " > " .. tab or "")
            for label, row in pairs(body and body.hcRows or {}) do
                if type(label) == "string" then
                    local width = rawget(row, "hcWidth")
                    local switch = rawget(row, "hcCheckbox")
                    local text = switch and rawget(switch, "Text") or rawget(row, "Title")
                    if width and type(text) == "table" then
                        local left, right = UI.CELL_INSET or 14, UI.CELL_INSET or 14
                        if row.hcSettingScope == "profile" then left = UI.PROFILE_INSET or 32 end
                        for _, point in ipairs(text.points) do
                            local anchor = point[2]
                            if point[1] == "RIGHT" and type(anchor) == "table" then
                                right = (UI.CELL_INSET or 14) + (anchor.width or 0) + math.abs(tonumber(point[4]) or 0)
                            end
                        end
                        local room, needs = width - left - right, client.TextWidth(label, rawget(text, "template"))
                        if room > 0 and needs > room * 1.04 then
                            client.Report("fit", ("%s: %q needs about %d px and has %d"):format(where, label, needs, room), "")
                        end
                    end
                    if switch then states[#states + 1] = { where = where, page = spec.name, tab = tab, label = label } end
                end
            end
        end
    end
    -- A switch nobody registered can't be found by the settings search.
    for _, frame in ipairs(wow.frames) do
        local text = rawget(frame, "Text")
        if type(text) == "table" and rawget(text, "text") ~= "Mark unread releases" -- HammerCore's own, on What's new
            and rawget(frame, "track") and rawget(frame, "knob") then
            local node, found, inside = frame, false, false
            while node do
                found = found or rawget(node, "clientRow")
                inside = inside or node == HC.Settings.window
                node = rawget(node, "parent")
            end
            local text = rawget(frame, "Text") and rawget(frame.Text, "text")
            if inside and not found and text then client.Report("settings", ("%q isn't in the settings search"):format(text), "") end
        end
    end

    local function switchFor(state)
        local page = HC.Settings.pages[state.page]
        local row = page and page.bodies[state.tab] and page.bodies[state.tab].hcRows[state.label]
        return row and rawget(row, "hcCheckbox")
    end
    table.sort(states, function(a, b) return a.where .. a.label < b.where .. b.label end)
    if request.states then
        -- Second visit, after a reload: every switch should still be as it was left.
        local before = dofile(request.states)
        for _, state in ipairs(states) do
            local switch, was = switchFor(state), before[state.where .. "|" .. state.label]
            if switch and was ~= nil and (switch.checked and true or false) ~= was then
                client.Report("reload", ("%s: %q was %s and came back %s after a reload"):format(state.where, state.label,
                    was and "on" or "off", was and "off" or "on"), "")
            end
        end
        return
    end
    for _, state in ipairs(states) do
        local switch = switchFor(state)
        if switch and switch.scripts.OnClick and rawget(switch, "enabled") ~= false then
            client.step = ("Settings, %s: %s"):format(state.where, state.label)
            client.Try(wow.Click, switch)
            client.Advance(0.25)
        end
    end
    client.step = "Settings"
    client.Advance(2)
    local out = assert(io.open(request.saveStates, "w"))
    out:write("return {\n")
    for _, state in ipairs(states) do
        local switch = switchFor(state)
        if switch then out:write(("[%q]=%s,\n"):format(state.where .. "|" .. state.label, tostring(switch.checked and true or false))) end
    end
    out:write("}\n")
    out:close()
end

-- ── The addon's own windows ───────────────────────────────────────────────

-- Runs its slash commands, then points at and clicks whatever is on screen.
local function windows()
    client.step = "Slash command"
    for name, run in pairs(SlashCmdList) do
        client.step = "Slash command " .. name
        client.Try(run, "", {})
        client.Advance(1)
    end
    local settingsWindow = ns.HammerCore and ns.HammerCore.Settings and ns.HammerCore.Settings.window
    local done = {}
    for _ = 1, 2 do -- the second round reaches what the first one opened
        for index = 1, math.min(#wow.frames, 4000) do
            local frame = wow.frames[index]
            local node, skip = frame, done[frame]
            while node and not skip do skip, node = node == settingsWindow, rawget(node, "parent") end
            if not skip and wow.Visible(frame) then
                done[frame] = true
                client.step = "Pointing and clicking"
                if frame.scripts.OnEnter then client.Try(frame.scripts.OnEnter, frame) end
                if frame.scripts.OnLeave then client.Try(frame.scripts.OnLeave, frame) end
                if frame.scripts.OnClick and rawget(frame, "enabled") ~= false then
                    client.Try(wow.Click, frame, "LeftButton")
                    client.Advance(0.25)
                end
            end
        end
    end
    client.step = nil
end

-- ── Spell lists (spell_check.py) ──────────────────────────────────────────

-- Every table that names a spell, wherever the addon keeps it: in its shared
-- table, or in a local that one of its functions uses.
local CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, DEATHKNIGHT = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, MONK = true, DRUID = true, DEMONHUNTER = true, EVOKER = true }
local function spells()
    local visited, HC = {}, ns.HammerCore
    if HC then visited[HC] = true end
    local function numbers(value)
        if type(value) == "number" then return { value } end
        local list = {}
        if type(value) == "table" then
            for _, item in ipairs(value) do if type(item) == "number" then list[#list + 1] = item end end
        end
        return list
    end
    local function entry(t, class, path)
        local main = rawget(t, "spellID") or rawget(t, "spellIDs") or (class and (rawget(t, "id") or rawget(t, "ids")))
        local ids = numbers(main)
        if #ids == 0 then return end
        for _, id in ipairs(numbers(rawget(t, "ids"))) do ids[#ids + 1] = id end
        local label = rawget(t, "label") or rawget(t, "name")
        local own = rawget(t, "class")
        local ranks = rawget(t, "ids") or rawget(t, "spellIDs")
        stdout:write(table.concat({ "spell", class or (CLASSES[own] and own) or "", table.concat(ids, ","),
            type(label) == "string" and clean(label) or "", clean(path), type(ranks) == "table" and "ranks" or "" }, "\t"), "\n")
    end
    local function walk(value, class, path, depth)
        if depth > 12 or visited[value] then return end
        if type(value) == "table" then
            visited[value] = true
            if rawget(value, "scripts") and rawget(value, "points") then return end -- a frame
            entry(value, class, path)
            for key, item in next, value do
                if type(item) == "table" or type(item) == "function" then
                    walk(item, CLASSES[key] and key or class, path .. "." .. tostring(key), depth + 1)
                end
            end
        elseif type(value) == "function" then
            visited[value] = true
            local source = debug.getinfo(value, "S").source
            if source:sub(1, 8) ~= "@@addon/" or source:find("Libs/", 1, true) then return end
            for index = 1, 60 do
                local name, item = debug.getupvalue(value, index)
                if not name then break end
                if type(item) == "table" or type(item) == "function" then
                    walk(item, class, source:sub(9) .. " " .. name, depth + 1)
                end
            end
        end
    end
    walk(ns, nil, "ns", 0)
end
if request.mode == "spells" then
    client.Login(request.name)
    spells()
    return
end

client.Login(request.name)
if request.mode == "settings" then
    settings()
else
    if not request.saved then windows() end
    client.Lifecycle()
end
if request.save then
    client.Fire("PLAYER_LOGOUT")
    save(request.save)
end

debug.sethook()
for place in pairs(ran) do
    if not place:find("Libs/", 1, true) then stdout:write("ran\t", place, "\n") end
end
for _, problem in ipairs(client.problems) do emit(problem.kind, problem.step, problem.text, problem.trace) end
for _, item in ipairs(client.notes) do
    if item.step ~= "load" then emit("note", item.step, item.text) end
end
stdout:write("done\t", #wow.frames, "\n")
