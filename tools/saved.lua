-- Reads one SavedVariables file for mythic.py. The file is Lua, so it runs with
-- no globals: it can only fill in tables.
--
-- saved.lua character <file> <name>  every table filed under that character
-- saved.lua errors <file> <Addon>    BugGrabber's saved errors that mention the addon
local mode, path, wanted = arg[1], arg[2], arg[3]
local env = {}
local chunk, problem = loadfile(path)
if not chunk then io.stderr:write(problem, "\n"); os.exit(1) end
local ok, failure = pcall(setfenv(chunk, env))
if not ok then io.stderr:write(tostring(failure), "\n"); os.exit(1) end

local function sorted(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) == type(b) and type(a) ~= "boolean" then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function show(value, indent)
    for _, key in ipairs(sorted(value)) do
        local item = value[key]
        if type(item) == "table" then
            print(indent .. tostring(key) .. (next(item) == nil and ": empty" or ":"))
            show(item, indent .. "  ")
        else
            print(indent .. tostring(key) .. " = " .. tostring(item))
        end
    end
end

if mode == "character" then
    wanted = wanted:lower()
    local function find(value, trail)
        for _, key in ipairs(sorted(value)) do
            local item = value[key]
            local here = trail == "" and tostring(key) or trail .. " > " .. tostring(key)
            -- "Name", "Name - Realm" and "Realm-Name" all name a character.
            local mine = false
            if type(key) == "string" then
                for part in key:lower():gmatch("[^%s%-%.]+") do mine = mine or part == wanted end
            end
            if mine and type(item) == "table" then
                print("  " .. here .. ":")
                show(item, "    ")
            elseif mine then
                print("  " .. here .. " = " .. tostring(item))
            elseif type(item) == "table" then
                find(item, here)
            end
        end
    end
    find(env, "")
else
    local db = env.BugGrabberDB or {}
    local folder = "addons/" .. wanted:lower() .. "/"
    for _, saved in ipairs(db.errors or {}) do
        local message, stack = tostring(saved.message or ""), tostring(saved.stack or "")
        local text = (message .. "\n" .. stack):lower():gsub("\\", "/")
        -- BugGrabber shortens paths, so "Salve/Core.lua" counts as well.
        if text:find(folder, 1, true) or message:lower():gsub("\\", "/"):find(wanted:lower() .. "/", 1, true)
            or message:find("'" .. wanted .. "'", 1, true) then
            local at = tonumber(saved.time)
            print(("%s  %sx  %s"):format(at and os.date("%Y-%m-%d %H:%M", at) or tostring(saved.time or "?"), tostring(saved.counter or 1), (message:gsub("\n", " "))))
            local lines = 0
            for line in stack:gmatch("[^\n]+") do
                if not line:find("BugGrabber", 1, true) and not line:find("^%[C%]") then
                    lines = lines + 1
                    if lines <= 6 then print("    " .. line) end
                end
            end
        end
    end
end
