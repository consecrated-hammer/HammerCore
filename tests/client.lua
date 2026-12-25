-- A stricter client on top of wow.lua: secret values, combat protection, real
-- event delivery, timers and a small world an addon can be walked through.
--
--   local wow = dofile("tests/hammercore/wow.lua")
--   wow.Install()
--   local client = dofile("tests/hammercore/client.lua")
--   client.Install(wow, { class = "DRUID" })
--   ... load the addon ...
--   client.Login("MyAddon")
--   client.Lifecycle()
--   client.AssertClean()
--
-- With docs = <Blizzard's API documentation folder> every documented function
-- exists with a default result, and which ones are secret, protected or missing
-- comes from that client. tools/client_check.py runs whole addons that way.
--
-- Two things plain Lua 5.1 can't catch: `if secret then`, and comparing a
-- secret with an ordinary value using == or ~=.

local client = { problems = {}, notes = {}, steps = {}, events = {}, functions = {} }
local wow
local world

-- ── Problems ──────────────────────────────────────────────────────────────

local seen = {}
local function report(kind, text, trace)
    trace = trace or debug.traceback("", 3)
    -- Lua names the type it really is; secrets are the only userdata here.
    text = rawget(_G, "tostring")(text):gsub("userdata", "secret value")
    local key = kind .. text .. trace
    if seen[key] then return end
    seen[key] = true
    client.problems[#client.problems + 1] = { kind = kind, text = text, step = client.step or "load", trace = trace }
end
client.Report = report

local function note(text)
    client.notes[#client.notes + 1] = { text = text, step = client.step or "load" }
end

-- Runs fn and records an error instead of raising it, as the client does for
-- every event handler, script and timer.
function client.Try(fn, ...)
    local args, count = { ... }, select("#", ...)
    return xpcall(function() return fn(unpack(args, 1, count)) end, function(message)
        report("error", message, debug.traceback("", 2))
        return message
    end)
end

function client.AssertClean()
    if #client.problems == 0 then return end
    local lines = {}
    for _, problem in ipairs(client.problems) do
        lines[#lines + 1] = ("%s during %s: %s"):format(problem.kind, problem.step, problem.text)
    end
    error(table.concat(lines, "\n"), 2)
end

-- ── Secret values ─────────────────────────────────────────────────────────

local secretKind = setmetatable({}, { __mode = "k" })
local rawtype, rawtostring = type, tostring
local rawformat, rawconcat = string.format, table.concat

local function isSecret(value) return rawtype(value) == "userdata" and secretKind[value] ~= nil end
client.IsSecret = isSecret

-- Lua only calls __eq when both sides share it, so every secret has this metatable.
local template = newproxy(true)
do
    local meta = getmetatable(template)
    local function refuse(what)
        return function() error("attempt to " .. what .. " a secret value (execution tainted)", 2) end
    end
    for _, name in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm" }) do
        meta[name] = refuse("do arithmetic on")
    end
    meta.__eq, meta.__lt, meta.__le = refuse("compare"), refuse("compare"), refuse("compare")
    meta.__index, meta.__newindex = refuse("index"), refuse("index")
    meta.__len, meta.__call = refuse("measure"), refuse("call")
    meta.__concat = function() return client.Secret("string") end
    meta.__tostring = function() return "<secret>" end
end

-- A value addon code may store, pass on and join to text, and nothing else.
function client.Secret(kind)
    local value = newproxy(template)
    secretKind[value] = kind or "number"
    return value
end

local function installSecrets()
    type = function(...)
        local value = ...
        if select("#", ...) > 0 and isSecret(value) then return secretKind[value] end
        return rawtype(...)
    end
    tostring = function(value)
        if isSecret(value) then return client.Secret("string") end
        return rawtostring(value)
    end
    string.format = function(...)
        for index = 1, select("#", ...) do
            if isSecret((select(index, ...))) then return client.Secret("string") end
        end
        return rawformat(...)
    end
    format = string.format
    issecretvalue = isSecret
    canaccessvalue = function(value) return not isSecret(value) end
    issecrettable = function() return false end
    canaccesstable = function() return true end
    canaccessallvalues = function(...)
        for index = 1, select("#", ...) do if isSecret((select(index, ...))) then return false end end
        return true
    end
    hasanysecretvalues = function(...) return not canaccessallvalues(...) end
    scrubsecretvalues = function(...)
        local values, count = { ... }, select("#", ...)
        for index = 1, count do if isSecret(values[index]) then values[index] = nil end end
        return unpack(values, 1, count)
    end
end

-- ── Protected frames and calls ────────────────────────────────────────────

-- Blizzard's documentation marks these IsProtectedFunction; SetAttribute and
-- the secure handler calls behave the same way.
local PROTECTED = {}
for name in ([[ClearAllPoints Disable Enable RegisterForClicks SetEnabled ClearAttribute ClearAttributes
    EnableKeyboard Hide Lower Raise SetClampedToScreen SetFrameLevel SetFrameStrata SetHitRectInsets SetID
    SetIgnoreParentScale SetScale SetShown SetToplevel Show StartMoving StartSizing StopMovingOrSizing
    EnableMouse EnableMouseMotion EnableMouseWheel SetMouseClickEnabled SetMouseMotionEnabled SetParent
    SetPassThroughButtons SetPropagateMouseClicks SetPropagateMouseMotion AdjustPointsOffset ClearPoint
    SetAllPoints SetHeight SetPoint SetSize SetWidth SetAttribute SetAttributeNoHandler
    Execute WrapScript UnwrapScript SetFrameRef]]):gmatch("%a+") do PROTECTED[name] = true end

-- Calls the client refuses in combat however they're made.
local COMBAT_CALLS = { "SetBinding", "SetBindingClick", "SetBindingSpell", "SetBindingItem", "SetBindingMacro",
    "SetOverrideBinding", "SetOverrideBindingClick", "SetOverrideBindingSpell", "SetOverrideBindingItem",
    "SetOverrideBindingMacro", "ClearOverrideBindings", "SaveBindings", "RegisterStateDriver",
    "UnregisterStateDriver", "RegisterAttributeDriver", "UnregisterAttributeDriver", "RegisterUnitWatch",
    "UnregisterUnitWatch", "CreateMacro", "EditMacro", "DeleteMacro", "SecureHandlerWrapScript",
    "SecureHandlerExecute", "SecureHandlerSetFrameRef" }

-- Calls that need a click or key press behind them.
local HARDWARE_CALLS = { "CastSpell", "CastSpellByName", "CastSpellByID", "UseAction", "UseItemByName", "UseInventoryItem",
    "RunMacro", "RunMacroText", "TargetUnit", "AssistUnit", "FocusUnit", "AttackTarget", "JumpOrAscendStart",
    "C_Container.UseContainerItem", "C_UI.Reload", "ReloadUI", "CopyToClipboard" }

local function blocked(what)
    report("blocked", what .. " is protected here (ADDON_ACTION_BLOCKED)", debug.traceback("", 3))
end

local function isProtected(frame) return rawget(frame, "clientProtected") end

local function protect(frame)
    -- A frame that holds or anchors a protected one is protected too.
    while rawtype(frame) == "table" and frame ~= UIParent and not isProtected(frame) do
        rawset(frame, "clientProtected", true)
        frame = rawget(frame, "parent")
    end
end

local function label(frame)
    -- Addons keep their own things on frames, so these may not be text.
    local name, kind = rawget(frame, "name"), rawget(frame, "template")
    return rawtype(name) == "string" and name or rawtype(kind) == "string" and "a " .. kind or "an unnamed frame"
end

local function installFrames()
    local methods = wow.methods
    for name in pairs(PROTECTED) do
        local original = methods[name] or function() end
        methods[name] = function(self, ...)
            if world.combat and not world.secure and isProtected(self) then
                blocked(label(self) .. ":" .. name .. "()")
                return
            end
            if name == "SetPoint" and isProtected(self) and rawtype((select(2, ...))) == "table" then
                protect((select(2, ...)))
            end
            return original(self, ...)
        end
    end
    function methods:IsProtected() return isProtected(self) and true or false, false end
    function methods:CanChangeAttribute() return not (world.combat and isProtected(self)) end
    function methods:RegisterEvent(event)
        if client.documented and not client.events[event] then
            error(("%s:RegisterEvent(): Attempt to register unknown event \"%s\""):format(label(self), rawtostring(event)), 2)
        end
        if client.events[event] and client.events[event].HasRestrictions then
            blocked(label(self) .. ":RegisterEvent(\"" .. event .. "\")")
            return false
        end
        self.clientEvents = rawget(self, "clientEvents") or {}
        self.clientEvents[event] = true
        return true
    end
    function methods:RegisterUnitEvent(event, ...)
        self:RegisterEvent(event)
        local units = {}
        for index = 1, select("#", ...) do units[(select(index, ...))] = true end
        self.clientEvents[event] = units
        return true
    end
    function methods:UnregisterEvent(event)
        if rawget(self, "clientEvents") then self.clientEvents[event] = nil end
    end
    function methods:UnregisterAllEvents() self.clientEvents = nil end
    function methods:RegisterAllEvents() self.clientAllEvents = true end
    function methods:IsEventRegistered(event)
        return rawget(self, "clientEvents") ~= nil and self.clientEvents[event] ~= nil
    end
    function methods:CreateFontString(name, _, template)
        local text = wow.CreateRegion(self, "FontString")
        text.name, text.template = name, template
        if name then _G[name] = text end
        return text
    end
    function methods:CreateTexture(name)
        local texture = wow.CreateRegion(self, "Texture")
        if name then _G[name] = texture end
        return texture
    end
    function methods:CreateMaskTexture() return wow.CreateRegion(self, "MaskTexture") end
    function methods:GetObjectType() return self.kind end
    function methods:IsObjectType(kind) return self.kind == kind end
    function methods:IsForbidden() return false end
    function methods:SetParent(parent) self.parent = parent end
    function methods:SetChecked(checked) self.checked = checked and true or false end
    function methods:GetChecked() return self.checked end
    function methods:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function methods:SetFont() return true end
    function methods:GetStringWidth() return client.TextWidth(rawget(self, "text"), rawget(self, "template")) end
    methods.GetUnboundedStringWidth = methods.GetStringWidth
    function methods:GetFontString()
        if not rawget(self, "clientText") then rawset(self, "clientText", self:CreateFontString()) end
        return self.clientText
    end
    function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
    function methods:GetMinMaxValues() return self.low or 0, self.high or 1 end
    function methods:SetScrollChild(child) self.scrollChild = child end
    function methods:GetScrollChild() return self.scrollChild end
    function methods:GetRect() return 0, 0, self.width or 0, self.height or 0 end
    function methods:GetFrameRef() end
    function methods:NumLines() return 0 end
    function methods:IsVisible() return wow.Visible(self) end
    -- Numbers the client always returns, so arithmetic on them works.
    for _, name in ipairs({ "GetHorizontalScroll", "GetHorizontalScrollRange", "GetValueStep", "GetCursorPosition",
        "GetNumLetters", "GetSpacing", "GetLineHeight", "GetNumLines", "GetRotation", "GetTextHeight" }) do
        methods[name] = methods[name] or function() return 0 end
    end

    local base = wow.CreateFrame
    CreateFrame = function(kind, name, parent, template, id)
        local frame = base(kind, name, parent, template)
        frame.id = id
        if (template or ""):find("Secure") or kind == "SecureActionButton" then protect(frame) end
        return frame
    end
    client.WrapGlobals(COMBAT_CALLS, function(name) if world.combat then blocked(name .. "()"); return true end end)
    client.WrapGlobals(HARDWARE_CALLS, function(name) if not world.hardware then blocked(name .. "()"); return true end end)
    local click = wow.Click
    wow.Click = function(...)
        world.hardware = true
        local ok, err = pcall(click, ...)
        world.hardware = false
        if not ok then error(err, 0) end
    end
end

-- Puts a check in front of functions that exist; refuse(name) true stops the call.
function client.WrapGlobals(names, refuse)
    for _, path in ipairs(names) do
        local owner, name = _G, path
        local space, member = path:match("^(.-)%.(.+)$")
        if space then owner, name = rawget(_G, space), member end
        local original = owner and rawget(owner, name)
        if original then
            owner[name] = function(...) if not refuse(path) then return original(...) end end
        end
    end
end

-- A rough Friz Quadrata width: good enough to spot a label that can't fit.
local SIZES = { GameFontHighlightSmall = 10, GameFontNormalSmall = 10, GameFontDisableSmall = 10,
    GameFontNormalLarge = 16, GameFontHighlightLarge = 16, GameFontNormalHuge = 20 }
function client.TextWidth(text, template)
    if text == nil or isSecret(text) then return 0 end
    text = wow.Plain(text):gsub("|T.-|t", "MM"):gsub("|A.-|a", "MM")
    local units = 0
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if char:match("^[iljtfI.,:;'!| ]$") then units = units + 0.31
        elseif char:match("^[mwMW]$") then units = units + 0.84
        elseif char:match("^%u$") then units = units + 0.66
        else units = units + 0.53 end
    end
    return units * (SIZES[template or ""] or 12)
end

-- ── Blizzard's API documentation ──────────────────────────────────────────

local TEXT = { string = true, cstring = true, stringView = true, WOWGUID = true, textureAtlas = true, UnitToken = true,
    kstringLfgListApplicant = true, UnitName = true, ClubId = true }

local function auto(path)
    return setmetatable({}, { __index = function(t, key)
        local value = auto(path .. "." .. rawtostring(key))
        rawset(t, key, value)
        return value
    end })
end

function client.LoadDocs(files)
    local systems, structures, objects = {}, {}, {}
    local env = setmetatable({ Enum = auto("Enum"), Constants = auto("Constants"),
        APIDocumentation = { AddDocumentationTable = function(_, t) systems[#systems + 1] = t end } }, { __index = _G })
    for _, file in ipairs(files) do
        local chunk = loadfile(file)
        if chunk then
            setfenv(chunk, env)
            pcall(chunk)
        end
    end
    Enum, Constants = {}, {}
    for _, system in ipairs(systems) do
        if system.Type == "ScriptObject" then
            objects[system.Name:gsub("API$", "")] = system.Functions or {}
        end
        for _, t in ipairs(system.Tables or {}) do
            if t.Type == "Enumeration" then
                Enum[t.Name] = Enum[t.Name] or {}
                for _, field in ipairs(t.Fields or {}) do Enum[t.Name][field.Name] = field.EnumValue end
                structures[t.Name] = false
            elseif t.Type == "Constants" then
                Constants[t.Name] = Constants[t.Name] or {}
                for _, value in ipairs(t.Values or {}) do Constants[t.Name][value.Name] = value.Value end
            elseif t.Type == "Structure" then
                structures[t.Name] = t.Fields or {}
            end
        end
        for _, event in ipairs(system.Events or {}) do client.events[event.LiteralName] = event end
    end
    local build
    local function make(kind, secret, depth)
        if objects[kind] then
            local object = {}
            for _, info in ipairs(objects[kind]) do object[info.Name] = build(info.Name, info) end
            return object
        end
        local fields = structures[kind]
        if fields then
            local value = {}
            if depth < 3 then
                for _, field in ipairs(fields) do
                    if not field.Nilable or secret then value[field.Name] = make(field.Type, secret, depth + 1) end
                end
            end
            return value
        end
        if kind == "table" then return {} end
        if kind == "function" then return function() end end
        if secret then return client.Secret(kind == "bool" and "boolean" or TEXT[kind] and "string" or "number") end
        if kind == "bool" then return false end
        if TEXT[kind] or kind:find("string") or kind:find("String") then return "text" end
        if kind == "luaIndex" then return 1 end
        return 0
    end
    build = function(name, info)
        local conditional = info.SecretWhenUnitAuraRestricted or info.SecretWhenUnitIdentityRestricted
            or info.SecretWhenCooldownsRestricted or info.SecretWhenUnitSpellCastRestricted
            or info.SecretWhenUnitPowerRestricted or info.SecretWhenUnitStatsRestricted
            or info.SecretWhenInCombat or info.SecretWhenEncounterEvent
        return function(...)
            local secret = info.SecretReturns or (conditional and world.restricted)
            -- One restricted aura is enough to test with; a list has to end.
            local index = select(2, ...)
            local present = secret and conditional and not (rawtype(index) == "number" and index > 2 and index < 256)
            if info.MayReturnNothing and not present then return end
            local values, count = {}, 0
            for position, result in ipairs(info.Returns or {}) do
                count = position
                if not result.Nilable or present then
                    values[position] = make(result.Type, secret, 0)
                elseif result.Default ~= nil then
                    values[position] = result.Default
                end
            end
            return unpack(values, 1, count)
        end
    end
    for _, system in ipairs(systems) do
        if system.Type == "System" and system.Environment ~= "SecureOnly" then
            for _, info in ipairs(system.Functions or {}) do
                local owner = _G
                if system.Namespace then
                    _G[system.Namespace] = rawget(_G, system.Namespace) or {}
                    owner = _G[system.Namespace]
                end
                if rawget(owner, info.Name) == nil then owner[info.Name] = build(info.Name, info) end
                client.functions[(system.Namespace and system.Namespace .. "." or "") .. info.Name] = true
            end
        end
    end
    client.documented = true
end

-- ── The world ─────────────────────────────────────────────────────────────

local function group(unit)
    local index = rawtype(unit) == "string" and tonumber(unit:match("^party(%d)$") or unit:match("^raid(%d+)$"))
    return index and index <= world.group
end

local function installWorld()
    local function exists(unit)
        return unit == "player" or group(unit) or (unit == "target" and world.target) or false
    end
    local functions = {
        InCombatLockdown = function() return world.combat end,
        UnitAffectingCombat = function(unit) return exists(unit) and world.combat end,
        GetTime = function() return world.time end,
        GetBuildInfo = function() return world.version, "1", "", world.interface end,
        GetLocale = function() return "enUS" end,
        GetRealmName = function() return "Testrealm" end,
        GetNormalizedRealmName = function() return "Testrealm" end,
        UnitExists = exists,
        UnitIsUnit = function(a, b) return a == b end,
        UnitClass = function(unit)
            if not exists(unit) then return end
            return world.class:sub(1, 1) .. world.class:sub(2):lower(), world.class, world.classID
        end,
        UnitClassBase = function() return world.class, world.classID end,
        UnitRace = function() return "Human", "Human", 1 end,
        UnitLevel = function() return world.level end,
        UnitSex = function() return 2 end,
        UnitFactionGroup = function() return "Alliance", "Alliance" end,
        UnitName = function(unit)
            if not exists(unit) then return end
            if world.restricted and unit ~= "player" then return client.Secret("string"), nil end
            return unit == "player" and "Tester" or "Friend", nil
        end,
        UnitGUID = function(unit)
            if not exists(unit) then return end
            if world.restricted and unit ~= "player" then return client.Secret("string") end
            return "Player-1-" .. unit
        end,
        UnitIsPlayer = function(unit) return exists(unit) end,
        UnitIsFriend = function() return true end,
        UnitCanAssist = function(_, unit) return exists(unit) end,
        UnitCanAttack = function() return false end,
        UnitIsConnected = function(unit) return exists(unit) end,
        UnitIsVisible = function(unit) return exists(unit) end,
        UnitInParty = function(unit) return world.group > 0 and exists(unit) end,
        UnitInRaid = function() end,
        UnitIsDead = function() return world.dead and not world.ghost end,
        UnitIsGhost = function() return world.ghost end,
        UnitIsDeadOrGhost = function() return world.dead or world.ghost end,
        UnitOnTaxi = function() return world.taxi end,
        IsFlying = function() return world.flying end,
        IsMounted = function() return world.mounted end,
        IsSwimming = function() return world.swimming end,
        IsSubmerged = function() return world.swimming end,
        IsFalling = function() return false end,
        IsIndoors = function() return world.instance ~= "none" end,
        IsOutdoors = function() return world.instance == "none" end,
        IsFlyableArea = function() return world.instance == "none" end,
        IsPlayerMoving = function() return world.moving end,
        GetUnitSpeed = function() return world.moving and 7 or 0, 7, 7, 4.7 end,
        IsInInstance = function() return world.instance ~= "none", world.instance end,
        GetInstanceInfo = function()
            return world.zone, world.instance, world.instance == "none" and 0 or 1, "", 5, 0, false, world.instance == "none" and 0 or 2771
        end,
        IsInGroup = function() return world.group > 0 end,
        IsInRaid = function() return false end,
        GetNumGroupMembers = function() return world.group > 0 and world.group + 1 or 0 end,
        GetNumSubgroupMembers = function() return world.group end,
        GetZoneText = function() return world.zone end,
        GetRealZoneText = function() return world.zone end,
        GetSubZoneText = function() return "" end,
        GetMinimapZoneText = function() return world.zone end,
        GetShapeshiftForm = function() return world.form end,
        GetNumShapeshiftForms = function() return 0 end,
        IsSpellKnown = function() return world.knowsSpells end,
        IsPlayerSpell = function() return world.knowsSpells end,
        IsSpellKnownOrOverridesKnown = function() return world.knowsSpells end,
        GetFramerate = function() return 60 end,
        IsLoggedIn = function() return world.loggedIn end,
        PlaySound = function(id) note("sound " .. rawtostring(id)); return true, 1 end,
        PlaySoundFile = function(file) note("sound " .. rawtostring(file)); return true, 1 end,
        RaidNotice_AddMessage = function(_, text) note("raid warning " .. rawtostring(text)) end,
        ReloadUI = function() wow.reloads = wow.reloads + 1 end,
        GetCursorPosition = function() return 0, 0 end,
        GetBindingKey = function() end,
        GetScreenWidth = function() return 1920 end,
        GetScreenHeight = function() return 1080 end,
        GetPhysicalScreenSize = function() return 1920, 1080 end,
        debugstack = function() return debug.traceback() end,
        debugprofilestop = function() return world.time * 1000 end,
        UnitSpellHaste = function() return 0 end,
    }
    for name, fn in pairs(functions) do
        -- Only what this client really has; without docs, all of them.
        if client.Exists(name) then _G[name] = fn end
    end
    if client.Exists("C_SpellBook.IsSpellKnown") then
        C_SpellBook = C_SpellBook or {}
        C_SpellBook.IsSpellKnown = function() return world.knowsSpells end
        C_SpellBook.IsSpellInSpellBook = C_SpellBook.IsSpellKnown
        C_SpellBook.IsSpellKnownOrInSpellBook = C_SpellBook.IsSpellKnown
    end
    if rawget(_G, "C_EventUtils") then
        C_EventUtils.IsEventValid = function(event) return not client.documented or client.events[event] ~= nil end
    end
    C_Spell = rawget(_G, "C_Spell") or {}
    C_Spell.GetSpellInfo = function(id)
        return { name = "Spell " .. rawtostring(id), iconID = 134400, originalIconID = 134400, castTime = 0,
            minRange = 0, maxRange = 40, spellID = tonumber(id) or 1 }
    end
    C_Spell.GetSpellName = function(id) return "Spell " .. rawtostring(id) end
    C_Spell.GetSpellTexture = function() return 134400, 134400 end
    C_Spell.DoesSpellExist = function() return true end
    -- The client hands these over as plain Lua, so the documentation has none.
    securecallfunction = function(fn, ...) return fn(...) end
    securecall = function(fn, ...) if rawtype(fn) == "string" then fn = _G[fn] end; return fn(...) end
    geterrorhandler = function() return function(message) report("error", message, debug.traceback("", 2)) end end
    seterrorhandler = function() end
    CallErrorHandler = function(message) report("error", message, debug.traceback("", 2)); return message end
    issecurevariable = function() return true end
    hooksecurefunc = function(owner, name, hook)
        if rawtype(owner) == "string" then owner, name, hook = _G, owner, name end
        local original = owner[name]
        if original == nil then error("hooksecurefunc(): " .. rawtostring(name) .. " is not a function", 2) end
        owner[name] = function(...)
            local results, count = { original(...) }, select("#", ...)
            hook(...)
            return unpack(results, 1, math.max(#results, count))
        end
    end
    strsplit = function(separator, text, limit)
        local parts = {}
        while text do
            local at = text:find("[" .. separator:gsub("%W", "%%%0") .. "]")
            if not at or (limit and #parts + 1 >= limit) then parts[#parts + 1] = text; break end
            parts[#parts + 1], text = text:sub(1, at - 1), text:sub(at + 1)
        end
        return unpack(parts)
    end
    strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
    strjoin = function(separator, ...) return rawconcat({ ... }, separator) end
    strsplittable = function(...) return { strsplit(...) } end
    tContains = function(t, item) for _, value in pairs(t) do if value == item then return true end end return false end
    tInvert = function(t) local out = {}; for key, value in pairs(t) do out[value] = key end return out end
    CopyTable = function(t)
        local out = {}
        for key, value in pairs(t) do out[key] = rawtype(value) == "table" and CopyTable(value) or value end
        return out
    end
    Mixin = function(object, ...)
        for index = 1, select("#", ...) do for key, value in pairs((select(index, ...))) do object[key] = value end end
        return object
    end
    CreateFromMixins = function(...) return Mixin({}, ...) end
    Clamp = function(value, low, high) return math.max(low, math.min(high, value)) end
    Round = function(value) return math.floor(value + 0.5) end
    time, date = os.time, os.date
    floor, ceil, abs, max, min, mod = math.floor, math.ceil, math.abs, math.max, math.min, math.fmod
    random, sqrt, sin, cos, rad = math.random, math.sqrt, math.sin, math.cos, math.rad
    sort, getn = table.sort, table.getn
    GetTimePreciseSec = function() return world.time end
    nop = function() end
    bit = rawget(_G, "bit") or {
        band = function(a, b)
            local out, place = 0, 1
            while a > 0 and b > 0 do
                if a % 2 == 1 and b % 2 == 1 then out = out + place end
                a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
            end
            return out
        end,
        bor = function(a, b)
            local out, place = 0, 1
            while a > 0 or b > 0 do
                if a % 2 == 1 or b % 2 == 1 then out = out + place end
                a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
            end
            return out
        end,
    }
    CreateColor = function(r, g, b, a)
        return { r = r, g = g, b = b, a = a, GetRGB = function() return r, g, b end,
            GetRGBA = function() return r, g, b, a end,
            WrapTextInColorCode = function(_, text) return text end, GenerateHexColor = function() return "ffffffff" end }
    end
    RAID_CLASS_COLORS = setmetatable({}, { __index = function() return CreateColor(1, 1, 1, 1) end })
    NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR = CreateColor(1, 0.8, 0), CreateColor(1, 1, 1)
    DEFAULT_CHAT_FRAME = wow.CreateFrame("Frame", "ChatFrame1")
    DEFAULT_CHAT_FRAME.AddMessage = function(_, text) print(text) end
    UIErrorsFrame = wow.CreateFrame("Frame", "UIErrorsFrame")
    WorldFrame = wow.CreateFrame("Frame", "WorldFrame")
    UIParent:SetSize(1920, 1080)
    EventRegistry = { callbacks = {},
        RegisterCallback = function() end, UnregisterCallback = function() end, TriggerEvent = function() end,
        RegisterFrameEventAndCallback = function(_, event, fn)
            local frame = CreateFrame("Frame")
            frame:RegisterEvent(event)
            frame:SetScript("OnEvent", function(_, _, ...) fn(...) end)
        end }

    local timers = {}
    client.timers = timers
    local function add(delay, fn, every, limit)
        if rawtype(fn) ~= "function" then error("C_Timer needs a function", 3) end
        local timer = { at = world.time + math.max(delay or 0, 0), fn = fn, every = every, left = limit }
        function timer:Cancel() self.cancelled = true end
        function timer:IsCancelled() return self.cancelled or false end
        timers[#timers + 1] = timer
        return timer
    end
    C_Timer = {
        After = function(delay, fn) add(delay, function() fn() end) end,
        NewTimer = function(delay, fn) return add(delay, fn) end,
        NewTicker = function(delay, fn, limit) return add(delay, fn, math.max(delay, 0.01), limit) end,
    }
end

-- Whether this client has a function, such as "C_Spell.GetSpellInfo".
function client.Exists(path)
    if not client.documented then return true end
    return client.functions[path] or (client.names and client.names[path]) or false
end

-- Moves the clock on, running timers and OnUpdate as it goes.
function client.Advance(seconds)
    local stop = world.time + seconds
    while world.time < stop do
        local tick = math.min(0.25, stop - world.time)
        world.time = world.time + tick
        local pending = client.timers
        for index = 1, #pending do
            local timer = pending[index]
            if not timer.cancelled and timer.at <= world.time then
                client.Try(timer.fn, timer)
                if timer.every and not timer.cancelled and (not timer.left or timer.left > 1) then
                    timer.at = world.time + timer.every
                    if timer.left then timer.left = timer.left - 1 end
                else
                    timer.cancelled = true
                end
            end
        end
        for index = #pending, 1, -1 do if pending[index].cancelled then table.remove(pending, index) end end
        for index = 1, #wow.frames do
            local frame = wow.frames[index]
            if frame.scripts.OnUpdate and wow.Visible(frame) then client.Try(frame.scripts.OnUpdate, frame, tick) end
        end
    end
end

function client.Fire(event, ...)
    if client.documented and not client.events[event] then return end -- not on this client
    local unit = ...
    for index = 1, #wow.frames do
        local frame = wow.frames[index]
        local wanted = rawget(frame, "clientEvents") and frame.clientEvents[event]
        if (wanted == true or (wanted and wanted[unit]) or rawget(frame, "clientAllEvents")) and frame.scripts.OnEvent then
            client.Try(frame.scripts.OnEvent, frame, event, ...)
        end
    end
end

-- ── What happens to a player ──────────────────────────────────────────────

local function step(name, fn)
    client.steps[#client.steps + 1] = name
    client[name] = function(...)
        local outer = client.step
        client.step = name
        fn(...)
        client.step = outer
        if client.onStep then client.onStep(name) end
    end
end

local function auras(...)
    for index = 1, select("#", ...) do client.Fire("UNIT_AURA", (select(index, ...)), { isFullUpdate = true }) end
end

function client.Login(addon)
    client.step = "Login"
    client.Fire("ADDON_LOADED", addon)
    client.Fire("VARIABLES_LOADED")
    client.Fire("SPELLS_CHANGED")
    world.loggedIn = true
    client.Fire("PLAYER_LOGIN")
    client.Fire("PLAYER_ENTERING_WORLD", true, false)
    client.Fire("LOADING_SCREEN_DISABLED")
    client.Advance(6)
    client.step = nil
end

step("Zone", function()
    client.Fire("PLAYER_LEAVING_WORLD")
    client.Fire("LOADING_SCREEN_ENABLED")
    world.zone = "Elsewhere"
    auras("player")
    client.Fire("PLAYER_ENTERING_WORLD", false, false)
    client.Fire("ZONE_CHANGED_NEW_AREA")
    client.Fire("LOADING_SCREEN_DISABLED")
    client.Advance(3)
end)
step("JoinGroup", function()
    world.group = 4
    client.Fire("GROUP_JOINED")
    client.Fire("GROUP_ROSTER_UPDATE")
    auras("party1", "party2")
    client.Advance(2)
end)
step("Mount", function()
    world.mounted, world.moving = true, true
    client.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    client.Fire("PLAYER_STARTED_MOVING")
    world.flying = true
    client.Advance(2)
end)
step("Land", function()
    world.mounted, world.flying, world.moving = false, false, false
    client.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    client.Fire("PLAYER_STOPPED_MOVING")
    client.Advance(2)
end)
step("ChangeForm", function()
    world.form = world.form == 0 and 1 or 0
    client.Fire("UPDATE_SHAPESHIFT_FORM")
    client.Fire("UPDATE_SHAPESHIFT_FORMS")
    client.Fire("UPDATE_BONUS_ACTIONBAR")
    auras("player")
    client.Advance(1)
end)
step("EnterDungeon", function()
    world.instance, world.zone = "party", "Test Dungeon"
    client.Fire("PLAYER_LEAVING_WORLD")
    client.Fire("PLAYER_ENTERING_WORLD", false, false)
    client.Fire("ZONE_CHANGED_NEW_AREA")
    client.Advance(3)
end)
step("EnterCombat", function()
    client.Fire("PLAYER_REGEN_DISABLED") -- fires just before the lockdown starts
    world.combat, world.restricted, world.target = true, true, true
    client.Fire("ENCOUNTER_START", 1, "Test Boss", 1, 5)
    client.Fire("PLAYER_TARGET_CHANGED")
    client.Fire("UNIT_HEALTH", "party1")
    client.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1)
    client.Fire("SPELL_UPDATE_COOLDOWN")
    client.Fire("BAG_UPDATE_DELAYED")
    auras("player", "party1", "target")
    client.Advance(3)
end)
step("RosterChangeInCombat", function()
    world.group = 3
    client.Fire("GROUP_ROSTER_UPDATE")
    client.Advance(2)
end)
step("SpellsChangeInCombat", function()
    client.Fire("SPELLS_CHANGED")
    client.Fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
    client.Fire("UPDATE_BINDINGS")
    client.Advance(1)
end)
step("Die", function()
    world.dead = true
    client.Fire("PLAYER_DEAD")
    client.Fire("UNIT_HEALTH", "player")
    auras("player")
    client.Advance(2)
end)
step("LeaveCombat", function()
    client.Fire("ENCOUNTER_END", 1, "Test Boss", 1, 5, 0)
    world.combat, world.restricted, world.target = false, false, false
    client.Fire("PLAYER_REGEN_ENABLED")
    client.Fire("PLAYER_TARGET_CHANGED")
    client.Advance(3)
end)
step("Release", function()
    world.ghost = true
    client.Fire("PLAYER_ALIVE")
    client.Advance(2)
end)
step("Resurrect", function()
    world.dead, world.ghost = false, false
    client.Fire("PLAYER_UNGHOST")
    client.Fire("PLAYER_ALIVE")
    auras("player")
    client.Advance(2)
end)
step("ChangeTalents", function()
    client.Fire("PLAYER_SPECIALIZATION_CHANGED", "player")
    client.Fire("PLAYER_TALENT_UPDATE")
    client.Fire("TRAIT_CONFIG_UPDATED", 1)
    client.Fire("SPELLS_CHANGED")
    client.Fire("PLAYER_LEVEL_UP", world.level)
    client.Advance(2)
end)
step("LeaveGroup", function()
    world.group, world.instance, world.zone = 0, "none", "Outside"
    client.Fire("GROUP_LEFT")
    client.Fire("GROUP_ROSTER_UPDATE")
    client.Fire("PLAYER_ENTERING_WORLD", false, false)
    client.Advance(3)
end)
step("Logout", function()
    client.Fire("PLAYER_LEAVING_WORLD")
    client.Fire("PLAYER_LOGOUT")
end)

-- Every step in order. onStep(name) runs after each, for an addon's own checks.
function client.Lifecycle(onStep)
    client.onStep = onStep
    for _, name in ipairs(client.steps) do client[name]() end
    client.onStep = nil
end

-- options: class, classID, level, interface, version, docs (list of files),
-- names (set of other globals Blizzard's own code uses).
function client.Install(harness, options)
    wow, options = harness, options or {}
    world = { combat = false, restricted = false, dead = false, ghost = false, flying = false, mounted = false,
        moving = false, swimming = false, taxi = false, form = 0, group = 0, instance = "none", zone = "Outside",
        time = 1000, class = options.class or "PALADIN", classID = options.classID or 2, level = options.level or 60,
        interface = options.interface or 120107, version = options.version or "12.1.7", knowsSpells = true,
        loggedIn = false }
    client.world, client.names, client.step = world, options.names, nil
    client.problems, client.notes = {}, {}
    seen = {}
    installSecrets()
    if options.docs then client.LoadDocs(options.docs) end
    installWorld()
    installFrames()
    if options.names then
        -- Blizzard uses these but doesn't document them: callable, with no result.
        setmetatable(_G, { __index = function(_, key)
            if options.names[key] then return function() end end
        end })
    end
    return client
end

return client
