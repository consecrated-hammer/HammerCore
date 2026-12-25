local addonName, ns = ...
local HC = ns.HammerCore
local T, UI, Pages = HC.Theme, HC.UI, HC.Pages

-- The More addons page: every other Consecrated Hammer addon, from the
-- generated list in AddonsData.lua.  The first is a banner; the rest are
-- cards that flip to their joke and features under the mouse.  Clicking one
-- opens its CurseForge link to copy.

local More = {}
HC.MoreAddons = More

More.NEW_DAYS = 30
local GAP = 12
local PER_ROW = 3
-- Up to six cards fit a standard window without scrolling.  With more, the
-- banner shrinks to leave them room and the page scrolls.
local FITS = 6
local FLIP_TIME = 0.26

local function dayNumber(date)
    local y, m, d = tostring(date or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    if not y then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    -- Days since 1 January 1970, counting years from March.
    if m <= 2 then y, m = y - 1, m + 12 end
    return 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
        + math.floor((153 * (m - 3) + 2) / 5) + d - 719469
end

function More.IsNew(addon, now)
    now = now or GetServerTime and GetServerTime()
    local launched = dayNumber(addon.launched)
    return now ~= nil and launched ~= nil and now / 86400 - launched < More.NEW_DAYS
end

function More.IsInstalled(addon)
    local exists = C_AddOns and C_AddOns.DoesAddOnExist
    return exists ~= nil and exists(addon.name) == true
end

-- The banner, then the cards in page order: ranked as the list is, with new
-- addons brought forward.  The addon showing the page isn't listed.
function More.List()
    local banner, new, rest = nil, {}, {}
    for _, addon in ipairs(HC.AddonsData) do
        if addon.name == addonName then
            -- skip
        elseif not banner then
            banner = addon
        else
            local group = More.IsNew(addon) and new or rest
            group[#group + 1] = addon
        end
    end
    for _, addon in ipairs(rest) do new[#new + 1] = addon end
    return banner, new
end

local function logo(name)
    return T.Media("Addons\\" .. name .. ".tga")
end

local function open(addon)
    HC.Dialog:Link({ title = addon.name .. " on CurseForge", url = addon.url,
        icon = "CurseForge.tga", logo = logo(addon.name) })
end

local function label(parent, size, role, text, width)
    local fs = T.Font(UI.FontString(parent, "GameFontHighlight", role), size)
    fs:SetJustifyH("LEFT")
    if fs.SetJustifyV then fs:SetJustifyV("TOP") end
    if width then fs:SetWidth(width) end
    fs:SetText(text)
    return fs
end

local function chip(parent, text)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    T.Surface(frame, "menuActive", "menuEdge")
    frame.Text = T.Font(UI.FontString(frame, "GameFontHighlight", "flavour"), 10)
    frame.Text:SetPoint("CENTER")
    frame.Text:SetText(text)
    frame:SetSize((frame.Text:GetStringWidth() or 40) + 14, 17)
    return frame
end

local function clients(addon)
    local parts = {}
    if addon.retail then parts[#parts + 1] = T.Code("retail") .. "Retail|r" end
    if addon.forever then parts[#parts + 1] = T.Code("forever") .. "Forever|r" end
    return table.concat(parts, "  ")
end

-- "Get it on CurseForge" with an arrow, or a tick and "Installed".
local function status(parent, addon, size, role)
    local installed = More.IsInstalled(addon)
    local text = label(parent, size, role or installed and "section" or "link",
        installed and "Installed" or "Get it on CurseForge")
    local icon = T.Icon(parent:CreateTexture(nil, "ARTWORK"), installed and "Tick.tga" or "LinkOut.tga",
        role or installed and "section" or "link")
    icon:SetSize(size - 1, size - 1)
    if installed then
        text:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    else
        icon:SetPoint("LEFT", text, "RIGHT", 5, 0)
    end
    return { text = text, icon = icon, first = installed and icon or text, installed = installed,
        Tint = function(self, tint)
            T.Text(self.text, tint)
            self.icon:SetVertexColor(T.Unpack(tint))
        end }
end

-- A clickable raised box.  step(elapsed) runs while the mouse is over it and
-- until it returns false afterwards.
local function box(panel, addon, width, height, step)
    local frame = CreateFrame("Button", nil, panel, "BackdropTemplate")
    frame:SetSize(width, height)
    T.Surface(frame, "raised", "edge")
    frame.addon = addon
    local function update(self, elapsed)
        if step(self, elapsed) == false and not self.over then self:SetScript("OnUpdate", nil) end
    end
    local function hover(self, over)
        self.over = over
        self:SetBackdropColor(T.Unpack(over and "hover" or "raised"))
        T.Border(self, over and "accent" or "edge")
        if self.Hover then self:Hover(over) end
    end
    frame:SetScript("OnEnter", function(self)
        hover(self, true)
        self:SetScript("OnUpdate", update)
    end)
    frame:SetScript("OnLeave", function(self) hover(self, false) end)
    -- Closing the window under the mouse leaves no OnLeave to put it back.
    frame:SetScript("OnHide", function(self)
        hover(self, false)
        self:SetScript("OnUpdate", nil)
        if self.Reset then self:Reset() end
    end)
    frame:SetScript("OnClick", function() open(addon) end)
    local owner = panel.hcHeaderOwner or panel
    owner.hcRows = owner.hcRows or {}
    owner.hcRows[addon.name] = frame
    return frame
end

local function createBanner(panel, addon, width, height)
    local compact = height < 150
    local art, artX, shift
    local frame = box(panel, addon, width, height, function(self, elapsed)
        local target = self.over and 1 or 0
        local move = elapsed / 0.2
        shift = shift < target and math.min(target, shift + move) or math.max(target, shift - move)
        art:SetPoint("CENTER", self, "RIGHT", artX - 10 * shift, 0)
        return shift ~= target
    end)
    if frame.SetClipsChildren then frame:SetClipsChildren(true) end
    local streaks = T.Icon(frame:CreateTexture(nil, "BORDER"), "Streaks.tga")
    streaks:SetPoint("TOPRIGHT", -1, -1)
    streaks:SetSize(420, height - 2)
    -- The logo's square has clear space above and below a wide logo, so it's
    -- sized by the logo's own height and may run past the banner's edges.
    local size = math.min(240, (height - 10) / addon.tall)
    art, shift, artX = frame:CreateTexture(nil, "ARTWORK"), 0, -size / 2 - 22
    art:SetTexture(logo(addon.name .. (addon.large and "Large" or "")))
    art:SetSize(size, size)
    art:SetPoint("CENTER", frame, "RIGHT", artX, 0)
    function frame:Reset()
        shift = 0
        art:SetPoint("CENTER", self, "RIGHT", artX, 0)
    end

    local textWidth = width - size - 22 - 24 - 10
    local name = label(frame, compact and 27 or 32, "text", addon.name)
    name:SetPoint("TOPLEFT", 24, compact and -14 or -18)
    local tag = chip(frame, addon.category)
    tag:SetPoint("LEFT", name, "RIGHT", 12, 0)
    local versions = label(frame, 11, "text", clients(addon))
    versions:SetPoint("LEFT", tag, "RIGHT", 12, 0)
    local line = label(frame, 14, "text", addon.line, textWidth)
    line:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, compact and -5 or -8)
    local joke = label(frame, 12, "flavour", addon.joke, textWidth)
    joke:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, compact and -4 or -6)

    -- A gold button when there's something to get.  The whole banner is the
    -- click target, so it takes no mouse of its own.
    if More.IsInstalled(addon) then
        frame.status = status(frame, addon, 13)
        frame.status.first:SetPoint("BOTTOMLEFT", 24, compact and 14 or 20)
    else
        local button = CreateFrame("Frame", nil, frame)
        button:SetPoint("BOTTOMLEFT", 24, compact and 12 or 16)
        local fill = T.Fill(button:CreateTexture(nil, "BACKGROUND"), "accent")
        fill:SetAllPoints()
        frame.status = status(button, addon, 13, "outer")
        frame.status.first:SetPoint("LEFT", 14, 0)
        button:SetSize((frame.status.text:GetStringWidth() or 130) + 46, compact and 25 or 28)
        function frame:Hover(over) T.Fill(fill, over and "linkHover" or "accent") end
    end
    return frame
end

-- One side of a card.  Its content sits in a window that closes to the middle
-- and opens again to flip; the content itself stays still, so text isn't
-- distorted.
local function createFace(card, height)
    local clip = CreateFrame("Frame", nil, card)
    clip:SetPoint("TOP", 0, -1)
    clip:SetSize(card:GetWidth() - 2, height)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local content = CreateFrame("Frame", nil, clip)
    content:SetPoint("TOPLEFT", card, "TOPLEFT")
    content:SetSize(card:GetWidth(), height)
    content.clip = clip
    return content
end

-- The three features at the largest size that keeps each on one line.
local function features(parent, addon, width)
    local lines, size = {}, 12
    for index, text in ipairs(addon.features) do
        lines[index] = label(parent, size, "text", text)
        if lines[index].SetWordWrap then lines[index]:SetWordWrap(false) end
    end
    local function widest()
        local most = 0
        for _, line in ipairs(lines) do most = math.max(most, line:GetStringWidth() or 0) end
        return most
    end
    while size > 9 and widest() > width - 10 do
        size = size - 1
        for _, line in ipairs(lines) do T.Font(line, size) end
    end
    for index, line in ipairs(lines) do
        line:SetWidth(width - 10)
        local dot = T.Fill(parent:CreateTexture(nil, "ARTWORK"), "accent")
        dot:SetSize(4, 4)
        dot:SetPoint("RIGHT", line, "LEFT", -6, 0)
        if index > 1 then line:SetPoint("TOPLEFT", lines[index - 1], "BOTTOMLEFT", 0, -3) end
    end
    return lines
end

local function createCard(panel, addon, width, height, wide)
    local pad = 14
    local flip, front, back = -1, nil, nil -- -1 shows the front, 1 the back
    local function draw(card)
        local open = math.max(1, (card:GetWidth() - 2) * math.abs(flip))
        front.clip:SetWidth(open)
        back.clip:SetWidth(open)
        front.clip:SetShown(flip < 0)
        back.clip:SetShown(flip >= 0)
        card.flipped = flip >= 0
    end
    local card
    card = box(panel, addon, width, height, function(self, elapsed)
        local target, move = self.over and 1 or -1, elapsed * 2 / FLIP_TIME
        if not wide and flip ~= target then
            flip = flip < target and math.min(target, flip + move) or math.max(target, flip - move)
            draw(self)
        end
        -- The tick explains itself under the mouse.  A frame of its own would
        -- take the mouse from the card and flip it back.
        local tip = self.status.installed and self.over
            and (self.status.text:IsMouseOver() or self.status.icon:IsMouseOver()) or false
        if tip ~= (self.tip or false) then
            self.tip = tip
            if tip then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetText("Click for its CurseForge page", 1, 1, 1)
                GameTooltip:Show()
            elseif GameTooltip:IsOwned(self) then
                GameTooltip:Hide()
            end
        end
        return not wide and flip ~= target
    end)
    local faceHeight = height - 32
    front = createFace(card, faceHeight)
    local half = wide and width / 2 or width
    local picture = front:CreateTexture(nil, "ARTWORK")
    picture:SetTexture(logo(addon.name))
    picture:SetSize(60, 60)
    picture:SetPoint("TOPLEFT", pad - 2, -9)
    local name = label(front, 18, "text", addon.name)
    name:SetPoint("TOPLEFT", picture, "TOPRIGHT", 10, -9)
    chip(front, addon.category):SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
    label(front, 12, "text", addon.line, half - pad * 2):SetPoint("TOPLEFT", pad, -77)

    -- A card with the row to itself shows both sides at once.
    back = wide and front or createFace(card, faceHeight)
    local x, joke = wide and half + pad or pad, nil
    if wide then
        joke = label(back, 12, "flavour", addon.joke, half - pad * 2)
        joke:SetPoint("TOPLEFT", x, -20)
    else
        local title = label(back, 15, "text", addon.name)
        title:SetPoint("TOPLEFT", x, -11)
        joke = label(back, 11, "flavour", addon.joke, width - pad * 2)
        joke:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    end
    local lines = features(back, addon, half - pad * 2)
    lines[1]:SetPoint("TOPLEFT", joke, "BOTTOMLEFT", 10, -7)

    card.status = status(card, addon, 11)
    card.status.first:SetPoint("BOTTOMLEFT", pad, 11)
    label(card, 10, "text", clients(addon)):SetPoint("BOTTOMRIGHT", -pad, 11)
    function card:Hover(over)
        if not self.status.installed then self.status:Tint(over and "linkHover" or "link") end
        if not over and self.tip then
            self.tip = false
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
    end
    if More.IsNew(addon) then
        local tab = CreateFrame("Frame", nil, card)
        tab:SetPoint("TOPRIGHT")
        tab:SetFrameLevel((card:GetFrameLevel() or 0) + 5)
        T.Fill(tab:CreateTexture(nil, "BACKGROUND"), "accent"):SetAllPoints()
        local text = label(tab, 10, "outer", "New")
        text:SetPoint("CENTER")
        tab:SetSize((text:GetStringWidth() or 22) + 16, 17)
        card.new = tab
    end
    if not wide then
        function card:Reset() flip = -1; draw(self) end
        card:Reset()
    end
    card.wide = wide
    return card
end

local page = { name = "More addons", group = "reference", standard = true,
    description = "Everything else from the same forge." }
page.build = function(panel, y)
    local banner, list = More.List()
    local fits = #list <= FITS
    local width, x = UI.CONTENT_WIDTH, UI.PAD
    local cardHeight = 156
    More.cards = {}
    More.banner = createBanner(panel, banner, width, fits and 160 or 140)
    More.banner:SetPoint("TOPLEFT", x, y)
    y = y - More.banner:GetHeight() - GAP
    -- A short last row stretches to fill the width.
    local index = 1
    while index <= #list do
        local count = math.min(PER_ROW, #list - index + 1)
        local cardWidth = (width - GAP * (count - 1)) / count
        for column = 0, count - 1 do
            local card = createCard(panel, list[index + column], cardWidth, cardHeight, count == 1)
            card:SetPoint("TOPLEFT", x + column * (cardWidth + GAP), y)
            More.cards[#More.cards + 1] = card
        end
        index = index + count
        y = y - cardHeight - GAP
    end
    return y + GAP
end

Pages.moreAddons = page
Pages.reference[#Pages.reference + 1] = page
