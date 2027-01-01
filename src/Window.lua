local addonName, ns = ...
local HC = ns.HammerCore
local T, UI = HC.Theme, HC.UI

-- The movable settings window every addon shares.  The rail carries the
-- addon's name and lists its own pages under SETTINGS, a divider, then
-- REFERENCE: What's new, any addon reference pages, then Commands,
-- Troubleshooting and About.  The header band shows the page's title,
-- description and tabs; the footer has the support links and
-- Close.  Blizzard's Options > AddOns entry is only a launcher.

local Settings = { queue = {}, pages = {}, buttons = {} }
HC.Settings = Settings

local RAIL_WIDTH = 214
local HEADER_HEIGHT = 112
local FOOTER_HEIGHT = 56
local MIN_WIDTH, MIN_HEIGHT = 1000, 720
-- The What's new rail badge: unread, then the turn-in as the page opens.
local BADGE_UNREAD = "Interface\\GossipFrame\\AvailableQuestIcon"
local BADGE_READ = "Interface\\GossipFrame\\ActiveQuestIcon"
local GROUPS = { { key = "main", heading = "SETTINGS" }, { key = "reference", heading = "REFERENCE" } }

-- Where players find help and support the work.  An addon may replace
-- these with spec.links = { { label, url, icon = "Name.tga", hint? } }.
Settings.LINKS = {
    { label = "Discord", url = "https://discord.gg/z3xKxRygDc", icon = "Discord.tga",
        hint = "Questions, bug reports and ideas." },
    { label = "Buy me a coffee", url = "https://buymeacoffee.com/consecratedhammer", icon = "Coffee.tga",
        hint = "If the addon helps you, a coffee keeps the forge lit." },
}
Settings.SCALE_MIN, Settings.SCALE_MAX = 0.7, 1.3

-- spec = { name = "Buffs", title = "Buffs"?, description = "..."?,
--          group = "main" | "reference", columns = 1 | 2?,
--          tabs = { { name, build, columns? }, ... }? }, build(panel, y) -> bottom y
-- A page with tabs builds each tab on its own scrolling body; without tabs,
-- the page is its one tab.
function Settings:NewPage(spec, build)
    if type(spec) == "string" then spec = { name = spec } end
    spec.group = spec.group or "main"
    spec.build = build or spec.build
    self.queue[#self.queue + 1] = spec
    return spec
end

-- Standard pages are appended once, in a fixed order, when the window is
-- built.  Visibility goes last in the main section unless the addon placed
-- it with Settings:AddVisibility().
function Settings:Ordered()
    local ordered, hasVisibility = {}, false
    for _, spec in ipairs(self.queue) do
        if HC.Pages and spec == HC.Pages.visibility then hasVisibility = true end
    end
    for _, group in ipairs(GROUPS) do
        for _, spec in ipairs(self.queue) do
            if spec.group == group.key then ordered[#ordered + 1] = spec end
        end
        if group.key == "main" and not hasVisibility and HC.Pages then
            ordered[#ordered + 1] = HC.Pages.visibility
        end
        if group.key == "reference" and HC.Pages then
            -- What's new leads REFERENCE for addons that supply highlights.
            if HC.Pages.whatsNew and HC.WhatsNew and HC.WhatsNew.Enabled() then
                ordered[#ordered + 1] = HC.Pages.whatsNew
            end
            for _, spec in ipairs(HC.Pages.reference) do ordered[#ordered + 1] = spec end
        end
    end
    return ordered
end

-- One scrolling body: a tab's content, with its own scroll bar.
local function createBody(page, build, columns, top)
    local body = CreateFrame("Frame", nil, page)
    body:SetAllPoints(page)
    body:Hide()
    local contentTop = top or -14

    local scroll = CreateFrame("ScrollFrame", nil, body)
    scroll:SetPoint("TOPLEFT", 0, contentTop)
    -- A painted window's right frame needs room beside the scroll bar.
    local skinned = T.Skin() ~= nil
    local edge = skinned and 24 or 8
    local scrollRight = skinned and -35 or -16
    scroll:SetPoint("BOTTOMRIGHT", scrollRight, 8)
    local bar = CreateFrame("Slider", nil, body)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(skinned and 8 or 4)
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -edge, contentTop)
    bar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -edge, 8)
    local track = T.Fill(bar:CreateTexture(nil, "BACKGROUND"), skinned and "field" or "edge")
    if skinned then
        track:SetPoint("TOPLEFT", 2, 0)
        track:SetPoint("BOTTOMRIGHT", -2, 0)
    else
        track:SetAllPoints()
    end
    local thumb = T.Fill(bar:CreateTexture(nil, "ARTWORK"), "accent")
    thumb:SetSize(4, 36)
    if skinned then HC.Skin.Thumb(thumb) end
    if bar.SetThumbTexture then bar:SetThumbTexture(thumb) end

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.CONTENT_WIDTH + UI.PAD * 2, 1)
    scroll:SetScrollChild(content)
    content.hcRefresh = page.hcRefresh
    content.hcHeaderOwner = body
    content.hcColumns = columns

    local syncing = false
    local function updateBar()
        local range = scroll:GetVerticalScrollRange() or 0
        bar:SetShown(range > 1)
        range = math.max(1, range)
        bar:SetMinMaxValues(0, range)
        syncing = true
        bar:SetValue(math.min(range, scroll:GetVerticalScroll() or 0))
        syncing = false
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 48)))
    end)
    scroll:SetScript("OnVerticalScroll", updateBar)
    bar:SetScript("OnValueChanged", function(_, value)
        if syncing then return end
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange() or 0, value)))
    end)

    content.hcRefreshAll = page.hcRefreshAll
    -- A fixed area above the scrolling content, for a live preview that must
    -- stay in view while the settings below it scroll.
    -- pinned.hcSetHeight(height) resizes it later, and the content follows.
    content.hcCreatePinned = function(height, width)
        local pinned = CreateFrame("Frame", nil, body)
        pinned:SetPoint("TOPLEFT", body, "TOPLEFT", 0, contentTop)
        pinned:SetWidth(width or UI.CONTENT_WIDTH + UI.PAD * 2)
        pinned.hcSetHeight = function(tall)
            tall = math.max(1, tall or 1)
            pinned:SetHeight(tall)
            scroll:ClearAllPoints()
            scroll:SetPoint("TOPLEFT", 0, contentTop - tall)
            scroll:SetPoint("BOTTOMRIGHT", scrollRight, 8)
            bar:ClearAllPoints()
            bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -edge, contentTop - tall)
            bar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -edge, 8)
            updateBar()
        end
        pinned.hcSetHeight(height)
        pinned.hcRefresh = page.hcRefresh
        pinned.hcRefreshAll = page.hcRefreshAll
        pinned.hcHeaderOwner = body
        return pinned
    end
    -- Pages that relayout their own rows report their new bottom here.
    content.hcSetBottom = function(bottom)
        bottom = UI.Flush(content, bottom or -1)
        content:SetHeight(math.max(1, -bottom + 24))
        updateBar()
    end

    content.hcSetBottom(build(content, -4) or -600)
    body:SetScript("OnShow", updateBar)
    body.content, body.scroll = content, scroll
    return body
end

local function createPage(spec, host)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints(host)
    page:Hide()
    page.name = spec.name
    page.hcRefresh = {}
    page.hcRefreshAll = function()
        if page.hcRefreshing then return end
        page.hcRefreshing = true
        for _, fn in ipairs(page.hcRefresh) do fn() end
        page.hcRefreshing = false
    end
    page.tabs, page.bodies = {}, {}
    -- spec.pinned = { height, build(frame) }: an area above every tab's
    -- scrolling body, such as a live preview the tabs share.  It builds
    -- first, so tab builds can use what it creates.
    local top = -14
    if spec.pinned then
        local pinned = CreateFrame("Frame", nil, page)
        pinned:SetPoint("TOPLEFT", page, "TOPLEFT", 0, top)
        pinned:SetSize(UI.CONTENT_WIDTH + UI.PAD * 2, spec.pinned.height)
        pinned.hcRefresh = page.hcRefresh
        pinned.hcRefreshAll = page.hcRefreshAll
        pinned.hcHeaderOwner = page
        spec.pinned.build(pinned)
        page.pinned = pinned
        top = top - spec.pinned.height
    end
    -- Settings pages lay rows out in two columns unless they ask for one;
    -- reference pages are prose and lists, so they stay single.
    local columns = spec.columns or (spec.group == "reference" and 1 or 2)
    local tabs = spec.tabs or { { name = spec.title or spec.name, build = spec.build } }
    for index, tab in ipairs(tabs) do
        page.tabs[index] = tab.name
        page.bodies[tab.name] = createBody(page, tab.build, tab.columns or columns, top)
    end
    page.selectedTab = page.tabs[1]
    page:SetScript("OnShow", function(self) self.hcRefreshAll() end)
    return page
end

local function errorPage(spec, host, err)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints(host)
    page:Hide()
    page.tabs, page.bodies = { spec.title or spec.name }, {}
    local message = UI.FontString(page, "GameFontHighlightSmall")
    message:SetPoint("TOPLEFT", UI.PAD, -20)
    message:SetWidth(UI.CONTENT_WIDTH)
    message:SetJustifyH("LEFT")
    T.Text(message, "danger")
    message:SetText("This settings page did not build.\n\n" .. tostring(err)
        .. "\n\nPlease send this text to the developer.")
    return page
end

-- A square icon button with a tinted HammerCore texture.
local function iconButton(parent, size, texture, hintTitle, hint)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.icon = T.Icon(button:CreateTexture(nil, "ARTWORK"), texture, "muted")
    button.icon:SetAllPoints()
    button:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(T.Unpack("accent"))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(hintTitle, T.Unpack("accent"))
        if hint then GameTooltip:AddLine(hint, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(T.Unpack("muted"))
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    return button
end

-- The square close button: a bordered box with an X.  Shared as
-- UI.CloseButton(parent, onClick, size) for an addon's own windows.
function UI.CloseButton(parent, onClick, size)
    local close = CreateFrame("Button", nil, parent, "BackdropTemplate")
    close:SetSize(size or 30, size or 30)
    if T.Skin() then
        -- The painted X has its own frame; it brightens and sinks as you use it.
        local art = close:CreateTexture(nil, "ARTWORK")
        art:SetPoint("CENTER")
        HC.Skin.Part(art, "x", size or 30)
        local shine = close:CreateTexture(nil, "OVERLAY")
        shine:SetPoint("CENTER")
        HC.Skin.Part(shine, "x", size or 30)
        shine:SetBlendMode("ADD")
        shine:SetAlpha(0.45)
        shine:Hide()
        close:SetScript("OnEnter", function() shine:Show() end)
        close:SetScript("OnLeave", function() shine:Hide() end)
        close:SetScript("OnMouseDown", function() art:SetVertexColor(0.72, 0.72, 0.72) end)
        close:SetScript("OnMouseUp", function() art:SetVertexColor(1, 1, 1) end)
        close:SetScript("OnClick", onClick)
        close.art = art
        return close
    end
    T.Surface(close, "raised", "edge")
    local strokes = {}
    for _, angle in ipairs({ 0.785, -0.785 }) do
        local stroke = T.Fill(close:CreateTexture(nil, "ARTWORK"), "muted")
        stroke:SetSize(14, 2)
        stroke:SetPoint("CENTER")
        if stroke.SetRotation then stroke:SetRotation(angle) end
        strokes[#strokes + 1] = stroke
    end
    close:SetScript("OnEnter", function(self)
        T.Border(self, "accent")
        for _, stroke in ipairs(strokes) do T.Fill(stroke, "text") end
    end)
    close:SetScript("OnLeave", function(self)
        T.Border(self, "edge")
        for _, stroke in ipairs(strokes) do T.Fill(stroke, "muted") end
    end)
    close:SetScript("OnClick", onClick)
    return close
end

local function closeButton(parent, frame, size)
    return UI.CloseButton(parent, function() frame:Hide() end, size)
end

-- Opens a link the only way WoW allows: selected in a box, ready to copy.
function Settings:OpenLink(link)
    HC.Dialog:Link({ title = link.label, url = link.url, icon = link.icon })
end

-- The addon's own CurseForge page (## X-CurseForge in its TOC) leads, so
-- players can rate it or check for updates; then its GitHub source
-- (## X-Website); then the shared links.
function Settings:Links()
    local links = HC.spec.links
    if links == false then return {} end
    if type(links) == "table" then return links end
    local list = {}
    local page = HC.GetMetadata("X-CurseForge")
    if type(page) == "string" and page:find("^https://") then
        list[1] = { label = "CurseForge", url = page, icon = "CurseForge.tga",
            hint = HC.name .. "'s page: updates, comments and other addons." }
    end
    -- Then its source on GitHub (## X-Website in its TOC, when it's GitHub).
    local source = HC.GetMetadata("X-Website")
    if type(source) == "string" and source:find("^https://github%.com/") then
        list[#list + 1] = { label = "GitHub", url = source, icon = "GitHub.tga",
            hint = HC.name .. "'s source code and changes." }
    end
    for _, link in ipairs(self.LINKS) do list[#list + 1] = link end
    return list
end

function Settings:ApplyScale()
    if not self.window then return end
    local scale = tonumber(HC.State().settingsScale) or 1
    scale = math.max(self.SCALE_MIN, math.min(self.SCALE_MAX, scale))
    self.window:SetScale(scale)
    if self.scaleValue then self.scaleValue:SetText(math.floor(scale * 100 + 0.5) .. "%") end
end

function Settings:Create()
    if self.window then return self.window end
    local size = HC.spec.window or {}
    local state = HC.State()
    local width = math.max(size.width or 0, MIN_WIDTH)
    local height = math.max(size.height or 0, MIN_HEIGHT)
    -- Settings fill the space between the rail and the scroll bar.
    UI.CONTENT_WIDTH = width - RAIL_WIDTH - UI.PAD * 2 - 22
    -- A painted window grows by its frame, so pages keep the same room. Plain
    -- grows with it when themes are offered, and the X, scale, search, version,
    -- Theme and Close stay on one spot whichever theme is picked.
    if HC.Skin then HC.Skin.Latch() end
    local skin = T.Skin()
    local themed = HC.Skin and HC.Skin.Offered()
    local rim = skin and 0 or 1   -- plain bands sit inside a one pixel edge
    local grow = themed and HC.Skin.GROW or 0
    width, height = width + grow, height + grow
    local headerHeight = themed and HC.Skin.HEADER or HEADER_HEIGHT
    self.toolRight = themed and rim - 13 - HC.Skin.INSET or -UI.PAD
    self.toolTop = themed and rim - 56 or -52

    local frame = CreateFrame("Frame", HC.FrameName("SettingsFrame"), UIParent, "BackdropTemplate")
    frame:SetSize(width, height)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if not skin then T.Surface(frame, "outer", "edge") end
    local saved = state and state.settingsPoint or { "CENTER", "CENTER", 0, 0 }
    frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    local function dragFrom(region)
        region:EnableMouse(true)
        region:RegisterForDrag("LeftButton")
        region:SetScript("OnDragStart", function() frame:StartMoving() end)
        region:SetScript("OnDragStop", function()
            frame:StopMovingOrSizing()
            local point, _, relativePoint, x, y = frame:GetPoint()
            HC.State().settingsPoint = { point, relativePoint, x, y }
        end)
    end

    -- ── Rail: brand, page list, version ──
    local rail = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    rail:SetPoint("TOPLEFT", skin and 0 or 1, skin and -headerHeight or -1)
    rail:SetPoint("BOTTOMLEFT", skin and 0 or 1, skin and 0 or 1)
    rail:SetWidth(RAIL_WIDTH)
    -- The painted header runs the whole width, with the brand inside it.
    local header = CreateFrame("Frame", nil, frame)
    if not skin then
        T.Surface(rail, "rail")
        local railEdge = T.Fill(frame:CreateTexture(nil, "ARTWORK"), "edge")
        railEdge:SetPoint("TOPLEFT", RAIL_WIDTH + 1, -1)
        railEdge:SetPoint("BOTTOMLEFT", RAIL_WIDTH + 1, 1)
        railEdge:SetWidth(1)
    end

    local brand = CreateFrame("Button", nil, skin and header or rail)
    brand:SetPoint("TOPLEFT", 0, 0)
    if skin then brand:SetWidth(skin.title - 12) else brand:SetPoint("TOPRIGHT", 0, 0) end
    brand:SetHeight(skin and 120 or HEADER_HEIGHT - 20)
    dragFrom(brand)
    local icon = brand:CreateTexture(nil, "ARTWORK")
    icon:SetSize(skin and 50 or 40, skin and 50 or 40)
    icon:SetPoint("LEFT", skin and skin.logo or 20, 0)
    icon:SetTexture(HC.spec.icon)
    local title = T.Font(UI.FontString(brand, "GameFontNormalLarge", "text"), 20)
    title:SetPoint("LEFT", icon, "RIGHT", 12, 0)
    title:SetPoint("RIGHT", skin and 0 or -12, 0)
    title:SetJustifyH("LEFT")
    title:SetText(HC.name)
    if not skin then
        local brandRule = T.Fill(rail:CreateTexture(nil, "ARTWORK"), "edge")
        brandRule:SetPoint("TOPLEFT", 16, -(HEADER_HEIGHT - 20))
        brandRule:SetPoint("TOPRIGHT", -16, -(HEADER_HEIGHT - 20))
        brandRule:SetHeight(1)
    end

    -- ── Header band: title, description, scale, close, tabs ──
    self.header, self.headerWidth = header, width - RAIL_WIDTH - 3
    if themed then
        self.headerWidth = width - (skin and skin.title or RAIL_WIDTH + UI.PAD) - 13 - HC.Skin.INSET + UI.PAD * 2
    end
    header:SetPoint("TOPLEFT", skin and 0 or RAIL_WIDTH + 2, skin and 0 or -1)
    header:SetPoint("TOPRIGHT", skin and 0 or -1, skin and 0 or -1)
    header:SetHeight(headerHeight)
    if not skin then
        T.Fill(header:CreateTexture(nil, "BACKGROUND"), "header"):SetAllPoints()
        local shade = T.Icon(header:CreateTexture(nil, "BORDER"), "Fade.tga", "outer")
        shade:SetPoint("BOTTOMLEFT")
        shade:SetPoint("BOTTOMRIGHT")
        shade:SetHeight(HEADER_HEIGHT / 2)
        if shade.SetTexCoord then shade:SetTexCoord(0, 1, 1, 0) end
        shade:SetAlpha(0.35)
        local headerRule = T.Fill(header:CreateTexture(nil, "ARTWORK"), "edge")
        headerRule:SetPoint("BOTTOMLEFT")
        headerRule:SetPoint("BOTTOMRIGHT")
        headerRule:SetHeight(1)
    end
    dragFrom(header)

    local pageTitle = T.Font(UI.FontString(header, "GameFontNormalLarge", "text"), 26)
    pageTitle:SetPoint("TOPLEFT", skin and skin.title or UI.PAD + 4, themed and rim - 28 or -20)
    local pageDescription = UI.FontString(header, "GameFontHighlightSmall", "muted")
    pageDescription:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", 1, skin and -4 or -8)
    pageDescription:SetJustifyH("LEFT")
    if pageDescription.SetWordWrap then pageDescription:SetWordWrap(false) end
    self.pageTitle, self.pageDescription = pageTitle, pageDescription

    -- Beside the title: the active profile.  Click for Profiles.
    local tag = CreateFrame("Button", nil, header, "BackdropTemplate")
    tag:SetHeight(22)
    tag:SetPoint("LEFT", pageTitle, "RIGHT", 14, -1)
    T.Surface(tag, "raised", "edge")
    tag.Text = UI.FontString(tag, "GameFontHighlightSmall", "text")
    tag.Text:SetPoint("LEFT", 10, 0)
    tag:SetScript("OnClick", function()
        local name = Settings.profilesPageName
        if name then Settings:Select(name) end
    end)
    UI.AttachHint(tag, "Profile", "")
    tag:Hide()
    self.profileTag = tag

    local close = closeButton(header, frame, themed and 32)
    close:SetPoint("TOPRIGHT", themed and rim - 12 - HC.Skin.INSET or -14, themed and rim - 22 or -14)
    self.closeCross = close

    -- Window scale: a small slider, saved with the window position.
    local scaleValue = UI.FontString(header, "GameFontHighlightSmall", "text")
    scaleValue:SetPoint("RIGHT", close, "LEFT", -14, 0)
    scaleValue:SetWidth(38)
    scaleValue:SetJustifyH("RIGHT")
    self.scaleValue = scaleValue
    local scale = CreateFrame("Slider", nil, header)
    scale:SetOrientation("HORIZONTAL")
    scale:SetSize(100, 16)
    scale:SetPoint("RIGHT", scaleValue, "LEFT", -8, 0)
    scale:SetMinMaxValues(self.SCALE_MIN * 100, self.SCALE_MAX * 100)
    scale:SetValueStep(5)
    scale:SetObeyStepOnDrag(true)
    local scaleTrack = T.Fill(scale:CreateTexture(nil, "BACKGROUND"), "edge")
    scaleTrack:SetPoint("LEFT", 5, 0)
    scaleTrack:SetPoint("RIGHT", -5, 0)
    scaleTrack:SetHeight(3)
    local scaleThumb = T.Icon(scale:CreateTexture(nil, "OVERLAY"), "Circle.tga", "accent")
    scaleThumb:SetSize(12, 12)
    if skin then HC.Skin.Slider(scale, scaleTrack, scaleThumb) end
    if scale.SetThumbTexture then scale:SetThumbTexture(scaleThumb) end
    local scaleLabel = UI.FontString(header, "GameFontHighlightSmall", "muted")
    scaleLabel:SetPoint("RIGHT", scale, "LEFT", -10, 0)
    scaleLabel:SetText("Window scale")

    -- A page's own action (spec.headerAction), such as opening a live
    -- preview, on the right of the header under the window controls.
    local action = UI.Button(header, 170, themed and 22 or 24)
    action:SetPoint("TOPRIGHT", header, "TOPRIGHT", self.toolRight, self.toolTop)
    action:Hide()
    action:SetScript("OnClick", function(self)
        local spec = self.hcSpec
        if spec and spec.onClick then spec.onClick() end
        Settings:RefreshHeaderAction()
    end)
    self.headerAction = action
    scale:SetValue((tonumber(state and state.settingsScale) or 1) * 100)
    -- Scaling while dragging would move the slider under the cursor; the
    -- new scale applies when the mouse is released.
    scale:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / 5 + 0.5) * 5
        HC.State().settingsScale = value / 100
        scaleValue:SetText(value .. "%")
    end)
    scale:SetScript("OnMouseUp", function() Settings:ApplyScale() end)
    self.scaleSlider = scale

    self:CreateSearch(header)

    self.tabButtons = {}
    local tabBar = CreateFrame("Frame", nil, header)
    local lift = skin and HC.Skin.TAB_LIFT or 0
    tabBar:SetPoint("BOTTOMLEFT", skin and skin.title - 5 or UI.PAD, lift)
    tabBar:SetPoint("BOTTOMRIGHT", self.toolRight, lift)
    tabBar:SetHeight(32)
    self.tabBar = tabBar

    -- ── Footer: support links, close; Reload UI only when one is needed ──
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", skin and RAIL_WIDTH or RAIL_WIDTH + 2, skin and 0 or 1)
    footer:SetPoint("BOTTOMRIGHT", skin and 0 or -1, skin and 0 or 1)
    footer:SetHeight(FOOTER_HEIGHT)
    if not skin then T.Fill(footer:CreateTexture(nil, "BACKGROUND"), "rail"):SetAllPoints() end
    local footerRule = T.Fill(footer:CreateTexture(nil, "ARTWORK"), "edge")
    footerRule:SetPoint("TOPLEFT")
    footerRule:SetPoint("TOPRIGHT")
    footerRule:SetHeight(1)
    -- The version sits under the page list, or in the footer when themes are
    -- offered, because most of them paint that corner.
    local footX, footY = skin and 0 or -2, skin and 2 or 1
    local version = UI.FontString(themed and footer or rail, "GameFontDisableSmall", "muted")
    if themed then version:SetPoint("LEFT", UI.PAD + footX, footY) else version:SetPoint("BOTTOMLEFT", 20, 18) end
    version:SetText(tostring(HC.VERSION_TEXT))
    self.versionText = version
    local themeSelect = self:CreateThemeSelect(footer, 112 + footX, footY)
    self.themeSelect = themeSelect
    local reload = UI.Button(footer, themeSelect and 110 or 150, 30)
    if themeSelect then
        reload:SetPoint("LEFT", themeSelect, "RIGHT", 14, 0)
    else
        reload:SetPoint("LEFT", UI.PAD, skin and 2 or 0)
    end
    reload:SetText("Reload UI")
    UI.AttachHint(reload, "Reload UI", function() return Settings.reloadReason or "Reload the interface, as /reload does." end)
    reload:SetScript("OnClick", function() if ReloadUI then ReloadUI() end end)
    reload:SetShown(self.reloadReason ~= nil)
    local done = UI.Button(footer, 150, 30)
    done:SetPoint("RIGHT", themed and rim - 63 or -UI.PAD, themed and footY or 0)
    done:SetText("Close")
    done:SetScript("OnClick", function() frame:Hide() end)
    self.linkButtons = {}
    local anchor = done
    local links = self:Links()
    for index = #links, 1, -1 do
        local link = links[index]
        local button = iconButton(footer, 26, link.icon or "Discord.tga", link.label, link.hint)
        button:SetPoint("RIGHT", anchor, "LEFT", anchor == done and -24 or -16, 0)
        button:SetScript("OnClick", function() Settings:OpenLink(link) end)
        button.link = link
        self.linkButtons[#self.linkButtons + 1] = button
        anchor = button
    end
    self.footer, self.reloadButton, self.closeButton = footer, reload, done

    -- ── Pages ──
    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    host:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 0)
    if skin then
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", RAIL_WIDTH, -headerHeight)
        host:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 0)
        HC.Skin.Window({ window = frame, header = header, rail = rail, footer = footer }, width, height)
    else
        T.Fill(host:CreateTexture(nil, "BACKGROUND"), "content"):SetAllPoints()
        -- A faint watermark of the addon's logo gives the page some depth.
        local watermark = host:CreateTexture(nil, "BORDER")
        watermark:SetTexture(HC.spec.icon)
        watermark:SetSize(320, 320)
        watermark:SetPoint("CENTER", 0, 0)
        if watermark.SetDesaturated then watermark:SetDesaturated(true) end
        watermark:SetAlpha(0.035)
    end

    self.window, self.host, self.rail, self.header = frame, host, rail, header
    self.order = self:Ordered()

    -- Finish the rail before building any page: a page that fails must not
    -- leave the window without navigation.
    local railY, previous = skin and -6 or -(HEADER_HEIGHT - 4), nil
    -- Names keep clear of the painted frame and its leaves.
    local railInset = skin and 32 or 20
    self.dividers = {}
    for _, spec in ipairs(self.order) do
        if spec.group ~= previous then
            if previous then
                local divider = T.Fill(rail:CreateTexture(nil, "ARTWORK"), "edge")
                divider:SetPoint("TOPLEFT", railInset, railY - 6)
                divider:SetPoint("TOPRIGHT", -20, railY - 6)
                divider:SetHeight(1)
                self.dividers[#self.dividers + 1] = divider
                railY = railY - 18
            end
            for _, group in ipairs(GROUPS) do
                if group.key == spec.group then
                    local heading = UI.FontString(rail, "GameFontNormalSmall", "accent")
                    heading:SetPoint("TOPLEFT", railInset, railY - 6)
                    heading:SetText(group.heading)
                end
            end
            railY = railY - 28
            previous = spec.group
        end
        local button = CreateFrame("Button", nil, rail)
        button:SetSize(RAIL_WIDTH, 32)
        button:SetPoint("TOPLEFT", 0, railY)
        button.Text = UI.FontString(button)
        button.Text:SetPoint("LEFT", railInset + 6, 0)
        button.Text:SetText(spec.title or spec.name)
        button.hover = T.Fill(button:CreateTexture(nil, "BACKGROUND"), "stripe")
        button.hover:SetAllPoints()
        if skin then
            button.hover:ClearAllPoints()
            button.hover:SetPoint("TOPLEFT", 24, -2)
            button.hover:SetPoint("BOTTOMRIGHT", -14, 2)
        end
        button.hover:Hide()
        button.activeBg = T.Fill(button:CreateTexture(nil, "BACKGROUND"), "raised")
        button.activeBg:SetAllPoints()
        button.activeBar = T.Fill(button:CreateTexture(nil, "ARTWORK"), "accent")
        button.activeBar:SetPoint("TOPLEFT")
        button.activeBar:SetPoint("BOTTOMLEFT")
        button.activeBar:SetWidth(3)
        if skin then
            -- A light behind the frame marks the page instead (Skin.Light).
            button.activeBg:SetAlpha(0)
            button.activeBar:SetAlpha(0)
        end
        button:SetScript("OnEnter", function(self) self.hover:Show() end)
        button:SetScript("OnLeave", function(self) self.hover:Hide() end)
        local name = spec.name
        button:SetScript("OnClick", function() Settings:Show(name) end)
        if HC.Pages and spec == HC.Pages.whatsNew then
            -- The unread badge: the quest-giver "!" (the same icon as the What's
            -- new window), right-aligned in the row so the label never moves.
            local badge = button:CreateTexture(nil, "OVERLAY")
            badge:SetTexture(BADGE_UNREAD)
            badge:SetSize(20, 20)
            badge:SetPoint("RIGHT", -16, 0)
            badge:Hide()
            -- Opening the page turns the "!" into the turn-in "?", which
            -- holds a moment and fades, like handing in a quest.
            local complete = badge:CreateAnimationGroup()
            local fade = complete:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            fade:SetStartDelay(0.7)
            fade:SetDuration(0.5)
            complete:SetScript("OnFinished", function()
                badge:Hide()
                badge:SetAlpha(1)
                badge:SetTexture(BADGE_UNREAD)
            end)
            badge.complete = complete
            button.Text:SetPoint("RIGHT", badge, "LEFT", -4, 0)
            button.Text:SetJustifyH("LEFT")
            button.unreadBadge = badge
        end
        if HC.Visitor and spec == HC.Pages.moreAddons then HC.Visitor.Attach(button, railInset + 6) end
        self.buttons[name] = button
        railY = railY - 32
    end

    -- An addon may pin one action to the foot of the rail, such as a live
    -- preview the player wants while changing settings on any page.
    -- spec.railButton = { label = string|fn, run = fn, active = fn? }
    local railButton = HC.spec.railButton
    if railButton then
        local button = UI.Button(rail, RAIL_WIDTH - 40, 28)
        button:SetPoint("BOTTOMLEFT", 20, 42)
        button:SetScript("OnClick", function()
            railButton.run()
            Settings:RefreshRail()
        end)
        self.railButton = button
    end

    self.errors = {}
    for _, spec in ipairs(self.order) do
        local ok, page = xpcall(function() return createPage(spec, host) end,
            function(err) return tostring(err) end)
        if not ok then
            self.errors[spec.name] = page
            page = errorPage(spec, host, page)
        end
        page.spec = spec
        self.pages[spec.name] = page
    end

    frame:SetScript("OnShow", function()
        Settings:Select(Settings.selected)
        if HC.Visitor then HC.Visitor:Arrive() end
        if HC.spec.onSettingsShown then HC.spec.onSettingsShown() end
        Settings:RefreshHeaderAction()
    end)
    frame:SetScript("OnHide", function()
        Settings:ClearSearch()
        if HC.spec.onSettingsHidden then HC.spec.onSettingsHidden() end
    end)
    self:ApplyScale()
    self:RefreshFooter()
    self:RefreshSearch()
    frame:Hide()
    -- Escape closes the window like any Blizzard panel.
    HC.CloseOnEscape(frame)
    return frame
end

-- Support links follow the Visibility setting.
function Settings:RefreshFooter()
    local shown = HC.State().supportLinks ~= false
    for _, button in ipairs(self.linkButtons or {}) do button:SetShown(shown) end
end

-- The header's tabs for the selected page.  A page without tabs shows its
-- own title as its one tab, so every page has the same shape.
function Settings:RefreshTabs(page)
    for _, button in ipairs(self.tabButtons) do button:Hide() end
    if not page then return end
    local x = 0
    for index, name in ipairs(page.tabs or {}) do
        local button = self.tabButtons[index]
        if not button then
            button = CreateFrame("Button", nil, self.tabBar)
            button:SetHeight(32)
            button.Text = T.Font(UI.FontString(button, "GameFontHighlight"), 14)
            button.Text:SetPoint("CENTER", 0, 2)
            button.line = T.Fill(button:CreateTexture(nil, "OVERLAY"), "accent")
            button.line:SetPoint("BOTTOMLEFT", 4, 0)
            button.line:SetPoint("BOTTOMRIGHT", -4, 0)
            button.line:SetHeight(2)
            if T.Skin() then button.line:SetAlpha(0) end
            button:SetScript("OnEnter", function(self)
                if not self.active then T.Text(self.Text, "text") end
            end)
            button:SetScript("OnLeave", function(self)
                if not self.active then T.Text(self.Text, "muted") end
            end)
            self.tabButtons[index] = button
        end
        button.Text:SetText(name)
        local width = (button.Text.GetStringWidth and button.Text:GetStringWidth() or 0) or 0
        width = math.max(60, width + 28)
        button:SetWidth(width)
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", x, 0)
        x = x + width + 6
        button.active = name == page.selectedTab
        button.line:SetShown(button.active)
        if button.active and T.Skin() then HC.Skin.Light(HC.Skin.tabLight, button) end
        T.Text(button.Text, button.active and "text" or "muted")
        local pageName, tabName = page.name, name
        button:SetScript("OnClick", function() Settings:Show(pageName, tabName) end)
        button:Show()
    end
end

-- Shows or hides the What's new unread badge.  `opened` is true when the
-- player has just opened the page with the badge showing: it plays the
-- turn-in instead of vanishing.
function Settings:RefreshBadges(opened)
    local page = HC.Pages and HC.Pages.whatsNew
    local button = page and self.buttons[page.name]
    local badge = button and button.unreadBadge
    if not badge then return end
    if HC.WhatsNew:Unread() then
        if badge.complete then badge.complete:Stop() end
        badge:SetTexture(BADGE_UNREAD)
        badge:SetAlpha(1)
        badge:Show()
    elseif opened and badge:IsShown() and badge.complete then
        badge:SetTexture(BADGE_READ)
        badge.complete:Play()
        if HC.State().whatsNewSound ~= false then HC.WhatsNew:PlayTurnIn() end
    elseif not (badge.complete and badge.complete:IsPlaying()) then
        badge:Hide()
    end
end

function Settings:RefreshRail()
    local spec = HC.spec.railButton
    local button = self.railButton
    if not (spec and button) then return end
    local label = spec.label
    if type(label) == "function" then label = label() end
    button:SetText(label)
    local active = spec.active and spec.active() or false
    T.Border(button, active and "selected" or "edge")
end

function Settings:Select(name, tab)
    if not self.window then return end
    self:RefreshRail()
    if not (name and self.pages[name]) then name = self.order[1] and self.order[1].name end
    self.selected = name
    local opened = HC.Pages and HC.Pages.whatsNew and name == HC.Pages.whatsNew.name
    if opened then HC.WhatsNew:MarkPageSeen() end
    self:RefreshBadges(opened)
    if HC.Visitor and name == HC.Pages.moreAddons.name and self.window:IsShown() then HC.Visitor:Opened() end
    for pageName, page in pairs(self.pages) do
        local active = pageName == name
        page:SetShown(active)
        local button = self.buttons[pageName]
        if button then
            button:SetEnabled(not active)
            button.activeBar:SetShown(active)
            button.activeBg:SetShown(active)
            T.Text(button.Text, active and "text" or "muted")
            if active and T.Skin() then HC.Skin.Light(HC.Skin.menuLight, button) end
        end
    end
    local page = self.pages[name]
    if page then
        if tab and page.bodies[tab] then page.selectedTab = tab end
        for tabName, body in pairs(page.bodies) do body:SetShown(tabName == page.selectedTab) end
        local spec = page.spec or {}
        self.pageTitle:SetText(spec.title or spec.name or name)
        self.pageDescription:SetText(spec.description or "")
        self:RefreshTabs(page)
        self:RefreshHeaderAction()
        self:RefreshProfileTag()
        -- A reopened page re-reads values that changed while it was hidden.
        if page.hcRefreshAll then page.hcRefreshAll() end
    end
end

-- Open a page and draw the eye to one setting: scroll it into view and pulse
-- its row twice.  `setting` is the row's label.  Returns the row, if found.
local PULSE_TIME, PULSES = 1.6, 2
local pulser = CreateFrame("Frame")
pulser:Hide()
pulser:SetScript("OnUpdate", function(self, elapsed)
    local row = self.row
    self.elapsed = (self.elapsed or 0) + elapsed
    if not row or self.elapsed >= PULSE_TIME then
        if row then row.hcPulse:Hide() end
        self.row = nil
        self:Hide()
        return
    end
    local phase = self.elapsed / PULSE_TIME * PULSES * math.pi
    row.hcPulse:SetAlpha(0.35 * math.abs(math.sin(phase)))
end)
Settings.pulser = pulser

-- Inspect only within the body content: inactive pages and tabs are hidden
-- too, but that must not remove their settings from search. A gated section
-- can name the row that enables it with hcParentRow.
local function focusRow(row, content, seen)
    seen = seen or {}
    if not row or seen[row] then return nil end
    seen[row] = true
    local node, target = row, row
    while node and node ~= content do
        if node.IsShown and not node:IsShown() then
            local parentRow = node.hcParentRow
            if type(parentRow) ~= "table" and type(parentRow) ~= "userdata" then return nil end
            return focusRow(parentRow, content, seen)
        end
        node = node.GetParent and node:GetParent()
    end
    return target
end

function Settings:Focus(name, setting, tab)
    if not self:Show(name, tab) then return nil end
    local page = self.pages[self.selected]
    if not page then return nil end
    local row, body
    for tabName, candidate in pairs(page.bodies or {}) do
        local found = candidate.hcRows and candidate.hcRows[setting]
        if found and (not tab or tabName == tab) then
            row, body = found, candidate
            if tabName ~= page.selectedTab then self:Select(self.selected, tabName) end
            break
        end
    end
    row = row and focusRow(row, body.content)
    if not row then return nil end
    -- Scroll so the row sits a little below the top of the view.
    local scroll, content = body.scroll, body.content
    if scroll and content and row.GetTop and content.GetTop then
        local rowTop, contentTop = row:GetTop(), content:GetTop()
        if rowTop and contentTop then
            local range = scroll:GetVerticalScrollRange() or 0
            scroll:SetVerticalScroll(math.max(0, math.min(range, contentTop - rowTop - 40)))
        end
    end
    if not row.hcPulse then
        row.hcPulse = row:CreateTexture(nil, "BACKGROUND", nil, 3)
        row.hcPulse:SetAllPoints()
        T.Fill(row.hcPulse, "accent")
    end
    if pulser.row and pulser.row ~= row then pulser.row.hcPulse:Hide() end
    row.hcPulse:SetAlpha(0)
    row.hcPulse:Show()
    pulser.row, pulser.elapsed = row, 0
    pulser:Show()
    return row
end

-- The name of the profiles page, from the page list, so it works before the
-- window is built.  nil for an addon without profiles.
function Settings:ProfilesPageName()
    for _, spec in ipairs(self.queue) do
        if spec.profilesPage then return spec.name end
    end
    return self.profilesPageName
end

-- ── Settings search ────────────────────────────────────────────────────────
-- A box in the header finds a setting by page, tab, label or tooltip text
-- and jumps to it with Settings:Focus.  Every page builds when the window
-- does, and each row registers its label in its body's hcRows, so the index
-- is read fresh from those on every search.

Settings.SEARCH_LIMIT = 8
Settings.SEARCH_WIDTH = 220

local function plain(value)
    if type(value) == "function" then
        local ok, result = pcall(value)
        value = ok and result or nil
    end
    if type(value) ~= "string" then return "" end
    return (value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

local function words(query)
    local list = {}
    for word in tostring(query or ""):lower():gmatch("%S+") do list[#list + 1] = word end
    return list
end

-- Matches for a query, best first: { page, title, tab, label, text }.
-- A label that starts with the query ranks first, then a label containing
-- it, then a match anywhere in page, tab, label and tooltip.
function Settings:Search(query, limit)
    local terms = words(query)
    if #terms == 0 or not self.window then return {} end
    local whole = table.concat(terms, " ")
    local found = {}
    for order, spec in ipairs(self.order or {}) do
        local page = self.pages[spec.name]
        local title = spec.title or spec.name
        local multi = page and page.tabs and #page.tabs > 1
        for tabIndex, tab in ipairs(page and page.tabs or {}) do
            local body = page.bodies and page.bodies[tab]
            for label, row in pairs(body and body.hcRows or {}) do
                local visible = focusRow(row, body.content) ~= nil
                if visible and type(label) == "string" then
                    local hay = (title .. " " .. (multi and tab or "") .. " " .. label .. " "
                        .. plain(row.hcHint) .. " " .. (row.hcActionText or "")):lower()
                    local all = true
                    for _, term in ipairs(terms) do
                        if not hay:find(term, 1, true) then all = false; break end
                    end
                    if all then
                        local lower = label:lower()
                        local rank = lower:sub(1, #whole) == whole and 1 or (lower:find(whole, 1, true) and 2 or 3)
                        found[#found + 1] = { page = spec.name, title = title, tab = tab, label = label,
                            text = title .. " \226\128\186 " .. (multi and (tab .. " \226\128\186 ") or "") .. label,
                            rank = rank, order = order, tabIndex = tabIndex }
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.order ~= b.order then return a.order < b.order end
        if a.tabIndex ~= b.tabIndex then return a.tabIndex < b.tabIndex end
        return a.label < b.label
    end)
    limit = limit or self.SEARCH_LIMIT
    for index = #found, limit + 1, -1 do found[index] = nil end
    return found
end

function Settings:CreateSearch(header)
    local box = CreateFrame("EditBox", nil, header, "BackdropTemplate")
    box:SetSize(self.SEARCH_WIDTH, HC.Skin and HC.Skin.Offered() and 22 or 24)
    box:SetPoint("TOPRIGHT", header, "TOPRIGHT", self.toolRight, self.toolTop)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetTextInsets(8, 24, 0, 0)
    if box.SetMaxLetters then box:SetMaxLetters(60) end
    T.Surface(box, "field", "edge")
    local placeholder = UI.FontString(box, "GameFontHighlightSmall", "muted")
    placeholder:SetPoint("LEFT", 9, 0)
    placeholder:SetText("Search settings")
    box.placeholder = placeholder

    local dismiss = CreateFrame("Button", nil, UIParent)
    dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
    dismiss:SetFrameLevel(199)
    dismiss:SetAllPoints(UIParent)
    dismiss:EnableMouse(true)
    dismiss:Hide()
    local results = CreateFrame("Frame", HC.FrameName("SettingsSearch"), UIParent, "BackdropTemplate")
    results:SetFrameStrata("FULLSCREEN_DIALOG")
    results:SetFrameLevel(200)
    results:SetClampedToScreen(true)
    results:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -4)
    T.Surface(results, "menu", "menuEdge")
    results:SetScript("OnHide", function()
        dismiss:Hide()
        if not box.clear then return end
        box.clear:SetFrameStrata(box:GetFrameStrata())
        box.clear:SetFrameLevel(box:GetFrameLevel() + 1)
    end)
    dismiss:SetScript("OnClick", function()
        results:Hide()
        if box.ClearFocus then box:ClearFocus() end
    end)
    results:Hide()
    results.rows = {}
    local empty = UI.FontString(results, "GameFontHighlightSmall", "muted")
    empty:SetPoint("TOPLEFT", 12, -10)
    empty:SetText("No matches")
    results.empty = empty

    box:SetScript("OnTextChanged", function() Settings:UpdateSearch() end)
    box:SetScript("OnEnterPressed", function()
        local first = results.matches and results.matches[1]
        if first then Settings:PickSearch(first) else Settings:ClearSearch() end
    end)
    box:SetScript("OnEscapePressed", function() Settings:ClearSearch() end)
    box:SetScript("OnEditFocusGained", function() Settings:UpdateSearch() end)
    UI.ClearButton(box, function() Settings:ClearSearch() end)
    UI.AttachHint(box, "Settings search", "Find a setting by name. Enter opens the first match.")
    self.searchBox, self.searchResults, self.searchDismiss = box, results, dismiss
    return box
end

local function resultRow(results, index)
    local row = results.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, results, "BackdropTemplate")
    T.Surface(row, "transparent")
    row.label = UI.FontString(row, "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", 8, 0)
    row.label:SetPoint("RIGHT", -8, 0)
    row.label:SetJustifyH("LEFT")
    if row.label.SetWordWrap then row.label:SetWordWrap(false) end
    row:HookScript("OnEnter", function(self) self:SetBackdropColor(T.Unpack("menuActive")) end)
    row:HookScript("OnLeave", function(self) self:SetBackdropColor(T.Unpack("transparent")) end)
    row:SetScript("OnClick", function(self)
        if self.match then Settings:PickSearch(self.match) end
    end)
    results.rows[index] = row
    return row
end

function Settings:UpdateSearch()
    local box, results = self.searchBox, self.searchResults
    if not (box and results) then return end
    local text = box:GetText() or ""
    box.placeholder:SetShown(text == "")
    local ok, matches = pcall(self.Search, self, text)
    if not ok then matches = {} end
    results.matches = matches
    if text:match("^%s*$") then results:Hide(); return end
    local width = math.max(self.SEARCH_WIDTH, 300)
    local inset = UI.MenuInset()
    for index, match in ipairs(matches) do
        local row = resultRow(results, index)
        row.match = match
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", inset, -inset - (index - 1) * 24)
        row:SetSize(width - inset * 2, 24)
        row.label:SetText(match.text)
        row:SetBackdropColor(T.Unpack("transparent"))
        row:Show()
    end
    for index = #matches + 1, #results.rows do results.rows[index]:Hide() end
    results.empty:SetShown(#matches == 0)
    results:SetSize(width, math.max(1, #matches) * 24 + inset * 2)
    self.searchDismiss:Show()
    results:Show()
    -- Above the sheet that catches clicks outside the results.
    box.clear:SetFrameStrata("FULLSCREEN_DIALOG")
    box.clear:SetFrameLevel(201)
end

function Settings:PickSearch(match)
    self:ClearSearch()
    return self:Focus(match.page, match.label, match.tab)
end

function Settings:ClearSearch()
    local box = self.searchBox
    if not box then return end
    if self.searchResults then self.searchResults:Hide() end
    if (box:GetText() or "") ~= "" then box:SetText("") end
    box.placeholder:Show()
    box.clear:Hide()
    if box.ClearFocus then box:ClearFocus() end
end

-- The box follows the "Settings search" setting on Visibility.
function Settings:RefreshSearch()
    local box = self.searchBox
    if not box then return end
    local state = HC.State()
    local shown = not (state and state.settingsSearch == false)
    if not shown then self:ClearSearch() end
    box:SetShown(shown)
    self:LayoutHeaderTools()
end

-- Search and the optional page action share a row above the tabs. Reserve
-- their actual space so the page description cannot run underneath them.
function Settings:LayoutHeaderTools()
    local header, action, box = self.header, self.headerAction, self.searchBox
    if not header then return end
    local searchShown = box and box:IsShown()
    local actionShown = action and action:IsShown()
    local reserved = searchShown and (box:GetWidth() + 12) or 0
    if action then
        action:ClearAllPoints()
        if searchShown then
            action:SetPoint("RIGHT", box, "LEFT", -12, 0)
        else
            action:SetPoint("TOPRIGHT", header, "TOPRIGHT", self.toolRight, self.toolTop)
        end
        if actionShown then reserved = reserved + action:GetWidth() + 12 end
    end
    if self.pageDescription then
        self.pageDescription:SetWidth(math.max(1, (self.headerWidth or 0) - UI.PAD * 2 - 5 - reserved))
    end
end

-- Main pages show the active profile unless profileScope is false. It may
-- also be a function of the selected tab for pages mixing shared and profiled settings.
function Settings:RefreshProfileTag()
    local tag = self.profileTag
    if not tag then return end
    local page = self.selected and self.pages[self.selected]
    local spec = page and page.spec or {}
    for _, other in pairs(self.pages) do
        if other.spec and other.spec.profilesPage then self.profilesPageName = other.spec.name end
    end
    local profiles = HC.Profiles
    local active
    local scope = spec.profileScope
    if type(scope) == "function" then scope = scope(page.selectedTab) end
    if profiles and profiles.PageStatus and spec.group == "main" and not spec.profilesPage and scope ~= false then
        active = profiles:PageStatus()
    end
    if not active then tag:Hide(); return end
    tag.Text:SetText("Profile: " .. active)
    tag.hcHintTitle, tag.hcHint = "Profile", "Click to manage profiles."
    tag:SetWidth((tag.Text.GetStringWidth and tag.Text:GetStringWidth() or 160) + 20)
    tag:SetEnabled(self.profilesPageName ~= nil)
    tag:Show()
end

-- spec.headerAction = { text = "..." or fn, onClick = fn, hint = "..."? }
function Settings:RefreshHeaderAction()
    local button = self.headerAction
    if not button then return end
    local page = self.selected and self.pages[self.selected]
    local spec = page and page.spec and page.spec.headerAction
    button.hcSpec = spec
    if not spec then button:Hide(); self:LayoutHeaderTools(); return end
    local text = spec.text
    if type(text) == "function" then text = text() end
    button:SetText(tostring(text or ""))
    if spec.hint then
        if not button.hcHinted then UI.AttachHint(button, "", "") end
        button.hcHinted = true
        button.hcHintTitle, button.hcHint = tostring(text or ""), spec.hint
    else
        button.hcHint = nil
    end
    button:Show()
    self:LayoutHeaderTools()
end

-- Shows Reload UI in the footer, with why as its hint.  No addon needs a
-- reload button by default (Kevin, 2026-11-10): call this only when a change
-- really takes effect after a reload.
function Settings:RequestReload(reason)
    self.reloadReason = reason or "Some changes take effect after a reload."
    if self.reloadButton then self.reloadButton:Show() end
end

-- Takes the button away again when the choice behind it is undone, unless
-- something else has asked for a reload since.
function Settings:CancelReload(reason)
    if self.reloadReason ~= reason then return end
    self.reloadReason = nil
    if self.reloadButton then self.reloadButton:Hide() end
end

-- The Theme dropdown, for addons that offer painted themes (spec.skins).
function Settings:CreateThemeSelect(footer, x, y)
    local Skin = HC.Skin
    if not (Skin and Skin.Offered()) then return end
    local label = UI.FontString(footer, "GameFontHighlightSmall", "muted")
    label:SetPoint("LEFT", x, y)
    label:SetText("Theme")
    local button = UI.SelectButton(footer, 146, 28)
    button:SetPoint("LEFT", label, "RIGHT", 10, 0)
    button.hcMenuUp, button.hcMenuWidth = true, 180
    local function refresh() button:SetText(Skin.Label(Skin.Using())) end
    UI.SelectMenu(button, function()
        local labels = {}
        local keys, headings, notes = Skin.Choices()
        for index, key in ipairs(keys) do labels[index] = Skin.Label(key) end
        return keys, labels, headings, notes
    end, Skin.Using, function(key)
        Skin.Choose(key)
        refresh()
    end)
    UI.AttachHint(button, "Theme", "How " .. HC.name .. "'s windows look. The random ones change it each time you open settings.")
    refresh()
    self.themeSelect = button
    return button
end

function Settings:IsShown()
    return self.window and self.window:IsShown() or false
end

-- Open settings, optionally on a named page and tab.
function Settings:Show(name, tab)
    if HC.spec.hideInCombat and InCombatLockdown and InCombatLockdown() then
        HC.Print("settings open after combat")
        return false
    end
    if HC.spec.canOpen then
        local ok, reason = HC.spec.canOpen()
        if not ok then
            if reason then HC.Print(reason) end
            return false
        end
    end
    if HC.Skin then HC.Skin.Opening() end
    local built, err = pcall(self.Create, self)
    if not built or not self.window then
        HC.Print("settings could not be built: " .. tostring(err))
        return false
    end
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() then
        if HideUIPanel then HideUIPanel(SettingsPanel) else SettingsPanel:Hide() end
    end
    self.selected = name or self.selected
    self.window:Show()
    self.window:Raise()
    self:Select(self.selected, tab)
    return true
end

function Settings:Hide()
    if self.window then self.window:Hide() end
end

function Settings:Toggle(name)
    if self:IsShown() and not name then self:Hide() else self:Show(name) end
end

-- Blizzard's Options > AddOns tree gets a small launcher for the real window.
function Settings:CreateLauncher()
    if self.launcher then return end
    local panel = CreateFrame("Frame", HC.FrameName("OptionsLauncher"))
    panel.name = HC.name
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(HC.name)
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(210, 28)
    open:SetPoint("TOPLEFT", 16, -54)
    open:SetText("Open " .. HC.name .. " settings")
    open:SetScript("OnClick", function() Settings:Show() end)
    local build = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    build:SetPoint("TOPLEFT", 16, -98)
    build:SetText("Version " .. tostring(HC.VERSION_TEXT))
    if _G.Settings and _G.Settings.RegisterCanvasLayoutCategory then
        local category = _G.Settings.RegisterCanvasLayoutCategory(panel, HC.name, HC.name)
        _G.Settings.RegisterAddOnCategory(category)
        self.category = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        self.category = panel
    end
    self.launcher = panel
end
