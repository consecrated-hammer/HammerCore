local _, ns = ...
local HC = ns.HammerCore

-- The Themes page: a card for every painted theme, for addons that offer them
-- (spec.skins).  The tabs narrow it to one group.  A random card fades through
-- the themes it draws from, so it looks the same however many there are.

local T, UI, Skin, Pages = HC.Theme, HC.UI, HC.Skin, HC.Pages

local PER_ROW, GAP, RIM = 4, 12, 4
local CAPTION, SHAPE = 27, 0.64 -- SHAPE is a picture's height for its width
local HOLD, FADE = 4, 1.2       -- seconds on each theme, the last of them fading

local function picture(card, level)
    local texture = card:CreateTexture(nil, "ARTWORK", nil, level)
    texture:SetPoint("TOPLEFT", RIM, -RIM)
    texture:SetPoint("BOTTOMRIGHT", -RIM, CAPTION)
    return texture
end

local function paint(texture, key)
    texture:SetTexture(Skin.Media("Thumb.blp", false, key))
end

-- Plain has no art, so its card is a small plain window.
local function plain(card)
    picture(card, 0):SetColorTexture(0.106, 0.098, 0.09, 1)
    local function board(left, right)
        for level, colour in ipairs({ { 0.26, 0.23, 0.2 }, { 0.15, 0.135, 0.12 } }) do
            local texture = card:CreateTexture(nil, "ARTWORK", nil, level)
            texture:SetColorTexture(colour[1], colour[2], colour[3], 1)
            texture:SetPoint("TOPLEFT", left + level, -RIM - 10 - level)
            texture:SetPoint("BOTTOMRIGHT", card, "BOTTOMLEFT", right - level, CAPTION + 10 + level)
        end
    end
    local width = card:GetWidth()
    board(RIM + 10, width * 0.32)
    board(width * 0.32 + 6, width - RIM - 10)
end

local function createCard(panel, key, width)
    local card = CreateFrame("Button", nil, panel, "BackdropTemplate")
    card:SetSize(width, math.floor((width - RIM * 2) * SHAPE) + RIM + CAPTION)
    T.Surface(card, "raised", "edge")
    card.key = key
    local pool = Skin.Pool(key)
    if pool then
        local front, back = picture(card, 1), picture(card, 0)
        local dice = card:CreateTexture(nil, "OVERLAY")
        dice:SetTexture(T.Media("Dice.tga"))
        dice:SetSize(26, 26)
        dice:SetPoint("TOPRIGHT", -RIM - 5, -RIM - 5)
        local drawn
        function card:Draw(now)
            local turn = math.floor(now / HOLD)
            if turn ~= drawn then
                drawn = turn
                self.showing = pool[turn % #pool + 1]
                paint(back, self.showing)
                paint(front, pool[(turn + 1) % #pool + 1])
            end
            front:SetAlpha(math.max(0, (now % HOLD - HOLD + FADE) / FADE))
        end
        card:Draw(0)
    elseif key == Skin.PLAIN then
        plain(card)
    else
        paint(picture(card, 0), key == Skin.MATCH and Skin.ForRace() or key)
    end

    local name = T.Font(UI.FontString(card, "GameFontHighlight"), 13)
    name:SetPoint("BOTTOMLEFT", RIM + 6, 8)
    name:SetText(Skin.Label(key))
    local note = T.Font(UI.FontString(card, "GameFontHighlightSmall", "muted"), 11)
    note:SetPoint("BOTTOMRIGHT", -RIM - 6, 8)
    note:SetPoint("LEFT", name, "RIGHT", 8, 0) -- a long one is cut short, clear of the name
    note:SetJustifyH("RIGHT")
    if note.SetWordWrap then note:SetWordWrap(false) end
    note:SetText(Skin.Note(key) or "")

    -- A gold frame and a tick mark the one in use.
    local badge = T.Icon(card:CreateTexture(nil, "OVERLAY", nil, 1), "Circle.tga", "accent")
    badge:SetSize(24, 24)
    badge:SetPoint("TOPLEFT", RIM + 5, -RIM - 5)
    local tick = T.Icon(card:CreateTexture(nil, "OVERLAY", nil, 2), "Tick.tga")
    tick:SetVertexColor(0.13, 0.09, 0.05)
    tick:SetSize(15, 15)
    tick:SetPoint("CENTER", badge)
    card.tick = tick
    local frame = {}
    for index, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = T.Fill(card:CreateTexture(nil, "OVERLAY"), "accent")
        line:SetPoint(side[1])
        line:SetPoint(side[2])
        if index < 3 then line:SetHeight(2) else line:SetWidth(2) end
        frame[index] = line
    end
    local function refresh()
        card.selected = Skin.Using() == key
        badge:SetShown(card.selected)
        tick:SetShown(card.selected)
        for _, line in ipairs(frame) do line:SetShown(card.selected or card.over or false) end
        for _, line in ipairs(frame) do line:SetAlpha(card.selected and 1 or 0.45) end
        T.Text(name, card.selected and "accent" or "text")
    end
    local function hover(over)
        card.over = over
        refresh()
    end
    card:SetScript("OnEnter", function() hover(true) end)
    card:SetScript("OnLeave", function() hover(false) end)
    -- Changing theme puts this window away under the mouse, with no OnLeave.
    card:SetScript("OnHide", function() hover(false) end)
    card:SetScript("OnClick", function()
        Skin.Choose(key)
        panel.hcRefreshAll()
    end)
    UI.OnRefresh(panel, refresh)
    return card
end

-- Builds the sections `group` names, or every one, and registers the cards for
-- search on the tab that has them all.
local function builder(group)
    return function(panel, y)
        local width = (UI.CONTENT_WIDTH - GAP * (PER_ROW - 1)) / PER_ROW
        local cards = {}
        local owner = panel.hcHeaderOwner or panel
        owner.cards = cards
        for _, section in ipairs(Skin.Sections()) do
            if not group or section.name == group then
                if section.name and not group then _, y = UI.Header(panel, section.name, y) end
                local height
                for index, key in ipairs(section) do
                    local card = createCard(panel, key, width)
                    height = card:GetHeight()
                    local column = (index - 1) % PER_ROW
                    if index > 1 and column == 0 then y = y - height - GAP end
                    card:SetPoint("TOPLEFT", UI.PAD + column * (width + GAP), y)
                    cards[#cards + 1] = card
                    if not group then
                        owner.hcRows = owner.hcRows or {}
                        owner.hcRows[Skin.Label(key)] = card
                    end
                end
                y = y - height - GAP
            end
        end
        local driver = CreateFrame("Frame", nil, panel)
        driver:SetScript("OnUpdate", function()
            if not Skin.Life.On() then return end
            local now = GetTime()
            -- Each a little after the last, so they don't all change at once.
            for index, card in ipairs(cards) do
                if card.Draw then card:Draw(now + index * 1.3) end
            end
        end)
        return y + GAP
    end
end

local tabs = { { name = "All", build = builder() } }
for _, group in ipairs(Skin.GROUPS) do tabs[#tabs + 1] = { name = group.name, build = builder(group.name) } end
tabs[#tabs + 1] = { name = "Seasonal", build = builder("Seasonal") }

Pages.themes = { name = "Themes", group = "reference", standard = true, tabs = tabs,
    description = "How this addon's windows look.", available = Skin.Offered }
Pages.reference[#Pages.reference + 1] = Pages.themes
