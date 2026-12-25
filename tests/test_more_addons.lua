package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local DAY = 86400
local LAUNCH = 20000 * DAY -- 2024-10-04

local function addon(name, launched)
    return { name = name, category = "Things", line = name .. " line.", joke = name .. " joke.", tall = 0.8,
        url = "https://example.invalid/" .. name, launched = launched or "2024-01-01", retail = true, forever = true,
        features = { name .. " one", name .. " two", name .. " three" } }
end

-- Opens the page as `host`, with `names` as the ranked list.
local function start(host, names, options)
    options = options or {}
    wow.Install({ [host] = { Version = "1.0.0" } })
    C_Timer = nil
    C_AddOns.DoesAddOnExist = function(name) return options.installed == name end
    GetServerTime = function() return options.now or LAUNCH end
    local ns = wow.LoadHammerCore("src", host)
    local HC = ns.HammerCore
    if names then
        HC.AddonsData = {}
        for index, name in ipairs(names) do
            HC.AddonsData[index] = addon(name, options.launched and options.launched[name])
        end
    end
    local saved = {}
    HC:Init({ name = host, command = host:lower(), db = function() return saved end })
    HC.Settings:NewPage({ name = "General" }, function(_, y) return y end)
    HC:Start()
    HC.Settings:Show("More addons")
    equal(HC.Settings.errors["More addons"], nil, "the page builds")
    return HC
end

local function order(HC)
    local names = { HC.MoreAddons.banner.addon.name }
    for _, card in ipairs(HC.MoreAddons.cards) do names[#names + 1] = card.addon.name end
    return table.concat(names, ",")
end

local function list(count)
    local names = {}
    for index = 1, count do names[index] = "A" .. index end
    return names
end

-- The shipped list: the addon showing the page is left out, and the first of
-- the others is the banner.
do
    local LATER = { now = LAUNCH + 3650 * DAY }
    local HC = start("Buffsmith", nil, LATER)
    equal(#HC.MoreAddons.cards, #HC.AddonsData - 2, "every other addon has a card")
    equal(HC.MoreAddons.banner.addon.name, "Salve", "Salve leads")
    assert(not order(HC):find("Buffsmith", 1, true), "the addon showing the page isn't listed")
    HC = start("Salve", nil, LATER)
    equal(HC.MoreAddons.banner.addon.name, HC.AddonsData[2].name, "inside Salve the next one leads")
    for index, entry in ipairs(HC.AddonsData) do
        for _, name in ipairs({ entry.name, entry.large and entry.name .. "Large" or nil }) do
            assert(io.open("src/Textures/Addons/" .. name .. ".tga", "rb"), name .. " has a logo"):close()
        end
        equal(entry.large == true, index <= 2, "only possible banners ship a large logo")
    end
end

-- New addons lead the cards and carry a tag for 30 days; the banner stays put.
do
    local launched = { A4 = "2024-10-04" }
    local HC = start("Host", list(5), { launched = launched, now = LAUNCH + 29 * DAY })
    equal(order(HC), "A1,A4,A2,A3,A5", "a new addon comes first in the cards")
    assert(HC.MoreAddons.cards[1].new and not HC.MoreAddons.cards[2].new, "only the new one is tagged")
    HC = start("Host", list(5), { launched = launched, now = LAUNCH + 30 * DAY })
    equal(order(HC), "A1,A2,A3,A4,A5", "after 30 days it takes its ranked place")
    equal(HC.MoreAddons.cards[3].new, nil, "and loses the tag")
    HC = start("Host", list(3), { launched = { A1 = "2024-10-04" } })
    equal(HC.MoreAddons.banner.addon.name, "A1", "a new banner stays the banner")
end

-- Six cards fit; more shrink the banner, and a short last row fills the width.
do
    local function shape(count)
        local HC = start("Host", list(count + 1))
        local cards, full = HC.MoreAddons.cards, HC.UI.CONTENT_WIDTH
        equal(#cards, count, count .. " cards")
        return HC, cards, full
    end
    local HC, cards = shape(6)
    local content = HC.Settings.pages["More addons"].bodies["More addons"].content
    -- 720 less the header, footer, borders and body margins.
    assert(content:GetHeight() <= 528, "six cards need no scrolling: " .. content:GetHeight())
    equal(HC.MoreAddons.banner:GetHeight(), 160, "full banner")
    equal(cards[6].wide, false, "no card stretches")
    local full
    HC, cards, full = shape(7)
    equal(HC.MoreAddons.banner:GetHeight(), 140, "smaller banner")
    equal(cards[7]:GetWidth(), full, "one left over fills the row")
    equal(cards[7].wide, true, "and shows both sides")
    HC, cards, full = shape(8)
    equal(cards[8]:GetWidth(), (full - 12) / 2, "two share the row")
    equal(cards[8].wide, false, "and still flip")
    HC, cards, full = shape(9)
    equal(cards[9]:GetWidth(), cards[1]:GetWidth(), "three is a full row")
end

-- Pointing at a card flips it, leaving flips it back, and closing resets it.
do
    local HC = start("Host", list(8))
    local card, wide = HC.MoreAddons.cards[1], HC.MoreAddons.cards[7]
    local function over(target) target.scripts.OnEnter(target) end
    local function run(target)
        for _ = 1, 60 do
            if target.scripts.OnUpdate then target.scripts.OnUpdate(target, 1 / 60) end
        end
    end
    equal(card.flipped, false, "starts on the front")
    over(card); run(card)
    equal(card.flipped, true, "flips under the mouse")
    card.scripts.OnLeave(card); run(card)
    equal(card.flipped, false, "flips back")
    equal(card.scripts.OnUpdate, nil, "and stops updating")
    over(card); run(card)
    card.scripts.OnHide(card)
    equal(card.flipped, false, "closing the window resets it")
    over(wide); run(wide)
    equal(wide.flipped, nil, "a full-width card doesn't flip")
    local banner = HC.MoreAddons.banner
    over(banner); run(banner); banner.scripts.OnLeave(banner); run(banner)
    equal(banner.scripts.OnUpdate, nil, "the banner settles")
end

-- Installed addons say so; every one opens its own link with its own logo.
do
    local HC = start("Host", list(4), { installed = "A2" })
    local cards = HC.MoreAddons.cards
    equal(cards[1].status.text.text, "Installed", "installed card")
    equal(cards[2].status.text.text, "Get it on CurseForge", "missing card")
    wow.Click(cards[1])
    equal(HC.Dialog.current.url, "https://example.invalid/A2", "a card opens its link")
    equal(HC.Dialog.frame.logo.texture, "Interface\\AddOns\\Host\\Libs\\HammerCore\\Textures\\Addons\\A2.tga",
        "with that addon's logo")
    wow.Click(HC.MoreAddons.banner)
    equal(HC.Dialog.current.url, "https://example.invalid/A1", "so does the banner")
    HC.Dialog:Dismiss()
    HC = start("Host", list(4), { installed = "A1" })
    equal(HC.MoreAddons.banner.status.text.text, "Installed", "installed banner")

    -- The name finds the card from settings search.
    local found = HC.Settings:Search("a3")[1]
    equal(found and found.page .. "/" .. found.label, "More addons/A3", "search finds an addon by name")
end

print("more addons tests passed")
