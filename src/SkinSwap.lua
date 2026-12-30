local addonName, ns = ...
local HC = ns.HammerCore

-- Changes the painted theme on the spot.  WoW can't destroy a frame, so each
-- theme gets its own settings window and pop-ups, built the first time it's
-- picked and kept for the next.  A swap puts away the pieces one theme uses
-- and brings back, or builds, the other's.
--
-- A page that keeps its own handles on what it built can set
-- `panel.hcRestore = function() ... end` to pick them up again when its
-- window comes back.

local Swap = { kept = {} }
HC.Skin.Swap = Swap

-- Everything that belongs to one theme's window.  `fresh` lists the fields
-- that start as an empty table rather than nothing.
local function windowSlots()
    return {
        { owner = HC.Settings, fields = { "window", "host", "rail", "header", "headerWidth", "toolRight", "toolTop",
            "order", "dividers", "railButton", "errors", "themeSelect", "pageTitle", "pageDescription",
            "profileTag", "scaleValue", "headerAction", "scaleSlider", "tabButtons", "tabBar", "versionText",
            "linkButtons", "footer", "reloadButton", "closeButton", "searchBox", "searchResults",
            "searchDismiss" }, fresh = { "buttons", "pages" } },
        { owner = HC.Skin, fields = { "tabLight", "menuLight", "front", "back" } },
        { owner = HC.Pages, fields = { "whatsNewButton", "aboutIcon", "NextTip", "Apply", "quizButton",
            "whatsNewCards" } },
        { owner = HC.MoreAddons, fields = { "cards", "banner" } },
    }
end

local function popupSlots()
    return {
        { owner = HC.Menu, fields = { "frame", "dismiss" }, fresh = { "items", "rules" } },
        { owner = HC.Dialog, fields = { "frame" } },
        { owner = HC.Copy, fields = { "frame" } },
        { owner = HC.WhatsNew, fields = { "frame" } },
        { owner = HC.Bindings and HC.Bindings.Capture, fields = { "frame" } },
        { owner = HC.Quiz, fields = { "frame" } },
        { owner = HC.Welcome, fields = { "frame" } },
    }
end

-- ── The addon's own windows ────────────────────────────────────────────────
-- An addon registers each window it draws with the theme:
--     HC.Skin.Own({ owner = Preview, fields = { "window", "dock" }, fresh = { "icons" },
--         shown = function() return Preview:IsShown() end,
--         hide = function() ... end, show = function() ... end,
--         busy = function() return InCombatLockdown() end })
-- `fields` are the handles its Create fills in and checks; clearing them makes
-- the next `show` build the new theme's window.  While `busy` says so, an open
-- window keeps its look; call `HC.Skin.CatchUp(owner)` at the top of Create so
-- it changes the next time it opens.
local owned = {}

function HC.Skin.Own(slot)
    owned[#owned + 1] = slot
    return slot
end

-- Puts away what `owner` holds and brings back what it had under `key`.
local function exchange(slot, from, key)
    local owner = slot.owner
    if not owner then return end
    local kept = Swap.kept[owner] or {}
    Swap.kept[owner] = kept
    local current = {}
    for _, field in ipairs(slot.fields) do current[field] = owner[field] end
    for _, field in ipairs(slot.fresh or {}) do current[field] = owner[field] end
    -- A pop-up that sat out the last swap still belongs to an older theme.
    kept[kept.current or from] = current
    kept.current = key
    local back = kept[key] or {}
    for _, field in ipairs(slot.fields) do owner[field] = back[field] end
    for _, field in ipairs(slot.fresh or {}) do owner[field] = back[field] or {} end
    -- Escape finds windows by name, and every theme's share one.
    for _, field in ipairs(slot.fields) do
        local frame = back[field]
        if type(frame) == "table" and frame.IsShown and frame.GetName then HC.NameFrame(frame) end
    end
end

local function shown(owner)
    return owner and owner.frame and owner.frame:IsShown() or false
end

-- The welcome tour and the quiz keep their place, and their look, while
-- they're open.  A tour that combat has hidden is still open: it comes back.
local function popupBusy(owner)
    if owner == HC.Welcome and owner.resume then return true end
    return (owner == HC.Welcome or owner == HC.Quiz) and shown(owner)
end

local function exchangePopups(from, key)
    for _, slot in ipairs(popupSlots()) do
        if popupBusy(slot.owner) then
            local kept = Swap.kept[slot.owner] or {}
            Swap.kept[slot.owner] = kept
            kept.current = kept.current or from
        else
            exchange(slot, from, key)
        end
    end
end

local function exchangeWindow(from, key)
    for _, slot in ipairs(windowSlots()) do exchange(slot, from, key) end
end

local function exchangeOwned(slot, from, key)
    local kept = Swap.kept[slot.owner] or {}
    Swap.kept[slot.owner] = kept
    kept.current = kept.current or from
    if kept.current == key or (slot.busy and slot.busy()) then return end
    if slot.shown and slot.shown() and slot.hide then slot.hide() end
    exchange(slot, from, key)
end

-- The windows to put back up after a swap: those that are open now, and
-- aren't keeping their look.
local function openOwned()
    local open = {}
    for _, slot in ipairs(owned) do
        if slot.show and slot.shown and slot.shown() and not (slot.busy and slot.busy()) then
            open[#open + 1] = slot.show
        end
    end
    return open
end

-- Brings a window that sat out a swap up to the theme in use, before it's
-- shown: one of the addon's, or HammerCore's own tour and quiz.
function HC.Skin.CatchUp(owner)
    if not HC.Skin.Offered() then return end
    local kept, key = Swap.kept[owner], HC.Skin.Key()
    if kept and kept.current and kept.current ~= key and not popupBusy(owner) then
        for _, slot in ipairs(popupSlots()) do
            if slot.owner == owner then exchange(slot, kept.current, key) end
        end
    end
    for _, slot in ipairs(owned) do
        if slot.owner == owner and Swap.kept[owner] then
            exchangeOwned(slot, HC.Skin.Key(), HC.Skin.Key())
        end
    end
end

local function closePopups()
    if HC.Menu then HC.Menu:Close() end
    if HC.Dialog then HC.Dialog:Dismiss() end
    local capture = HC.Bindings and HC.Bindings.Capture
    if capture and capture:IsActive() then capture:Stop() end
    if shown(HC.Copy) then HC.Copy.frame:Hide() end
    local pulser = HC.Settings.pulser
    if pulser.row then pulser.row.hcPulse:Hide() end
    pulser.row = nil
    pulser:Hide()
end

local function scrollOf(page)
    local body = page and page.bodies and page.bodies[page.selectedTab]
    return body and body.scroll
end

local function restore(page)
    local panels = { page.pinned }
    for _, body in pairs(page.bodies or {}) do panels[#panels + 1] = body.content end
    for _, panel in pairs(panels) do
        if panel.hcRestore then panel.hcRestore() end
    end
end

-- Catches a kept window up with everything that changed while it was away.
local function catchUp(settings)
    local state = HC.State()
    local point = state.settingsPoint or { "CENTER", "CENTER", 0, 0 }
    settings.window:ClearAllPoints()
    settings.window:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    if settings.scaleSlider then settings.scaleSlider:SetValue((tonumber(state.settingsScale) or 1) * 100) end
    settings:ApplyScale()
    settings:RefreshFooter()
    settings:RefreshSearch()
    settings.reloadButton:SetShown(settings.reloadReason ~= nil)
    if settings.themeSelect then settings.themeSelect:SetText(HC.Skin.Label(HC.Skin.Using())) end
    for _, page in pairs(settings.pages) do restore(page) end
    -- Search reads pages that aren't showing, so they all need it.
    for _, page in pairs(settings.pages) do
        if page.hcRefreshAll then page.hcRefreshAll() end
    end
end

-- Shows `key`, on the same page, tab and scroll position.  Returns false and
-- why when that theme's window can't be built; the old one stays.
function Swap.To(key)
    local Skin, settings = HC.Skin, HC.Settings
    local from = Skin.Key()
    if key == from then return true end
    local old = settings.window
    local open = old and old:IsShown()
    local news = shown(HC.WhatsNew) and HC.WhatsNew.frame.sections
    local oldPages, selected = settings.pages, settings.selected
    local scroll = scrollOf(oldPages[selected])
    local offset = scroll and scroll:GetVerticalScroll() or 0

    -- Closing settings can close an addon's window too, so look first.
    local reopen = openOwned()

    closePopups()
    if news then HC.WhatsNew:Hide() end
    -- Hidden while it's still the current window, so its own tidying up runs
    -- on its own pieces.
    if old then old:Hide() end

    exchangePopups(from, key)
    Skin.latched = key
    -- An addon's windows are swapped before settings is rebuilt and shown
    -- again after, so they can dock to the new one.
    for _, slot in ipairs(owned) do exchangeOwned(slot, from, key) end
    if not old then
        for _, show in ipairs(reopen) do show() end
        return true
    end
    exchangeWindow(from, key)

    local ok, err = pcall(function()
        if settings.window then catchUp(settings) else settings:Create() end
        for name, page in pairs(settings.pages) do
            local tab = oldPages[name] and oldPages[name].selectedTab
            if tab and page.bodies[tab] then page.selectedTab = tab end
        end
    end)
    if not ok then
        local half = settings.window or _G[old:GetName()]
        if half and half ~= old then half:Hide() end
        exchangeWindow(key, from)
        exchangePopups(key, from)
        for _, slot in ipairs(owned) do exchangeOwned(slot, key, from) end
        -- Half a window is no use later either.
        for _, slot in ipairs(windowSlots()) do
            if slot.owner then Swap.kept[slot.owner][key] = nil end
        end
        Skin.latched = from
        HC.NameFrame(old)
    end

    if open then
        settings.selected = selected
        settings.window:Show()
        settings.window:Raise()
        local target = scrollOf(settings.pages[selected])
        if target then
            target:SetVerticalScroll(offset)
            -- A new page learns how far it scrolls once it has been drawn.
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    target:SetVerticalScroll(math.min(offset, target:GetVerticalScrollRange() or 0))
                end)
            end
        end
    end
    for _, show in ipairs(reopen) do show() end
    if news then HC.WhatsNew:ShowSections(news) end
    return ok, err
end
