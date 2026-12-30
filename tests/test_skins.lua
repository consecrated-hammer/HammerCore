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
equal(#addon({}, OFFER).Skin.ORDER, 12, "twelve themes")
equal(table.concat(addon({}, OFFER).Skin.ORDER, " ", 1, 4), "plain ivy moonwell stable", "in the order the dropdown lists them")
for _, key in ipairs(addon({}, OFFER).Skin.ORDER) do
    local HC = addon({ hammerCore = { skin = key } }, OFFER)
    local settings = open(HC)
    equal(HC.Skin.Key(), key, key .. " is latched")
    equal(HC.Theme.Skin() ~= nil, key ~= "plain", key .. " is painted unless it's plain")
    equal(settings.themeSelect.text, HC.Skin.Label(key), key .. " shows in the dropdown")
    equal(settings.reloadButton:IsShown(), false, key .. " needs no reload to begin with")
end

-- The same controls sit on the same spot in every theme.
do
    local function gaps(key)
        local settings = open(addon({ hammerCore = { skin = key } }, OFFER))
        local window, found = settings.window, {}
        local function note(name, frame, band, right)
            local at = { frame:GetPoint(1) }
            local point, x, y = at[1], at[#at - 1], at[#at]
            -- Plain bands stop a pixel short of the window's edge.
            local rim = key == "plain" and 1 or 0
            if band == "header" then x, y = x - rim, y - rim
            elseif right then x, y = x - rim, y * 2 + rim * 2
            else x, y = x + rim * 2, y * 2 + rim * 2 end
            found[#found + 1] = name .. " " .. point .. " " .. x .. " " .. y
        end
        found[1] = "window " .. window:GetWidth() .. " " .. window:GetHeight()
        note("x", settings.closeCross, "header")
        note("search", settings.searchBox, "header")
        note("version", settings.versionText, "footer")
        note("close", settings.closeButton, "footer", true)
        found[#found + 1] = settings.closeCross:GetWidth() .. " " .. settings.searchBox:GetWidth()
        return table.concat(found, ", ")
    end
    local plain = gaps("plain")
    for _, key in ipairs(addon({}, OFFER).Skin.ORDER) do equal(gaps(key), plain, key .. " keeps the controls in place") end
end

-- The default applies until the player picks, and covers a theme that's gone.
equal(addon({}, OFFER).Skin.Chosen(), "stable", "the addon's default")
equal(addon({ hammerCore = { skin = "tinfoil" } }, OFFER).Skin.Chosen(), "stable", "an unknown theme is the default")
equal(addon({}, { default = "tinfoil" }).Skin.Chosen(), "plain", "an unknown default is plain")

-- On Forever it follows the character's race until then, and there's a way back.
do
    local real, project, mainline = UnitRace, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE
    WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1
    UnitRace = function() return "Orc", "Orc" end
    local retail = open(addon({}, { default = "ivy" }))
    equal(retail.themeSelect.text, "Ivy", "Retail starts on the default")
    local choices = addon({}, OFFER).Skin.Choices()
    equal(#choices, 13, "every theme and Random")
    equal(choices[1], "random", "and doesn't offer to match")
    WOW_PROJECT_ID = 99
    local function race(name) UnitRace = function() return name, name end end
    for name, key in pairs({ NightElf = "moonwell", Human = "castle", Orc = "tusk", Scourge = "crypt",
        Dwarf = "forge", Tauren = "totem", Skyborne = "zephyr", Gnome = "cog", Troll = "voodoo", Pandaren = "ivy" }) do
        local HC = addon({}, { default = "ivy" })
        race(name)
        equal(HC.Skin.Chosen(), key, name)
    end
    for name, key in pairs(addon({}, OFFER).Skin.RACES) do
        equal(addon({}, OFFER).SkinArt[key] ~= nil, true, name .. " has a real theme")
    end
    local saved = {}
    local HC = addon(saved, { default = "ivy" })
    race("Scourge")
    local settings = open(HC)
    equal(settings.themeSelect.text, "Match race", "the dropdown says so")
    equal(table.concat(HC.Skin.Choices(), " ", 1, 3), "race random plain", "it's listed first")
    HC.Skin.Choose("castle")
    equal(HC.Skin.Key(), "castle", "a pick wins")
    equal(settings.themeSelect.text, "Castle", "and is named")
    race("Orc")
    equal(HC.Skin.Chosen(), "castle", "on every character")
    HC.Skin.Choose("race")
    equal(saved.hammerCore.skin, nil, "going back forgets the pick")
    equal(HC.Skin.Key(), "tusk", "and matches the race")
    UnitRace, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = real, project, mainline
end

-- Random is a different painted theme each time settings opens, and only then.
do
    local saved = {}
    local HC = addon(saved, OFFER)
    local settings = open(HC)
    equal(HC.Skin.Choose("random"), true, "Random can be picked")
    equal(saved.hammerCore.skin, "random", "and is saved")
    equal(settings.themeSelect.text, "Random", "the dropdown says Random")
    equal(HC.Skin.Key() ~= "stable", true, "it changes straight away")
    local seen, last = {}, HC.Skin.Key()
    for _ = 1, 120 do
        settings:Show("General")
        equal(HC.Skin.Key(), last, "an open window keeps its theme")
        equal(HC.Skin.Chosen(), last, "whoever asks")
        settings:Hide()
        equal(HC.Skin.Key(), last, "closing changes nothing")
        settings:Show("General")
        local key = HC.Skin.Key()
        equal(key ~= last, true, "opening never repeats the last one")
        equal(key ~= "plain", true, "or lands on Plain")
        equal(settings.window:IsShown(), true, key .. " is showing")
        equal(settings.selected, "General", "on the page asked for")
        equal(settings.themeSelect.text, "Random", "still set to Random")
        equal(next(settings.errors), nil, key .. " built every page")
        seen[key], last = true, key
    end
    for _, key in ipairs(HC.Skin.ORDER) do equal(seen[key] or false, key ~= "plain", key .. " in the draw") end

    settings:Hide()
    local cancelled = false
    HC.Dialog:Confirm({ text = "Sure?", onCancel = function() cancelled = true end })
    settings:Show("General")
    equal(HC.Skin.Key(), last, "an open question holds the theme")
    equal(HC.Dialog:IsShown() and not cancelled, true, "and stays up")
    HC.Dialog:Dismiss()

    settings:Hide()
    local real = HC.Skin.Swap.To
    HC.Skin.Swap.To = function() return false, "no art" end
    settings:Show("General")
    equal(settings.window:IsShown(), true, "a theme that won't build doesn't stop settings opening")
    equal(HC.Skin.Chosen(), last, "in the one before")
    HC.Skin.Swap.To = real

    HC.Skin.Choose("forge")
    settings:Hide()
    settings:Show("General")
    equal(HC.Skin.Key(), "forge", "picking a theme stops the draw")

    local later = addon({ hammerCore = { skin = "random" } }, OFFER)
    local first = later.Skin.Chosen()
    open(later)
    equal(later.Skin.Key(), first, "the first window matches anything already on screen")
end

-- An addon's own windows change with the settings window.
do
    local saved, busy, built = {}, false, 0
    local HC = addon(saved, OFFER)
    local Preview = { icons = {} }
    function Preview:Create()
        HC.Skin.CatchUp(self)
        if self.window then return end
        built = built + 1
        self.window = CreateFrame("Frame", "TestPreview", UIParent, "BackdropTemplate")
        self.icons[1] = HC.Skin.Key()
        HC.Theme.Surface(self.window, "outer", "edge")
        HC.Theme.Header(CreateFrame("Frame", nil, self.window))
    end
    function Preview:Show() self:Create(); self.window:Show() end
    HC.Skin.Own({ owner = Preview, fields = { "window" }, fresh = { "icons" },
        shown = function() return Preview.window and Preview.window:IsShown() end,
        hide = function() Preview.window:Hide() end, show = function() Preview:Show() end,
        busy = function() return busy end })
    HC.Skin.Choose("forge")
    equal(built, 0, "nothing is built early")
    HC.Skin.Choose("stable")
    open(HC)
    Preview:Show()
    local first = Preview.window
    HC.Settings.window:HookScript("OnHide", function() if Preview.window then Preview.window:Hide() end end)
    HC.Skin.Choose("forge")
    equal(Preview.window ~= first, true, "it's rebuilt")
    equal(first:IsShown(), false, "the old one is put away")
    equal(Preview.window:IsShown(), true, "and it's open again")
    equal(Preview.icons[1], "forge", "with parts of its own")
    equal(_G.TestPreview, Preview.window, "under its own name")
    HC.Skin.Choose("stable")
    equal(Preview.window, first, "the first one comes back")
    equal(Preview.icons[1], "stable", "with its parts")
    equal(_G.TestPreview, first, "and its name")
    equal(HC.Theme.Opacity(first, 0.5), true, "a painted window fades its board")
    equal(first.hcSkin.board[1].alpha, 0.5, "to what was asked")
    busy = true
    HC.Skin.Choose("forge")
    equal(Preview.window, first, "a busy one keeps its look")
    busy = false
    first:Hide()
    Preview:Show()
    equal(Preview.window ~= first, true, "until it's next opened")
    equal(Preview.icons[1], "forge", "in the theme by then")
    HC.Skin.Choose("plain")
    equal(HC.Theme.Opacity(Preview.window, 0.5), false, "a plain window is the addon's to fade")
end

-- A new choice is saved and shown at once: same page, no reload.
do
    local saved = {}
    local HC = addon(saved, OFFER)
    local settings = open(HC)
    local stable = settings.window
    HC.Skin.Choose("forge")
    equal(saved.hammerCore.skin, "forge", "the choice is saved")
    equal(HC.Skin.Key(), "forge", "and in use")
    equal(settings.window ~= stable, true, "in a window of its own")
    equal(stable:IsShown(), false, "the old one is gone")
    equal(settings.window:IsShown(), true, "the new one is up")
    equal(settings.selected, "General", "on the same page")
    equal(settings.pages.General:IsShown(), true, "which is showing")
    equal(settings.themeSelect.text, "Forge", "the dropdown says so")
    equal(settings.reloadButton:IsShown(), false, "with no Reload UI")
    equal(_G[settings.window:GetName()], settings.window, "Escape closes the new one")
    local forge = settings.window
    HC.Skin.Choose("stable")
    equal(settings.window, stable, "going back reuses the first window")
    equal(stable:IsShown() and not forge:IsShown(), true, "one at a time")
    equal(settings.themeSelect.text, "Stable", "its dropdown caught up")
    equal(_G[stable:GetName()], stable, "Escape follows it back")
    local listed = 0
    for _, name in ipairs(UISpecialFrames) do if name == stable:GetName() then listed = listed + 1 end end
    equal(listed, 1, "Escape lists the window once")
    HC.Skin.Choose("forge")
    equal(settings.window, forge, "and so does going forward")
    equal(addon(saved, OFFER).Skin.Chosen(), "forge", "the choice survives a reload")
end

-- Every theme to every other, plain included, with nothing failing to build.
do
    local HC = addon({}, OFFER)
    local settings = open(HC)
    for _, first in ipairs(HC.Skin.ORDER) do
        for _, second in ipairs(HC.Skin.ORDER) do
            equal(HC.Skin.Choose(first), true, first)
            equal(HC.Skin.Choose(second), true, first .. " to " .. second)
            equal(next(settings.errors), nil, second .. " built every page")
            equal(settings.window:IsShown(), true, second .. " is showing")
        end
    end
end

-- What was going on carries over: tab, position, scale, a reload asked for.
do
    local saved = {}
    local HC = addon(saved, OFFER)
    HC.Settings:NewPage({ name = "Tabbed", tabs = {
        { name = "One", build = function(_, y) return y end },
        { name = "Two", build = function(panel, y)
            panel.hcRestore = function() saved.restored = (saved.restored or 0) + 1 end
            return y
        end },
    } })
    local settings = open(HC)
    settings:Show("Tabbed", "Two")
    HC.Skin.Choose("ivy")
    equal(settings.pages.Tabbed.selectedTab, "Two", "the tab carries over")
    equal(saved.restored, nil, "a new window has nothing to restore")
    settings:Show("Tabbed", "One")
    saved.hammerCore.settingsScale = 0.8
    saved.hammerCore.settingsPoint = { "TOP", "TOP", 5, -6 }
    settings:RequestReload("Something else.")
    HC.Skin.Choose("stable")
    equal(settings.pages.Tabbed.selectedTab, "One", "to a kept window too")
    equal(saved.restored, 1, "whose pages pick up their pieces")
    equal(settings.reloadButton:IsShown(), true, "another setting's reload is still offered")
    equal(settings.scaleValue.text, "80%", "the scale caught up")
    HC.Skin.Choose("forge")
    equal(settings.reloadButton:IsShown(), true, "in a new window as well")
end

-- The smaller windows change too.
do
    local HC = addon({}, OFFER)
    open(HC)
    local menu = HC.Menu:Open({ { text = "One" } }) or HC.Menu.frame
    HC.Copy:Show("Report", "text")
    local copy = HC.Copy.frame
    local cancelled = false
    HC.Dialog:Confirm({ text = "Sure?", onCancel = function() cancelled = true end })
    local dialog = HC.Dialog.frame
    HC.Skin.Choose("castle")
    equal(menu:IsShown() or copy:IsShown() or dialog:IsShown(), false, "open pop-ups close")
    equal(cancelled, false, "without answering for the player")
    HC.Dialog:Confirm({ text = "Sure?" })
    equal(HC.Dialog.frame ~= dialog, true, "the next dialog is new")
    equal(HC.Dialog.frame.hcSkin.key, "castle", "and in the new theme")
    equal(dialog.hcSkin.key, "stable", "the old one keeps its own art")
    equal(_G[dialog:GetName()], HC.Dialog.frame, "Escape finds the one in use")
    HC.Skin.Choose("plain")
    dialog:SetBackdropBorderColor(1, 1, 1, 1)
    dialog.scripts.OnShow(dialog)
    HC.Dialog:Confirm({ text = "Sure?" })
    equal(HC.Dialog.frame.hcSkin, nil, "Plain is plain")
    HC.Skin.Choose("stable")
    HC.Dialog:Confirm({ text = "Sure?" })
    equal(HC.Dialog.frame, dialog, "and the first is used again")
end

-- An open tour or quiz stays as it is, and is put away under its own theme.
do
    local HC = addon({}, OFFER)
    open(HC)
    local tour = HC.Welcome:Create()
    tour:Show()
    HC.Skin.Choose("ivy")
    equal(HC.Welcome.frame, tour, "an open tour stays")
    equal(tour:IsShown(), true, "and stays open")
    tour:Hide()
    HC.Skin.Choose("forge")
    equal(HC.Welcome.frame, nil, "a closed one goes")
    HC.Skin.Choose("stable")
    equal(HC.Welcome.frame, tour, "and returns with its own theme")
end

-- A theme that can't be built leaves the old one up and the choice alone.
do
    local saved = {}
    local HC = addon(saved, OFFER)
    local settings = open(HC)
    local before = settings.window
    local real = HC.Skin.Window
    HC.Skin.Window = function() error("no art") end
    equal(HC.Skin.Choose("tusk"), false, "the failure is reported")
    equal(settings.window, before, "the old window is back")
    equal(before:IsShown(), true, "and showing")
    equal(HC.Skin.Key(), "stable", "in its own theme")
    equal(saved.hammerCore.skin, nil, "the choice wasn't kept")
    equal(_G[before:GetName()], before, "Escape still closes it")
    HC.Skin.Window = real
    equal(HC.Skin.Choose("tusk"), true, "and it can be tried again")
end

-- Picking before the window has ever been built just uses it.
do
    local HC = addon({}, OFFER)
    HC.Skin.Choose("moonwell")
    equal(HC.Settings.window, nil, "nothing is built early")
    open(HC)
    equal(HC.Skin.Key(), "moonwell", "the window comes up in it")
end

-- The painted themes move a little while the window is open, unless that's off.
do
    local moved = 0
    wow.methods.SetVertexOffset = function(_, corner, x, y)
        assert(corner >= 1 and corner <= 4 and math.abs(x) < 4 and math.abs(y) < 4, "a bend stays small")
        if x ~= 0 or y ~= 0 then moved = moved + 1 end
    end
    for _, key in ipairs(addon({}, OFFER).Skin.ORDER) do
        local HC = addon({ hammerCore = { skin = key } }, OFFER)
        open(HC)
        local life = HC.Skin.Life.all[1]
        equal(life ~= nil, key ~= "plain", key .. " moves unless it's plain")
        if life then
            local tick, least, most = life.driver.scripts.OnUpdate, 1, 0
            for _ = 1, 400 do
                tick(life.driver, 0.04)
                for _, glow in ipairs(life.glows) do
                    least, most = math.min(least, glow.texture.alpha), math.max(most, glow.texture.alpha)
                end
                for _, mote in ipairs(life.motes) do
                    assert(mote.alpha >= -0.001 and mote.alpha <= 1, key .. " sparks fade in and out")
                end
            end
            assert(least >= 0 and most <= 1 and most - least > 0.2, key .. " lights rise and fall")
            local before = life.time
            tick(life.driver, 30)
            assert(life.time - before < 0.2, "a long hitch doesn't jump")
        end
    end
    assert(moved > 0, "flames and leaves bend")

    local saved = { hammerCore = { skin = "castle", themeEffects = false } }
    local HC = addon(saved, OFFER)
    open(HC)
    local castle = HC.Skin.Life.all[1]
    equal(castle.driver:IsShown(), false, "off stays off")
    equal(castle.textures[1]:IsShown(), false, "and leaves the still art")
    HC.Skin.Choose("crypt")
    HC.Skin.Life.SetOn(true)
    equal(castle.driver:IsShown(), true, "turning it on reaches every theme built so far")
    equal(HC.Skin.Life.all[2].textures[1]:IsShown(), true, "straight away")
    equal(saved.hammerCore.themeEffects, true, "and is saved")
    HC.Skin.Life.SetOn(false)
    equal(HC.Skin.Life.all[2].driver:IsShown(), false, "and off again")
    wow.methods.SetVertexOffset = nil

    -- Which way a cut-out part points, in degrees from how it was painted.
    local real = wow.methods.SetTexCoord
    wow.methods.SetTexCoord = function(texture, ...)
        texture.coords = { ... }
        if real then return real(texture, ...) end
    end
    local function angle(part)
        local c = part.texture.coords
        return math.deg(math.atan2(-(c[6] - c[2]) * part.h, (c[5] - c[1]) * part.w))
    end
    local LOOSE = { drift = true, rise = true, wisp = true }
    local function near(a, b) return math.abs((a - b + 180) % 360 - 180) < 0.01 end
    local kinds = {}
    for _, key in ipairs({ "cog", "zephyr", "ivy", "moonwell", "voodoo", "totem" }) do
        HC = addon({ hammerCore = { skin = key } }, OFFER)
        open(HC)
        local life = HC.Skin.Life.all[1]
        local range = {}
        for _ = 1, 1500 do
            life.driver.scripts.OnUpdate(life.driver, 0.04)
            for index, part in ipairs(life.parts) do
                local seen, now = range[index] or { 999, -999 }, angle(part)
                range[index] = { math.min(seen[1], now), math.max(seen[2], now) }
                if part.kind == "gear" then
                    assert(near(now, life.time * part.a), "gears turn evenly")
                elseif part.kind == "needle" then
                    assert(math.abs(now) <= 118.01, "the needle stays on its dial")
                elseif part.kind == "swing" then
                    assert(math.abs(now) <= part.a * 1.3, "nothing swings too far")
                end
            end
        end
        for index, part in ipairs(life.parts) do
            kinds[part.kind] = true
            local wide = part.kind == "needle" and 100 or part.kind == "swing" and part.a * 0.7
                or part.kind == "rise" and 8
                or part.kind == "wisp" and part.a == 0 and -1 or 180
            assert(range[index][2] - range[index][1] > wide, key .. " " .. part.kind .. " is easy to see")
        end
        HC.Skin.Life.SetOn(false)
        for _, part in ipairs(life.parts) do
            equal(part.texture:IsShown(), not LOOSE[part.kind], part.kind .. " stays only if it's part of the picture")
            if not LOOSE[part.kind] then
                assert(near(angle(part), part.kind == "needle" and part.a or 0), part.kind .. " goes back to rest")
            end
        end
    end
    assert(kinds.gear and kinds.needle and kinds.swing and kinds.drift and kinds.rise and kinds.wisp, "every kind was tried")

    -- Ivy's leaves pile up, then something clears them.
    HC = addon({ hammerCore = { skin = "ivy" } }, OFFER)
    open(HC)
    local life, H = HC.Skin.Life.all[1], HC.Skin.Life.Heap
    local heap = life.heap
    local tick = life.driver.scripts.OnUpdate
    local function spot(leaf)
        local p = leaf.texture.points[#leaf.texture.points]
        return p[4] + leaf.texture:GetWidth() / 2, -p[5] - heap.y + 17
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
        life.time = round * H.ROUND + 0.1
        tick(life.driver, 0.04)
        local first = heap.leaves[1]
        for _ = 1, 90 do
            tick(life.driver, 0.04)
            local x, y = stem(first)
            assert(math.abs(x - first.vineX) < 0.05 and math.abs(y - first.vineY) < 0.05, "a leaf hangs by its stem")
        end
        life.time = round * H.ROUND + H.FULL - 0.5
        tick(life.driver, 0.04)
        local rest = {}
        for index, leaf in ipairs(heap.leaves) do
            local x, y = spot(leaf)
            rest[index] = { x, y }
            equal(leaf.texture.alpha, 1, "every leaf is in the pile")
            assert(x >= 45 and x <= 175 and y > 480 and y < 580, "and in the hollow")
        end
        for index, leaf in ipairs(heap.leaves) do
            tick(life.driver, 0.04)
            if life.time % H.ROUND > H.FULL then break end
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
        life.time = round * H.ROUND + H.FULL
        while life.time < (round + 1) * H.ROUND - 0.1 do
            tick(life.driver, 0.04)
            for _, leaf in ipairs(heap.leaves) do
                if leaf.texture.alpha > 0.02 then
                    local x, y = spot(leaf)
                    assert(x > 5 and x < 209 and y > 370 and y < 600, name .. " keeps its leaves inside the menu")
                end
            end
            peak = math.max(peak, heap.fox.alpha, heap.caps[1].alpha)
        end
        equal(peak, (name == "fox" or name == "toadstools") and 1 or 0, name .. " brings on only its own")
        for _, leaf in ipairs(heap.leaves) do assert(leaf.texture.alpha < 0.01, name .. " clears them all") end
        assert(heap.fox.alpha == 0 and heap.caps[1].alpha == 0, "and leaves nothing behind")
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
        until heap.down >= H.RIPE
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
        assert(heap.fox.alpha == 0 and heap.caps[1].alpha == 0, "and leaves nothing behind")
    end
    for name in pairs(H.CLEARING) do assert(seen[name], name .. " can be clicked for") end

    HC.Skin.Life.SetOn(false)
    equal(button:IsShown(), false, "off, there's nothing to click")
    equal(heap.leaves[1].texture:IsShown(), false, "off puts the pile away")
    equal(heap.fox:IsShown(), false, "and the fox")
    wow.methods.SetTexCoord = real
    equal(#addon({}, OFFER).Skin.Life.all, 0, "nothing runs before the window is opened")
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
