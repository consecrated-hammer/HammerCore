package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function open(key)
    wow.Install({ TestAddon = { Version = "1.0.0" } })
    local HC = wow.LoadHammerCore("src", "TestAddon").HammerCore
    local saved = { hammerCore = { skin = key } }
    HC:Init({ name = "TestAddon", command = "testaddon", icon = "icon", skins = { default = "stable" },
        db = function() return saved end })
    HC.Settings:NewPage({ name = "General", description = "The basics." }, function(_, y) return y end)
    HC.Settings:Show("General")
    for page, message in pairs(HC.Settings.errors) do error(page .. ": " .. message, 0) end
    return HC
end

local real = wow.methods.SetTexCoord
wow.methods.SetTexCoord = function(texture, ...)
    texture.coords = { ... }
    if real then return real(texture, ...) end
end

-- Ivy's leaves pile up, then something clears them.
local HC = open("ivy")
local life, H = HC.Skin.Life.all[1], HC.Skin.Life.Heap
local heap = life.heap
local tick = life.driver.scripts.OnUpdate
local function spot(leaf)
    local p = leaf.texture.points[#leaf.texture.points]
    return p[4] + leaf.texture:GetWidth() / 2, -p[5] - heap.y + 17 * heap.plan.size
end
-- Where the end of its stem is, given how it's turned and tipped.
local function stem(leaf)
    local c = leaf.texture.coords
    local a = math.atan2(-(c[6] - c[2]), (c[5] - c[1]) * heap.w / heap.h)
    local x, y = spot(leaf)
    return x + leaf.stemX * math.cos(a) - leaf.stemY * math.sin(a), y + leaf.stemX * math.sin(a) + leaf.stemY * math.cos(a)
end
local seen, count, last = {}, 0, nil
for round = 0, 5 do
    life.time = round == 0 and 0.1 or life.time + 0.2
    tick(life.driver, 0.04)
    local plan, full = heap.plan, heap.began + heap.full
    equal(plan, round == 0 and H.FIRST or H.LATER, "the first round is the quick one")
    equal(heap.full, round == 0 and 40 or 90, "each round takes as long as it should")
    local first = heap.leaves[1]
    for _ = 1, 90 do
        tick(life.driver, 0.04)
        local x, y = stem(first)
        assert(math.abs(x - first.vineX) < 0.05 and math.abs(y - first.vineY) < 0.05, "a leaf hangs by its stem")
    end
    life.time = full - 0.5
    tick(life.driver, 0.04)
    local rest = {}
    for index = plan.count + 1, #heap.leaves do equal(heap.leaves[index].texture.alpha, 0, "spare leaves stay away") end
    for index = 1, plan.count do
        local leaf = heap.leaves[index]
        local x, y = spot(leaf)
        rest[index] = { x, y }
        equal(leaf.texture.alpha, 1, "every leaf is in the pile")
        assert(x >= 45 and x <= 175 and y > 470 and y < 580, "and in the hollow")
    end
    for index = 1, plan.count do
        local leaf = heap.leaves[index]
        tick(life.driver, 0.02)
        if life.time > full then break end
        local x, y = spot(leaf)
        assert(math.abs(x - rest[index][1]) < 0.2 and math.abs(y - rest[index][2]) < 0.2, "a landed leaf stays put")
    end
    local name = heap.clearing
    assert(name ~= last, "never the same thing twice running")
    if round < 5 then
        assert(not seen[name], "each has its turn")
        seen[name], count = true, count + 1
    end
    last = name
    local peak = 0
    life.time = full
    while life.time < full + H.CLEAR - 0.1 do
        tick(life.driver, 0.04)
        for _, leaf in ipairs(heap.leaves) do
            if leaf.texture.alpha > 0.02 then
                local x, y = spot(leaf)
                assert(x > 5 and x < 209 and y > 370 and y < 600, name .. " keeps its leaves inside the menu")
            end
        end
        peak = math.max(peak, heap.chest.alpha, heap.caps[1].alpha)
    end
    equal(peak, (name == "chest" or name == "toadstools") and 1 or 0, name .. " brings on only its own")
    for _, leaf in ipairs(heap.leaves) do assert(leaf.texture.alpha < 0.01, name .. " clears them all") end
    assert(heap.chest.alpha == 0 and heap.caps[1].alpha == 0, "and leaves nothing behind")
end
equal(count, 5, "all five were seen")
-- A third of a pile can be clicked, and goes early.
local button = heap.button
seen, last = {}, heap.clearing
for go = 1, 24 do
    life.time = heap.began + heap.full + H.CLEAR
    tick(life.driver, 0.04)
    -- Every other round is hurried along by clicking.
    local clicks, falling = 0, {}
    repeat
        equal(H.Pop(heap), false, "too small a pile can't be set off")
        if go % 2 == 0 and life.time > heap.began + 1 + clicks * 0.7 then
            clicks = clicks + 1
            button.scripts.OnClick()
            assert(heap.began + heap.full > life.time, "an early click doesn't clear it")
        end
        tick(life.driver, 0.04)
        for index, leaf in ipairs(heap.leaves) do
            local at = leaf.texture.alpha > 0 and { spot(leaf) } or false
            local from = falling[index]
            if from then
                assert(at and math.abs(at[1] - from[1]) < 8 and math.abs(at[2] - from[2]) < 8, "a shaken leaf doesn't jump")
            end
            assert(not at or (at[1] > 8 and at[1] < 206), "a gliding leaf stays inside the menu")
            falling[index] = at
        end
    until heap.down >= heap.plan.ripe
    assert(life.time - heap.began < (go % 2 == 0 and 14 or 50), "ripe well before it's full, and sooner with clicks")
    local before = { spot(heap.leaves[1]) }
    button.scripts.OnEnter()
    for _ = 1, 10 do tick(life.driver, 0.04) end
    local x, y = spot(heap.leaves[1])
    assert(y ~= before[2] and math.abs(y - before[2]) < 2, "it rustles under the mouse")
    button.scripts.OnLeave()
    for _ = 1, 20 do tick(life.driver, 0.04) end
    x, y = spot(heap.leaves[1])
    assert(math.abs(x - before[1]) < 0.2 and math.abs(y - before[2]) < 0.2, "and settles again")
    local name, was = heap.clearing, {}
    assert(name ~= last, "never the same thing twice running, clicked or not")
    last, seen[name] = name, true
    for index, leaf in ipairs(heap.leaves) do was[index] = leaf.texture.alpha > 0 and { spot(leaf) } or false end
    button.scripts.OnClick()
    local gone = heap.full
    button.scripts.OnClick()
    equal(heap.full, gone, "a second click does nothing")
    local start = life.time
    while life.time < start + H.CLEAR - 0.1 do
        tick(life.driver, 0.04)
        for index, leaf in ipairs(heap.leaves) do
            if leaf.texture.alpha > 0.02 then
                assert(was[index], "no new leaves join in")
                x, y = spot(leaf)
                assert(x > 5 and x < 209 and y > 370 and y < 600, name .. " keeps its leaves inside the menu")
                if was[index][1] then
                    assert(math.abs(x - was[index][1]) < 16 and math.abs(y - was[index][2]) < 16, name .. " doesn't jump")
                end
                was[index] = { x, y }
            end
        end
    end
    for _, leaf in ipairs(heap.leaves) do assert(leaf.texture.alpha < 0.01, name .. " clears a small pile") end
    assert(heap.chest.alpha == 0 and heap.caps[1].alpha == 0, "and leaves nothing behind")
end
for name in pairs(H.CLEARING) do assert(seen[name], name .. " can be clicked for") end

HC.Skin.Life.SetOn(false)
equal(button:IsShown(), false, "off, there's nothing to click")
equal(heap.leaves[1].texture:IsShown(), false, "off puts the pile away")
equal(heap.chest:IsShown(), false, "and the chest")

print("test_skin_heap: ok")
