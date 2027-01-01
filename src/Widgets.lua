local addonName, ns = ...
local HC = ns.HammerCore
local T = HC.Theme

-- Settings controls.  Each builder takes the page panel and a y offset and
-- returns the control plus the y for the next row, so pages read as a
-- straight run of assignments rather than hand-counted offsets.  Every
-- control registers a refresh on panel.hcRefresh so values changed by a slash
-- command, the minimap button or another page are pulled back in on show.

local UI = {}
HC.UI = UI

UI.PAD = 24
-- The window sets this to its real content width before it builds pages.
UI.CONTENT_WIDTH = 540
-- Every setting sits in a cell this tall: label on the left, control on the
-- right.  A page in two columns pairs cells into one striped row.
UI.CELL_H = 40
UI.CELL_INSET = 14

local function refreshAll(panel)
    if panel.hcRefreshAll then panel.hcRefreshAll() end
end

local function onRefresh(panel, fn)
    panel.hcRefresh = panel.hcRefresh or {}
    panel.hcRefresh[#panel.hcRefresh + 1] = fn
end
UI.OnRefresh = onRefresh

local function resolve(value)
    if type(value) == "function" then return value() end
    return value
end

-- ── Cell layout ────────────────────────────────────────────────────────────
-- Pages stack settings top to bottom by passing y along.  In two columns a
-- left cell leaves y where it was, so the next cell lands beside it; anything
-- else placed at that y (a header, text, a card) first moves below the pair.
-- Rows alternate a quiet stripe, and a filled two-column row has a centre rule.

local function layout(panel)
    local state = rawget(panel, "hcLayout")
    if not state then
        state = { columns = panel.hcColumns or 1, open = false, stripe = 0 }
        panel.hcLayout = state
    end
    return state
end

-- Sets one or two columns for the cells that follow.
function UI.Columns(panel, count, y)
    y = UI.Flush(panel, y)
    layout(panel).columns = count == 2 and 2 or 1
    return y
end

-- Closes a half-filled two-column row; returns the y below it.  Any y
-- inside the open row (callers often pass y - 4 for a little air) lands
-- below it, so nothing is drawn over the half row.
function UI.Flush(panel, y)
    local state = rawget(panel, "hcLayout")
    if state and state.open then
        state.open = false
        return math.min(y, state.rowY - state.rowH - 4)
    end
    return y
end

-- Claims a cell at y.  Returns x, width, the y for whatever comes next, and
-- the cell's slot: { stripe, columns, left }.  The row draws its own stripe
-- (see UI.Row), so a page that moves rows later moves their stripes too.
function UI.PlaceCell(panel, y, height)
    local state = layout(panel)
    height = height or UI.CELL_H
    if state.columns == 2 then
        local half = math.floor((UI.CONTENT_WIDTH - 1) / 2)
        if state.open and state.rowY == y then
            state.open = false
            -- The pair is complete, so the centre rule now separates something.
            local rule = state.leftSlot and state.leftSlot.rule
            if rule then rule:Show() end
            return UI.PAD + half + 1, half, y - math.max(height, state.rowH) - 4,
                { stripe = state.stripe, columns = 2, left = false }
        end
        state.stripe = state.stripe + 1
        state.open, state.rowY, state.rowH = true, y, height
        state.leftSlot = { stripe = state.stripe, columns = 2, left = true }
        return UI.PAD, half, y, state.leftSlot
    end
    state.open = false
    state.stripe = state.stripe + 1
    return UI.PAD, UI.CONTENT_WIDTH, y - height - 4, { stripe = state.stripe, columns = 1, left = true }
end

-- A row's stripe: the full content width from the row's left edge, so a
-- left cell also paints behind its right-hand neighbour.
local function stripe(row, slot, height)
    if not (slot and slot.left) then return end
    local fill = row:CreateTexture(nil, "BACKGROUND")
    T.Fill(fill, slot.stripe % 2 == 1 and "stripe" or "content")
    fill:SetPoint("TOPLEFT", row, "TOPLEFT")
    fill:SetSize(UI.CONTENT_WIDTH, height)
    row.hcStripe = fill
    if slot.columns == 2 then
        -- Hidden until a right-hand cell joins the row: a lone cell has
        -- nothing to divide.
        local rule = T.Fill(row:CreateTexture(nil, "BORDER"), "edge")
        rule:SetSize(1, height - 12)
        rule:SetPoint("TOPLEFT", row, "TOPLEFT", math.floor((UI.CONTENT_WIDTH - 1) / 2), -6)
        rule:Hide()
        row.hcRule, slot.rule = rule, rule
    end
end
UI.Stripe = stripe

-- Starts the stripes again, as each section does.
function UI.RestartStripes(panel)
    layout(panel).stripe = 0
end

-- Hints live in a tooltip rather than a second grey line under every control.
function UI.AttachHint(control, title, hint)
    if not hint then return end
    control.hcHintTitle, control.hcHint = title, hint
    if control.hcHintAttached then return end
    control.hcHintAttached = true
    control:HookScript("OnEnter", function(self)
        if not self.hcHint then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        local titleText = resolve(self.hcHintTitle)
        GameTooltip:SetText(type(titleText) == "string" and titleText or HC.name, T.Unpack("accent"))
        GameTooltip:AddLine(resolve(self.hcHint), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    control:HookScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end

function UI.AttachTitleHint(parent, fontString, title, hint)
    if not hint then return end
    local region = CreateFrame("Frame", nil, parent)
    region:SetPoint("TOPLEFT", fontString, "TOPLEFT", -2, 2)
    region:SetPoint("BOTTOMRIGHT", fontString, "BOTTOMRIGHT", 2, -2)
    region:EnableMouse(true)
    UI.AttachHint(region, title, hint)
    return region
end

function UI.FontString(parent, template, role)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    T.Text(fs, role or "text")
    return fs
end

-- ── Primitive controls ─────────────────────────────────────────────────────

function UI.CheckButton(parent)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    if T.IsClassic() then
        -- Blizzard's own checkbox art, the gold tick included.
        btn:SetSize(22, 22)
        btn:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        btn:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
        btn.check = btn:CreateTexture(nil, "ARTWORK")
        btn.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        btn.check:SetAllPoints()
    else
        btn:SetSize(18, 18)
        T.Surface(btn, "rail", "edge")
        btn.check = T.Fill(btn:CreateTexture(nil, "ARTWORK"), "selected")
        btn.check:SetPoint("TOPLEFT", 2, -2)
        btn.check:SetPoint("BOTTOMRIGHT", -2, 2)
    end
    btn.Text = UI.FontString(btn)
    btn.Text:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    btn.Text:SetJustifyH("LEFT")
    btn.SetChecked = function(self, checked)
        self.checked = checked and true or false
        self.check:SetShown(self.checked)
        if not T.IsClassic() then T.Border(self, self.checked and "selected" or "edge") end
    end
    btn.GetChecked = function(self) return self.checked end
    btn:SetChecked(false)
    return btn
end

-- A round-ended bar filling a switch's track, `inset` in from its edge.
local function pill(track, level, inset)
    local tall, parts = track:GetHeight() - 2 * inset, {}
    for index, side in ipairs({ "LEFT", "RIGHT" }) do
        local cap = T.Icon(track:CreateTexture(nil, "ARTWORK", nil, level), "Circle.tga")
        cap:SetSize(tall / 2, tall)
        cap:SetPoint(side, index == 1 and inset or -inset, 0)
        if cap.SetTexCoord then cap:SetTexCoord((index - 1) / 2, index / 2, 0, 1) end
        parts[index] = cap
    end
    local middle = track:CreateTexture(nil, "ARTWORK", nil, level)
    middle:SetTexture("Interface\\Buttons\\WHITE8X8")
    middle:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", parts[2], "BOTTOMLEFT")
    parts[3] = middle
    return parts
end

local function tint(parts, role)
    for _, part in ipairs(parts) do
        if part.SetVertexColor then part:SetVertexColor(T.Unpack(role)) end
    end
end

-- An on/off switch: a pill track with a round knob.  The button covers its
-- whole cell, so clicking the label works too; .Text is that label.
function UI.Switch(parent)
    local btn = CreateFrame("Button", nil, parent)
    btn.Text = UI.FontString(btn)
    btn.Text:SetPoint("LEFT", UI.CELL_INSET, 0)
    btn.Text:SetJustifyH("LEFT")
    if btn.Text.SetWordWrap then btn.Text:SetWordWrap(false) end
    local track = CreateFrame("Frame", nil, btn)
    track:SetSize(40, 20)
    track:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    btn.Text:SetPoint("RIGHT", track, "LEFT", -12, 0)
    local painted = T.Skin() ~= nil
    -- A painted window gets a dark slot with a thin rim, so it shows on any board.
    local rim = painted and pill(track, 1, 0) or nil
    local slot = pill(track, 2, painted and 1 or 0)
    local knob = T.Icon(track:CreateTexture(nil, "OVERLAY"), "Circle.tga")
    knob:SetSize(14, 14)
    if painted then HC.Skin.Part(knob, "knob", 20) end
    btn.track, btn.knob, btn.slot = track, knob, slot
    local function paint(self)
        tint(slot, self.checked and "accent" or painted and "field" or "edge")
        if rim then tint(rim, self.checked and "accent" or "menuEdge") end
        knob:ClearAllPoints()
        if self.checked then
            knob:SetPoint("RIGHT", track, "RIGHT", -3, 0)
            knob:SetVertexColor(T.Unpack("field"))
        else
            knob:SetPoint("LEFT", track, "LEFT", 3, 0)
            knob:SetVertexColor(T.Unpack("muted"))
        end
        if painted then knob:SetVertexColor(1, 1, 1) end
        local enabled = self.enabled ~= false
        track:SetAlpha(enabled and 1 or 0.4)
        T.Text(self.Text, enabled and "text" or "muted")
    end
    btn.SetChecked = function(self, checked)
        self.checked = checked and true or false
        paint(self)
    end
    btn.GetChecked = function(self) return self.checked end
    local setEnabled = btn.SetEnabled
    btn.SetEnabled = function(self, enabled)
        if setEnabled then setEnabled(self, enabled) end
        self.enabled = enabled and true or false
        paint(self)
    end
    btn:SetChecked(false)
    return btn
end

-- Buttons keep a quiet surface so actions are visibly clickable without
-- turning every setting into a card.  variant: nil, "primary" or "danger".
-- "quiet" and "quietDanger" are for buttons inside a settings row: a soft fill
-- and a thin edge that lights up when you point at it.
local function quietSurface(button, danger)
    local role = danger and "danger" or "accent"
    T.Surface(button, "raised", "edge", "flat")
    local r, g, b = T.Unpack(role)
    local function paint(fill, edge)
        button:SetBackdropColor(r, g, b, fill)
        button:SetBackdropBorderColor(r, g, b, edge)
    end
    local function rest() paint(0.05, 0.28) end
    rest()
    button:HookScript("OnEnter", function(self)
        if self.enabled ~= false then paint(0.16, 0.75) end
    end)
    button:HookScript("OnLeave", rest)
    button:HookScript("OnHide", rest)
end

function UI.Button(parent, width, height, variant)
    local button
    local quiet = variant == "quiet" or variant == "quietDanger"
    if variant == "quietDanger" then variant = "danger" end
    if T.IsClassic() then
        -- The red panel button every 2004 options window used.
        button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(width or 160, height or 22)
        local label = rawget(button, "Text")
        if type(label) ~= "table" then label = button.GetFontString and button:GetFontString() end
        if type(label) ~= "table" then
            label = button:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            label:SetAllPoints()
        end
        button.Text = label
        if variant == "danger" then T.Text(button.Text, "danger") end
    else
        button = CreateFrame("Button", nil, parent, "BackdropTemplate")
        button:SetSize(width or 160, height or 22)
        local border = variant == "danger" and "danger" or variant == "primary" and "accent" or "edge"
        if quiet then
            quietSurface(button, variant == "danger")
        else
            T.Surface(button, "raised", border, "button")
            if T.Skin() then HC.Skin.Pressable(button) end
        end
        button.Text = UI.FontString(button, "GameFontHighlight", variant == "danger" and "danger" or "text")
        button.Text:SetAllPoints()
        button.Text:SetJustifyH("CENTER")
        if not quiet then
            button:HookScript("OnEnter", function(self)
                if self.enabled == false then return end
                self:SetBackdropColor(T.Unpack("hover"))
                if border == "edge" then T.Border(self, "menuEdge") end
            end)
            button:HookScript("OnLeave", function(self)
                self:SetBackdropColor(T.Unpack("raised"))
                T.Border(self, border)
            end)
        end
    end
    button.SetText = function(self, text)
        self.Text:SetText(text or "")
        self.text = text
    end
    button.GetText = function(self) return self.text end
    return button
end

local function chevron(button)
    local arrow = T.Icon(button:CreateTexture(nil, "OVERLAY"), "Chevron.tga", "muted")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -10, 0)
    button.chevron = arrow
end

-- A select is a value field, so a subtle border makes its value readable.
function UI.SelectButton(parent, width, height)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width or 160, height or 28)
    T.Surface(button, "field", "edge")
    button:HookScript("OnEnter", function(self) T.Border(self, "menuEdge") end)
    button:HookScript("OnLeave", function(self) T.Border(self, "edge") end)
    button.Text = UI.FontString(button, "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", 10, 0)
    button.Text:SetPoint("RIGHT", -26, 0)
    button.Text:SetJustifyH("LEFT")
    -- A select shows one line; size the button to its longest choice.
    if button.Text.SetWordWrap then button.Text:SetWordWrap(false) end
    button.SetText = function(self, text)
        self.Text:SetText(text or "")
        self.text = text
    end
    chevron(button)
    return button
end

-- How far a popup's rows sit in from its edge: a painted frame is thicker.
function UI.MenuInset()
    return T.Skin() and 9 or 5
end

-- One popup list shared by every dropdown.  The full-screen click catcher
-- closes it when the player clicks anywhere else, without polling the mouse.
-- choices() returns values, labels; it is re-read on every open so session
-- state (chat windows, known spells) stays current.  It can also return
-- headings, by the entry each one sits above, and notes, shown quietly at the
-- right of an entry.  Headings are only labels: they can't be picked.
-- button.hcMenuWidth makes the list wider than the button.
local function popupMenu(button, choices, get, pick)
    local menu, dismiss, items, titles = nil, nil, {}, {}
    local function paint(item, active, hovered)
        item:SetBackdropColor(T.Unpack((active or hovered) and "menuActive" or T.Quiet("rail")))
        item.activeBar:SetShown(active)
        T.Text(item.label, active and "text" or "muted")
    end
    local function ensure()
        if menu then return end
        dismiss = CreateFrame("Button", nil, UIParent)
        dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
        dismiss:SetFrameLevel(199)
        dismiss:SetAllPoints(UIParent)
        dismiss:EnableMouse(true)
        menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(200)
        menu:SetClampedToScreen(true)
        T.Surface(menu, "menu", "menuEdge")
        menu:SetScript("OnHide", function() dismiss:Hide() end)
        dismiss:SetScript("OnClick", function() menu:Hide() end)
        menu:Hide()
    end
    local function fill()
        local values, labels, headings, notes = choices()
        local width = math.max(button:GetWidth() or 160, button.hcMenuWidth or 0)
        local inset = UI.MenuInset()
        local y, titled = inset, 0
        for index, value in ipairs(values) do
            if headings and headings[index] then
                titled = titled + 1
                local title = titles[titled]
                if not title then
                    title = UI.FontString(menu, "GameFontHighlightSmall", "accent")
                    titles[titled] = title
                end
                title:ClearAllPoints()
                title:SetPoint("TOPLEFT", inset + 6, -y - 10)
                title:SetText(headings[index])
                title:Show()
                y = y + 28
            end
            local item = items[index]
            if not item then
                item = CreateFrame("Button", nil, menu, "BackdropTemplate")
                T.Surface(item, T.Quiet("rail"))
                item.activeBar = T.Fill(item:CreateTexture(nil, "ARTWORK"), "selected")
                item.activeBar:SetPoint("TOPLEFT")
                item.activeBar:SetPoint("BOTTOMLEFT")
                item.activeBar:SetWidth(3)
                item.label = UI.FontString(item, "GameFontHighlightSmall")
                item.label:SetPoint("LEFT", 10, 0)
                item.label:SetJustifyH("LEFT")
                if item.label.SetWordWrap then item.label:SetWordWrap(false) end
                item.note = UI.FontString(item, "GameFontHighlightSmall", "muted")
                item.note:SetPoint("RIGHT", -8, 0)
                item:HookScript("OnEnter", function(self) paint(self, get() == self.value, true) end)
                item:HookScript("OnLeave", function(self) paint(self, get() == self.value, false) end)
                item:SetScript("OnClick", function(self)
                    pick(self.value)
                    menu:Hide()
                end)
                items[index] = item
            end
            local note = notes and notes[index]
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", inset, -y)
            item:SetSize(width - inset * 2, 24)
            y = y + 26
            item.value = value
            item.label:SetText(labels[index] or "—")
            item.label:ClearAllPoints()
            item.label:SetPoint("LEFT", headings and 16 or 10, 0)
            if note then item.label:SetPoint("RIGHT", item.note, "LEFT", -6, 0) else item.label:SetPoint("RIGHT", -8, 0) end
            item.note:SetText(note or "")
            paint(item, get() == value, false)
            item:Show()
        end
        for index = #values + 1, #items do items[index]:Hide() end
        for index = titled + 1, #titles do titles[index]:Hide() end
        menu:SetSize(width, math.max(y, inset + 26) + inset)
    end
    button:SetScript("OnClick", function(self)
        ensure()
        if menu:IsShown() then menu:Hide(); return end
        fill()
        menu:ClearAllPoints()
        if self.hcMenuUp then
            menu:SetPoint("BOTTOMLEFT", self, "TOPLEFT", 0, 5)
        else
            menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -5)
        end
        dismiss:Show()
        menu:Show()
    end)
    return function() if menu then menu:Hide() end end
end
-- For a dropdown outside the page rows; button.hcMenuUp opens it upwards.
UI.SelectMenu = popupMenu

-- ── Row controls ───────────────────────────────────────────────────────────

-- A setting cell: title on the left, the control added by the caller on the
-- right.  row.hcNextY is where the next setting goes.
-- Rows remember their label on the page body, so a link elsewhere can jump
-- to one (HC.Settings:Focus).
local PROFILE_GLYPH = "Interface\\FriendsFrame\\UI-Toast-ChatInviteIcon"
UI.PROFILE_GLYPH_SIZE = 24
UI.PROFILE_INSET = 32

-- Scope applies to subsequently built rows and is inherited by child sections.
-- Shared is the default; scope describes storage, never changes it.
function UI.SetScope(panel, scope)
    assert(scope == "profile" or scope == "shared", "setting scope must be profile or shared")
    panel.hcSettingScope = scope
end

local function settingScope(panel)
    local seen = {}
    while panel and not seen[panel] do
        seen[panel] = true
        if panel.hcSettingScope then return panel.hcSettingScope end
        panel = panel.GetParent and panel:GetParent()
    end
    return "shared"
end

-- Call once near the top of a visible page/tab containing profile-owned rows.
function UI.ScopeLegend(panel, y)
    local owner = panel.hcHeaderOwner or panel
    if owner.hcScopeLegend then return owner.hcScopeLegend, y end
    local text, nextY = UI.Text(panel, "|T" .. PROFILE_GLYPH .. ":24:24|t Profile icon: saved in this profile. Other settings are shared.", y)
    owner.hcScopeLegend = text
    return text, nextY - 8
end

function UI.RegisterRow(parent, row, label)
    local container = row.GetParent and row:GetParent() or parent
    local scope = settingScope(container)
    row.hcSettingScope = scope
    if scope == "profile" and not row.hcScopeIcon then
        -- The switch fills its cell on a child frame. Keep this non-interactive
        -- glyph above that child, with a reserved gutter before the label.
        local marker = CreateFrame("Frame", nil, row)
        marker:SetSize(UI.PROFILE_GLYPH_SIZE, UI.PROFILE_GLYPH_SIZE)
        marker:SetPoint("LEFT", row, "LEFT", 2, 0)
        marker:SetFrameLevel((row:GetFrameLevel() or 0) + 10)
        marker:EnableMouse(false)
        local icon = marker:CreateTexture(nil, "OVERLAY")
        icon:SetTexture(PROFILE_GLYPH)
        icon:SetAllPoints(marker)
        row.hcScopeMarker = marker
        row.hcScopeIcon = icon
    end
    if row.hcScopeIcon then row.hcScopeIcon:SetShown(scope == "profile") end
    if type(row.Title) == "table" or type(row.Title) == "userdata" then
        row.Title:SetPoint("LEFT", scope == "profile" and UI.PROFILE_INSET or UI.CELL_INSET, 0)
    end
    label = resolve(label)
    if type(label) ~= "string" or label == "" then return end
    local owner = parent.hcHeaderOwner or parent
    owner.hcRows = owner.hcRows or {}
    owner.hcRows[label] = row
end

function UI.Row(parent, y, height, title, hint, width)
    local cellHeight = math.max(height or UI.CELL_H, UI.CELL_H)
    local x, cellWidth, nextY, slot = UI.PlaceCell(parent, y, cellHeight)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(cellWidth, cellHeight)
    row:SetPoint("TOPLEFT", x, y)
    stripe(row, slot, cellHeight)
    row.hcNextY, row.hcWidth = nextY, cellWidth
    row.hcColumnCount = slot and slot.columns or 1
    if title ~= nil then
        row.Title = UI.FontString(row)
        row.Title:SetPoint("LEFT", UI.CELL_INSET, 0)
        row.Title:SetJustifyH("LEFT")
        if row.Title.SetWordWrap then row.Title:SetWordWrap(false) end
        row.hcRefreshTitle = function() row.Title:SetText(resolve(title) or "") end
        row.hcRefreshTitle()
    end
    row:EnableMouse(true)
    UI.AttachHint(row, title or HC.name, hint)
    if title ~= nil then UI.RegisterRow(parent, row, title) end
    return row
end

-- Keeps a row's title clear of its control.
local function fitTitle(row, control)
    if row.Title then row.Title:SetPoint("RIGHT", control, "LEFT", -12, 0) end
end

function UI.Check(panel, label, hint, y, get, set, width)
    local row = UI.Row(panel, y, UI.CELL_H, nil, hint, width)
    row.hcHintTitle = label
    UI.RegisterRow(panel, row, label)
    local btn
    if T.IsClassic() then
        -- Classic keeps Blizzard's own checkbox beside its label.
        btn = UI.CheckButton(row)
        btn:SetPoint("LEFT", UI.CELL_INSET, 0)
    else
        btn = UI.Switch(row)
        btn:SetAllPoints(row)
    end
    if row.hcSettingScope == "profile" then
        if T.IsClassic() then btn:SetPoint("LEFT", UI.PROFILE_INSET, 0)
        else btn.Text:SetPoint("LEFT", UI.PROFILE_INSET, 0) end
    end
    btn.Text:SetText(label)
    row.hcCheckbox = btn
    local function toggle()
        btn:SetChecked(not btn:GetChecked())
        set(btn:GetChecked() and true or false)
        refreshAll(panel)
    end
    btn:SetScript("OnClick", toggle)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then toggle() end
    end)
    UI.AttachHint(btn, label, hint)
    local function render() btn:SetChecked(get() and true or false) end
    onRefresh(panel, render)
    render()
    return row, row.hcNextY
end

-- A small button inside a setting's cell, such as "Test" beside a sound
-- switch or a volume slider.  It sits left of the control, or at the cell's
-- right edge when there is none.
--
-- A switch toggles from anywhere in its cell, and the button is only about
-- half the cell's height.  Its click area therefore reaches the cell's top and
-- bottom and the control beside it, so a near miss presses the button instead
-- of quietly turning the setting off.
function UI.CellAction(row, text, width, hint, variant)
    local switch, slider = row.hcCheckbox, row.hcSlider
    local track = switch and switch.track
    local height = 22
    local button = UI.Button(row, width or 52, height, variant or "quiet")
    local left, right = 10, 14
    if track then
        button:SetPoint("RIGHT", track, "LEFT", -right, 0)
        switch.Text:SetPoint("RIGHT", button, "LEFT", -left, 0)
    elseif slider then
        button:SetPoint("RIGHT", slider, "LEFT", -right, 0)
        fitTitle(row, button)
    else
        right = UI.CELL_INSET
        button:SetPoint("RIGHT", row, "RIGHT", -right, 0)
        if switch then switch.Text:SetPoint("RIGHT", button, "LEFT", -left, 0) else fitTitle(row, button) end
    end
    local over = switch or slider
    if over and button.SetFrameLevel and over.GetFrameLevel then
        button:SetFrameLevel((over:GetFrameLevel() or 0) + 2)
    end
    if switch and button.SetHitRectInsets then
        local spare = math.max(0, ((row:GetHeight() or UI.CELL_H) - height) / 2)
        button:SetHitRectInsets(-left, -right, -spare, -spare)
    end
    button:SetText(text)
    if hint then UI.AttachHint(button, text, hint) end
    return button
end

-- A row whose only control is a button: what it's about on the left, what it
-- does on the button.  Use it instead of a button on its own line, which reads
-- as a section heading.  Returns the button and the next y.
function UI.ActionRow(panel, y, title, text, onClick, hint, width, variant)
    local row = UI.Row(panel, y, nil, title, hint)
    local button = UI.CellAction(row, text, width or 90, hint, variant)
    if hint then button.hcHintTitle = title end
    button:SetScript("OnClick", onClick)
    button.hcRow, row.hcAction, row.hcActionText = row, button, text -- the text is searchable
    return button, row.hcNextY
end

function UI.Slider(panel, label, hint, y, minV, maxV, step, get, set, fmt, width, inputScale)
    assert(type(step) == "number" and step > 0, "slider step must be positive")
    inputScale = inputScale or 1
    assert(type(inputScale) == "number" and inputScale > 0, "slider input scale must be positive")
    local row = UI.Row(panel, y, UI.CELL_H, label, hint, width)
    local halfPane = row.hcColumnCount == 2
    local sliderWidth = halfPane and math.max(54, math.min(76, math.floor(row.hcWidth * 0.26)))
        or math.max(90, math.min(160, math.floor(row.hcWidth * 0.34)))
    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(48, 24)
    box:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall or ChatFontNormal)
    T.Text(box,"text")
    box:SetTextInsets(4, 4, 0, 0)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(16)
    T.Surface(box, "field", "edge")
    local s = CreateFrame("Slider", nil, row)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(sliderWidth, 18)
    s:SetPoint("RIGHT", box, "LEFT", -12, 0)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    fitTitle(row, s)
    local fill
    if T.IsClassic() then
        -- Blizzard's slider bar: a bordered groove and the gold thumb.
        local groove = CreateFrame("Frame", nil, s, "BackdropTemplate")
        groove:SetPoint("LEFT", 0, 0)
        groove:SetPoint("RIGHT", 0, 0)
        groove:SetHeight(14)
        groove:SetFrameLevel(math.max(0, s:GetFrameLevel() - 1))
        if groove.SetBackdrop then
            groove:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
                edgeFile = "Interface\\Buttons\\UI-SliderBar-Border", tile = true, tileSize = 8, edgeSize = 8,
                insets = { left = 3, right = 3, top = 6, bottom = 6 } })
        end
        local thumb = s:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        thumb:SetSize(32, 32)
        if s.SetThumbTexture then s:SetThumbTexture(thumb) end
        fill = s:CreateTexture(nil, "ARTWORK")
        fill:Hide()
    else
        local track = T.Fill(s:CreateTexture(nil, "BACKGROUND"), "edge")
        track:SetPoint("LEFT", 6, 0)
        track:SetPoint("RIGHT", -6, 0)
        track:SetHeight(4)
        fill = T.Fill(s:CreateTexture(nil, "ARTWORK"), "accent")
        fill:SetPoint("LEFT", 6, 0)
        fill:SetHeight(4)
        local thumb = T.Icon(s:CreateTexture(nil, "OVERLAY"), "Circle.tga", "accent")
        thumb:SetSize(14, 14)
        if T.Skin() then HC.Skin.Slider(s, track, thumb) end
        if s.SetThumbTexture then s:SetThumbTexture(thumb) end
    end

    row.hcSlider, row.hcValueBox = s, box
    local rendering, editing = false, false
    local function places(v)
        local text=("%.10f"):format(v):gsub("0+$", "")
        return #(text:match("%.(.*)") or "")
    end
    local precision=10^math.max(places(step),places(minV))
    local function snap(v)
        v = math.max(minV, math.min(maxV, v))
        local snapped=math.max(minV, math.min(maxV, minV + math.floor((v - minV) / step + 0.5) * step))
        return math.floor(snapped*precision+0.5)/precision
    end
    local function render(v)
        if row.hcRefreshTitle then row.hcRefreshTitle() end
        if not editing then box:SetText(fmt and fmt(v) or tostring(v)) end
        local ratio = (v - minV) / math.max(1, maxV - minV)
        fill:SetWidth(math.max(0.01, (sliderWidth - 12) * ratio))
    end
    s:SetScript("OnValueChanged", function(_, v)
        -- Snap before storing: some clients report unsnapped values mid-drag.
        v = snap(v)
        render(v)
        if rendering then return end
        set(v)
        refreshAll(panel)
    end)
    local function finish(save)
        if not editing then return end
        local input = tonumber(box:GetText() or "")
        editing = false
        if save and input and input == input and math.abs(input) < math.huge then
            local v = snap(input / inputScale)
            if math.abs(v - get()) > step * 0.000001 then set(v); refreshAll(panel) end
        end
        rendering = true
        s:SetValue(get())
        rendering = false
        render(get())
    end
    box:SetScript("OnEditFocusGained", function()
        editing = true
        box:SetText(("%.10g"):format(get()*inputScale))
        if box.HighlightText then box:HighlightText() end
    end)
    box:SetScript("OnEnterPressed", function() finish(true); box:ClearFocus() end)
    box:SetScript("OnEscapePressed", function() finish(false); box:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function() finish(true) end)
    s:SetScript("OnMouseDown", function() finish(true); box:ClearFocus() end)
    UI.AttachHint(box, label, hint)
    -- The wheel steps the value only while its number is being typed.
    -- Otherwise it scrolls the page: a slider that always took the wheel
    -- stopped the page scrolling once it passed under the pointer, and
    -- changed its setting without the player meaning to.
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        if not editing then
            local scroller = self:GetParent()
            while scroller and not (scroller.GetVerticalScroll and scroller:GetScript("OnMouseWheel")) do
                scroller = scroller:GetParent()
            end
            if scroller then scroller:GetScript("OnMouseWheel")(scroller, delta) end
            return
        end
        finish(true); box:ClearFocus()
        local current = self:GetValue() or get()
        self:SetValue(math.max(minV, math.min(maxV, current + delta * step)))
    end)
    UI.AttachHint(s, label, hint)
    local function refresh()
        rendering = true
        s:SetValue(get())
        rendering = false
        render(get())
    end
    onRefresh(panel, refresh)
    refresh()
    return row, row.hcNextY
end

-- A labelled select.  values/labels may be tables or functions.
-- buttonWidth widens the select for long choices.  offset is ignored: the
-- select sits at the right of its cell.
function UI.Dropdown(panel, label, hint, y, values, labels, get, set, width, offset, buttonWidth)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint, width)
    local wide = math.min(buttonWidth or 180, math.floor(row.hcWidth * 0.55))
    local button = UI.SelectButton(row, wide, 28)
    button:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    fitTitle(row, button)
    local function choices() return resolve(values), resolve(labels) end
    local function render()
        local vals, labs = choices()
        local current = get()
        for index, value in ipairs(vals) do
            if current == value then button:SetText(labs[index]); return end
        end
        -- A stored choice that is no longer offered shows the first option.
        button:SetText(labs[1] or "—")
    end
    row.hcCloseMenu = popupMenu(button, choices, get, function(value)
        set(value)
        render()
        refreshAll(panel)
    end)
    UI.AttachHint(button, label, hint)
    onRefresh(panel, render)
    render()
    return row, row.hcNextY, button
end

-- A select whose choices can change after the page is built (chat windows,
-- known spells): a small title above a wide select.
-- optionsFn() returns values, labels.
function UI.DynamicDropdown(panel, label, hint, y, optionsFn, get, set, width)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint)
    local button = UI.SelectButton(row, math.min(width or 240, math.floor(row.hcWidth * 0.6)), 28)
    button:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    fitTitle(row, button)
    local function render()
        local values, labels = optionsFn()
        local current = get()
        for index, value in ipairs(values) do
            if value == current then button:SetText(labels[index]); return end
        end
        -- The stored choice is no longer offered: show the first option.
        button:SetText(labels[1] or "—")
    end
    row.hcCloseMenu = popupMenu(button, optionsFn, get, function(value)
        set(value)
        render()
        refreshAll(panel)
    end)
    UI.AttachHint(button, label, hint)
    onRefresh(panel, render)
    render()
    return row, row.hcNextY, button
end

-- Two labelled selects under one heading.
-- left/right = { label, values, labels, get, set, hint? }; values and labels
-- may be functions.  Returns leftButton, rightButton, next y.
function UI.DropdownPair(panel, heading, y, left, right)
    y = UI.Flush(panel, y)
    local groupTitle = UI.FontString(panel, "GameFontHighlight", "accent")
    groupTitle:SetPoint("TOPLEFT", UI.PAD, y)
    groupTitle:SetText(heading)
    local function choice(x, spec)
        local title = UI.FontString(panel, "GameFontHighlightSmall", "muted")
        title:SetPoint("TOPLEFT", x, y - 20)
        title:SetText(spec.label)
        local button = UI.SelectButton(panel, 150, 30)
        button:SetPoint("TOPLEFT", x, y - 35)
        button.hcTitle = title
        local function choices() return resolve(spec.values), resolve(spec.labels) end
        local function render()
            local values, labels = choices()
            local current = spec.get()
            local text = labels[1] or "—"
            for index, value in ipairs(values) do
                if value == current then text = labels[index] end
            end
            button:SetText(text)
        end
        popupMenu(button, choices, spec.get, function(value)
            spec.set(value)
            render()
            refreshAll(panel)
        end)
        UI.AttachHint(button, heading .. " - " .. spec.label, spec.hint)
        UI.AttachTitleHint(panel, title, heading .. " - " .. spec.label, spec.hint)
        onRefresh(panel, render)
        render()
        return button
    end
    local leftButton = choice(UI.PAD, left)
    local rightButton = choice(UI.PAD + 190, right)
    return leftButton, rightButton, y - 76
end

-- A menu of radio modes and combinable conditions, summarised on the button.
-- spec = { items = { { label, radio?, heading?, get, set, disabled? } }, summary = fn }
-- label and disabled may be functions; they are re-read each time it opens.
-- A tick list that drops from `btn`.  spec = { items = { { label, get, set,
-- radio?, disabled?, heading? } }, summary() }; render() relabels btn.
local function checklist(btn, panel, spec, render)
    local menu, dismiss, controls
    local function refreshChecks()
        for _, control in ipairs(controls) do
            local item = control.item
            control.check:SetChecked(item.get() and true or false)
            control.check.Text:SetText(resolve(item.label))
            T.Text(control.check.Text, resolve(item.disabled) and "muted" or "text")
        end
    end
    local function ensure()
        if menu then return end
        dismiss = CreateFrame("Button", nil, UIParent)
        dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
        dismiss:SetFrameLevel(199)
        dismiss:SetAllPoints(UIParent)
        dismiss:EnableMouse(true)
        menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(200)
        menu:SetClampedToScreen(true)
        T.Surface(menu, "menu", "menuEdge")
        local inset = UI.MenuInset()
        local menuWidth, cursorY = btn:GetWidth(), -inset
        controls = {}
        -- spec.bulk: Select all / Deselect all across the top, as in
        -- Blizzard's own filter menus. true sets every tickable item; a
        -- function(selected) does it the addon's way (keeping one, say).
        if spec.bulk then
            local function bulk(selected)
                if type(spec.bulk) == "function" then
                    spec.bulk(selected)
                else
                    for _, item in ipairs(spec.items) do
                        if not item.heading and not item.radio and not resolve(item.disabled) then item.set(selected) end
                    end
                end
                refreshAll(panel)
                render()
                refreshChecks()
            end
            local all = UI.Link(menu, "Select all", function() bulk(true) end)
            all:SetPoint("TOPLEFT", 12, cursorY - 6)
            local none = UI.Link(menu, "Deselect all", function() bulk(false) end)
            none:SetPoint("LEFT", all, "RIGHT", 14, 0)
            cursorY = cursorY - 28
        end
        for _, item in ipairs(spec.items) do
            if item.heading then
                local heading = UI.FontString(menu, "GameFontDisableSmall", "muted")
                heading:SetPoint("TOPLEFT", 10, cursorY - 3)
                heading:SetText(item.label)
                cursorY = cursorY - 24
            else
                local choice = CreateFrame("Button", nil, menu, "BackdropTemplate")
                choice:SetSize(menuWidth - inset * 2, 26)
                choice:SetPoint("TOPLEFT", inset, cursorY)
                T.Surface(choice, T.Quiet("rail"))
                choice.check = UI.CheckButton(choice)
                choice.check:SetPoint("LEFT", 8, 0)
                -- The tick is drawn by a button of its own; let clicks on it
                -- reach the row, or only the label would respond.
                choice.check:EnableMouse(false)
                if item.radio then choice.check:SetSize(14, 14) end
                choice.check.Text:SetText(resolve(item.label))
                choice.item = item
                choice:SetScript("OnClick", function(self)
                    if resolve(self.item.disabled) then return end
                    if self.item.radio then self.item.set(true) else self.item.set(not self.item.get()) end
                    refreshAll(panel)
                    render()
                    refreshChecks()
                end)
                choice:HookScript("OnEnter", function(self) self:SetBackdropColor(T.Unpack("menuActive")) end)
                choice:HookScript("OnLeave", function(self) self:SetBackdropColor(T.Unpack(T.Quiet("rail"))) end)
                controls[#controls + 1] = choice
                cursorY = cursorY - 28
            end
        end
        menu:SetSize(menuWidth, -cursorY + inset)
        menu:SetScript("OnHide", function() dismiss:Hide() end)
        dismiss:SetScript("OnClick", function() menu:Hide() end)
        menu:Hide()
    end
    btn:SetScript("OnClick", function(self)
        ensure()
        if menu:IsShown() then menu:Hide(); return end
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -5)
        refreshChecks()
        dismiss:Show()
        menu:Show()
    end)
end

function UI.MultiSelect(panel, label, hint, y, spec, width)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint)
    local btn = UI.SelectButton(row, math.min(width or 240, math.floor(row.hcWidth * 0.6)), 28)
    btn:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    fitTitle(row, btn)
    local function render() btn:SetText(spec.summary()) end
    checklist(btn, panel, spec, render)
    UI.AttachHint(btn, label, hint)
    onRefresh(panel, render)
    render()
    return btn, row.hcNextY
end

-- MultiSelect's tick list on a small button with a title above, for cards
-- laid out by hand such as profile rules.  Returns the button and the y below.
function UI.CompactMultiSelect(parent, label, hint, x, y, width, spec)
    local title = UI.FontString(parent, "GameFontHighlightSmall", "muted")
    title:SetPoint("TOPLEFT", x, y)
    title:SetText(label)
    local button = UI.SelectButton(parent, width or 150, 26)
    button:SetPoint("TOPLEFT", x, y - 15)
    button.hcTitle = title
    local function render() button:SetText(spec.summary()) end
    checklist(button, parent, spec, render)
    UI.AttachHint(button, label, hint)
    UI.AttachTitleHint(parent, title, label, hint)
    onRefresh(parent, render)
    render()
    return button, y - 45
end

-- A small x at the end of a search box, there while the box has text in it.
-- Call it after setting the box's own scripts: it hooks OnTextChanged.
-- onClear replaces the usual clearing of the text and focus.
function UI.ClearButton(box, onClear)
    local clear = CreateFrame("Button", nil, box)
    clear:SetSize(20, 20)
    clear:SetPoint("RIGHT", -3, 0)
    local strokes = {}
    local function tint(colour)
        for _, stroke in ipairs(strokes) do T.Fill(stroke, colour) end
    end
    for index, angle in ipairs({ 0.785, -0.785 }) do
        local stroke = clear:CreateTexture(nil, "OVERLAY")
        stroke:SetSize(11, 1.5)
        stroke:SetPoint("CENTER")
        if stroke.SetRotation then stroke:SetRotation(angle) end
        strokes[index] = stroke
    end
    tint("muted")
    local function paint() clear:SetShown((box:GetText() or "") ~= "") end
    clear:SetScript("OnEnter", function() tint("text") end)
    clear:SetScript("OnLeave", function() tint("muted") end)
    clear:SetScript("OnHide", function() tint("muted") end)
    clear:SetScript("OnClick", function()
        if onClear then onClear() else box:SetText(""); box:ClearFocus() end
        paint()
    end)
    box:HookScript("OnTextChanged", paint)
    paint()
    box.clear = clear
    return clear
end

-- A searchable list for large catalogues such as the client's emotes.
-- It is as tall as its entries, up to PICKER_ROWS, and scrolls beyond that.
-- Only the rows near the ones on screen exist, so a list can hold thousands.
-- spec = { items = function() -> { { value, label } }, get, set, width,
--          label = function(value) }, where label saves building every item to
-- name the chosen one.
local PICKER_ROWS, PICKER_ROW_H, PICKER_POOL = 12, 22, 40
function UI.SearchPicker(panel, label, hint, y, spec, width, offset)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint, width)
    local pickerWidth = math.min(spec.width or 220, math.floor(row.hcWidth * 0.6))
    local button = UI.SelectButton(row, pickerWidth, 28)
    button:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    fitTitle(row, button)
    local function labelFor(value)
        if spec.label then return spec.label(value) end
        for _, item in ipairs(spec.items()) do
            if item.value == value then return item.label end
        end
        return tostring(value or "—")
    end
    local function render() button:SetText(labelFor(spec.get())) end
    local list, dismiss, rows, first
    local found = {}
    local place, populate
    local function ensure()
        if list then return end
        dismiss = CreateFrame("Button", nil, UIParent)
        dismiss:SetFrameStrata("FULLSCREEN_DIALOG")
        dismiss:SetFrameLevel(199)
        dismiss:SetAllPoints(UIParent)
        dismiss:EnableMouse(true)
        list = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        list:SetFrameStrata("FULLSCREEN_DIALOG")
        list:SetFrameLevel(200)
        list:SetClampedToScreen(true)
        list:SetWidth(pickerWidth)
        T.Surface(list, "menu", "menuEdge")
        local search = CreateFrame("EditBox", nil, list, "BackdropTemplate")
        search:SetSize(pickerWidth - 16, 24)
        search:SetPoint("TOPLEFT", 8, -8)
        search:SetAutoFocus(false)
        search:SetFontObject(ChatFontNormal)
        search:SetTextInsets(6, 24, 0, 0)
        T.Surface(search, "rail", "edge")
        search:SetScript("OnEscapePressed", function() list:Hide() end)
        search:SetScript("OnTextChanged", function() populate() end)
        UI.ClearButton(search, function() search:SetText(""); search:SetFocus() end)
        local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -40)
        scroll.scrollBarHideable = true -- Blizzard's own switch for a short list
        local content = CreateFrame("Frame", nil, scroll)
        scroll:SetScrollChild(content)
        rows = {}
        list.search, list.scroll, list.content = search, scroll, content
        scroll:HookScript("OnVerticalScroll", function() place() end)
        list:SetScript("OnHide", function() dismiss:Hide() end)
        dismiss:SetScript("OnClick", function() list:Hide() end)
        list:Hide()
    end
    -- Puts the rows around what's on screen. `again` when the list has changed.
    function place(again)
        local offset = tonumber(list.scroll:GetVerticalScroll()) or 0
        local top = math.floor(offset / PICKER_ROW_H) - math.floor((PICKER_POOL - PICKER_ROWS) / 2)
        top = math.max(0, math.min(#found - PICKER_POOL, top))
        if top == first and not again then return end
        first = top
        local chosen = spec.get()
        for index = 1, math.max(#rows, math.min(#found, PICKER_POOL)) do
            local entry, item = rows[index], found[top + index]
            if item and not entry then
                entry = CreateFrame("Button", nil, list.content, "BackdropTemplate")
                entry:SetHeight(PICKER_ROW_H)
                T.Surface(entry, T.Quiet("menu"))
                entry.label = UI.FontString(entry, "GameFontHighlightSmall")
                entry.label:SetPoint("LEFT", 8, 0)
                entry:HookScript("OnEnter", function(self) self:SetBackdropColor(T.Unpack("menuActive")) end)
                entry:HookScript("OnLeave", function(self) self:SetBackdropColor(T.Unpack(T.Quiet("menu"))) end)
                entry:SetScript("OnClick", function(self)
                    spec.set(self.item.value)
                    render()
                    refreshAll(panel)
                    list:Hide()
                end)
                rows[index] = entry
            end
            if item then
                local y = -(top + index - 1) * PICKER_ROW_H
                entry.item = item
                entry:SetPoint("TOPLEFT", 0, y)
                entry:SetPoint("TOPRIGHT", 0, y)
                entry.label:SetText(item.label)
                T.Text(entry.label, chosen == item.value and "selected" or "text")
            end
            if entry then entry:SetShown(item ~= nil) end
        end
    end
    function populate()
        local query = (list.search:GetText() or ""):lower()
        found = {}
        for _, item in ipairs(spec.items()) do
            if query == "" or item.label:lower():find(query, 1, true) then found[#found + 1] = item end
        end
        local count = #found
        local scrolls = count > PICKER_ROWS
        local gutter = scrolls and 28 or 6
        list:SetHeight(46 + math.max(1, math.min(count, PICKER_ROWS)) * PICKER_ROW_H)
        list.scroll:SetPoint("BOTTOMRIGHT", -gutter, 6)
        list.content:SetSize(pickerWidth - 6 - gutter, math.max(1, count * PICKER_ROW_H))
        local bar = rawget(list.scroll, "ScrollBar")
        if bar then bar:SetShown(scrolls) end
        list.scroll:SetVerticalScroll(0)
        place(true)
    end
    button:SetScript("OnClick", function(self)
        ensure()
        if list:IsShown() then list:Hide(); return end
        list.search:SetText("")
        populate()
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -5)
        dismiss:Show()
        list:Show()
        list.search:SetFocus()
    end)
    UI.AttachHint(button, label, hint)
    onRefresh(panel, render)
    render()
    return row, row.hcNextY, button
end

-- A select with a small title above it, placed at x, y inside any frame
-- (cards, multi-column rows).  values/labels may be functions.
-- Returns the button and the y below it.
function UI.CompactSelect(parent, label, hint, x, y, width, values, labels, get, set)
    local title = UI.FontString(parent, "GameFontHighlightSmall", "muted")
    title:SetPoint("TOPLEFT", x, y)
    title:SetText(label)
    local button = UI.SelectButton(parent, width or 150, 26)
    button:SetPoint("TOPLEFT", x, y - 15)
    button.hcTitle = title
    local function choices() return resolve(values), resolve(labels) end
    local function render()
        local vals, labs = choices()
        local current, text = get(), labs[1] or "-"
        for index, value in ipairs(vals) do
            if value == current then text = labs[index] end
        end
        button:SetText(text)
    end
    button.hcCloseMenu = popupMenu(button, choices, get, function(value)
        set(value)
        render()
        refreshAll(parent)
    end)
    UI.AttachHint(button, label, hint)
    UI.AttachTitleHint(parent, title, label, hint)
    onRefresh(parent, render)
    render()
    return button, y - 45
end

-- A number with - and + buttons and a small title above.  Shift-click steps
-- by `big` (default 5).  Returns the frame and the y below it.
function UI.Stepper(parent, label, hint, x, y, minV, maxV, get, set, big)
    local title = UI.FontString(parent, "GameFontHighlightSmall", "muted")
    title:SetPoint("TOPLEFT", x, y)
    title:SetText(label)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(96, 26)
    holder:SetPoint("TOPLEFT", x, y - 15)
    holder.hcTitle = title
    local minus = UI.Button(holder, 26, 26)
    minus:SetPoint("LEFT", 0, 0)
    local plus = UI.Button(holder, 26, 26)
    plus:SetPoint("RIGHT", 0, 0)
    minus:SetText("-")
    plus:SetText("+")
    local value = UI.FontString(holder, "GameFontHighlight")
    value:SetPoint("LEFT", minus, "RIGHT", 0, 0)
    value:SetPoint("RIGHT", plus, "LEFT", 0, 0)
    value:SetJustifyH("CENTER")
    local function render()
        local current = get()
        value:SetText(tostring(current))
        UI.SetEnabled(minus, current > minV)
        UI.SetEnabled(plus, current < maxV)
    end
    local function step(direction)
        local amount = (IsShiftKeyDown and IsShiftKeyDown()) and (big or 5) or 1
        set(math.max(minV, math.min(maxV, get() + direction * amount)))
        render()
        refreshAll(parent)
    end
    minus:SetScript("OnClick", function() step(-1) end)
    plus:SetScript("OnClick", function() step(1) end)
    UI.AttachHint(minus, label, hint)
    UI.AttachHint(plus, label, hint)
    UI.AttachTitleHint(parent, title, label, hint)
    holder.minus, holder.plus, holder.value = minus, plus, value
    onRefresh(parent, render)
    render()
    return holder, y - 45
end

-- A single-line text field that saves on Enter or when it loses focus.
function UI.TextInput(panel, label, hint, y, get, set, width, inputWidth)
    local row = UI.Row(panel, y, UI.CELL_H, label, hint, width)
    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(math.min(inputWidth or 260, math.floor(row.hcWidth * 0.6)), 26)
    box:SetPoint("RIGHT", -UI.CELL_INSET, 0)
    fitTitle(row, box)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetTextInsets(8, 8, 0, 0)
    T.Surface(box, "field", "edge")
    local function save(self) set(self:GetText() or "") end
    box:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", save)
    box:SetScript("OnEscapePressed", function(self) self:SetText(get() or ""); self:ClearFocus() end)
    UI.AttachHint(box, label, hint)
    onRefresh(panel, function()
        if not (box.HasFocus and box:HasFocus()) then box:SetText(get() or "") end
    end)
    box:SetText(get() or "")
    return row, row.hcNextY, box
end

-- ── Layout helpers ─────────────────────────────────────────────────────────

-- A section label in small capitals, as the start of a block of settings.
-- `icon` (optional) is a texture path or file ID drawn before the text, such
-- as the spell a section is about.  A function is called on every refresh,
-- for icons that depend on what the player knows.
-- A section heading, with a line fading out to its right so sections are easy
-- to find while scrolling.
function UI.Header(panel, text, y, icon)
    y = UI.Flush(panel, y)
    if y < -16 then y = y - 16 end
    local fs = T.Font(UI.FontString(panel, "GameFontHighlight", "accent"), 17)
    fs:SetText(tostring(text or ""))
    if icon then
        local tex = panel:CreateTexture(nil, "ARTWORK")
        tex:SetSize(18, 18)
        tex:SetPoint("TOPLEFT", UI.PAD + 2, y + 2)
        if tex.SetTexCoord then tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        fs.hcIcon = tex
        local function render()
            local value = resolve(icon)
            tex:SetShown(value ~= nil)
            fs:ClearAllPoints()
            if value ~= nil then
                tex:SetTexture(value)
                fs:SetPoint("LEFT", tex, "RIGHT", 6, 0)
            else
                fs:SetPoint("TOPLEFT", UI.PAD + 2, y)
            end
        end
        if type(icon) == "function" then onRefresh(panel, render) end
        render()
    else
        fs:SetPoint("TOPLEFT", UI.PAD + 2, y)
    end
    if not T.IsClassic() then
        local line = panel:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("LEFT", fs, "RIGHT", 12, 0)
        local r, g, b = T.Unpack("accent")
        line:SetColorTexture(1, 1, 1, 1)
        line:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.45), CreateColor(r, g, b, 0))
        local function fit()
            local used = (fs:GetStringWidth() or 0) + (fs.hcIcon and fs.hcIcon:IsShown() and 24 or 0) + 14
            line:SetWidth(math.max(1, UI.CONTENT_WIDTH - used))
        end
        onRefresh(panel, fit)
        fit()
        fs.hcLine = line
    end
    UI.RestartStripes(panel)
    return fs, y - 26
end

-- Small muted capitals above a list.
function UI.SectionLabel(panel, text, y)
    y = UI.Flush(panel, y)
    local fs = UI.FontString(panel, "GameFontDisableSmall", "muted")
    fs:SetPoint("TOPLEFT", UI.PAD + 2, y)
    fs:SetText(text)
    return fs, y - 20
end

-- A single line of body text.  Settings text never wraps.
function UI.Text(panel, text, y, role)
    y = UI.Flush(panel, y)
    local fs = UI.FontString(panel, "GameFontHighlightSmall", role or "muted")
    fs:SetPoint("TOPLEFT", UI.PAD + 2, y - 4)
    fs:SetWidth(UI.CONTENT_WIDTH)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    fs:SetText(text)
    return fs, y - 24
end

-- A bordered card at the page's left edge; returns the card and next y.
function UI.Card(panel, y, height, width)
    y = UI.Flush(panel, y)
    local card = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    card:SetPoint("TOPLEFT", UI.PAD, y)
    card:SetSize(width or UI.CONTENT_WIDTH, height)
    T.Surface(card, "raised", "edge")
    return card, y - height - 14
end

-- Text that acts as a link: accent coloured, brighter with an underline on
-- hover.  Returns the button; its width follows the text.
function UI.Link(parent, text, onClick, template)
    local link = CreateFrame("Button", nil, parent)
    link.Text = UI.FontString(link, template or "GameFontHighlightSmall", "link")
    link.Text:SetPoint("LEFT")
    local underline = T.Fill(link:CreateTexture(nil, "ARTWORK"), "linkHover")
    underline:SetHeight(1)
    underline:SetPoint("TOPLEFT", link.Text, "BOTTOMLEFT", 0, -1)
    underline:SetPoint("TOPRIGHT", link.Text, "BOTTOMRIGHT", 0, -1)
    underline:Hide()
    link.SetText = function(self, value)
        self.Text:SetText(value or "")
        self.text = value
        local width = self.Text.GetStringWidth and self.Text:GetStringWidth() or 0
        self:SetSize(math.max(20, (width or 0) + 2), 16)
    end
    link:SetScript("OnEnter", function() T.Text(link.Text, "linkHover"); underline:Show() end)
    link:SetScript("OnLeave", function() T.Text(link.Text, "link"); underline:Hide() end)
    link:SetScript("OnClick", onClick)
    link:SetText(text)
    return link
end

-- A link that goes to another settings page, e.g. "View ignored (3)".
function UI.PageLink(panel, y, text, page)
    y = UI.Flush(panel, y)
    local link = UI.Link(panel, resolve(text), function() HC.Settings:Show(page) end, "GameFontHighlight")
    link:SetPoint("TOPLEFT", UI.PAD + 2, y - 4)
    onRefresh(panel, function() link:SetText(resolve(text)) end)
    return link, y - 28
end

-- A link to one setting on another page: opens it there and pulses it,
-- e.g. "Right-click options" on Profiles -> Minimap right-click on Visibility.
function UI.SettingLink(panel, y, text, page, setting)
    y = UI.Flush(panel, y)
    local link = UI.Link(panel, resolve(text), function() HC.Settings:Focus(page, setting) end, "GameFontHighlight")
    link:SetPoint("TOPLEFT", UI.PAD + 2, y - 4)
    onRefresh(panel, function() link:SetText(resolve(text)) end)
    return link, y - 28
end

-- A danger-styled button that restores one page's settings.
-- A standalone button on its own line at the page's left edge, the same
-- size and inset as the page reset, so page actions line up.
function UI.ActionButton(panel, y, text, onClick, hint, style, width)
    y = UI.Flush(panel, y)
    local button = UI.Button(panel, width or 160, 26, style)
    button:SetPoint("TOPLEFT", UI.PAD, y - 10)
    button:SetText(text)
    if hint then UI.AttachHint(button, text, hint) end
    button:SetScript("OnClick", onClick)
    UI.RegisterRow(panel, button, text)
    return button, y - 48
end

function UI.PageReset(panel, y, reset, label, scope)
    label = label or "Reset page"
    scope = scope or label:gsub("^[Rr]eset%s+", "")
    return UI.ActionButton(panel, y, label, function()
        local profile = HC.Profiles and HC.Profiles:Loaded()
        HC.Dialog:Confirm({ title = label, text = "Reset " .. scope .. " to defaults?",
            accept = "Reset", onAccept = function()
                if HC.Profiles and HC.Profiles:Loaded() ~= profile then
                    HC.Print("The profile changed. Choose Reset again for the current profile.")
                    return
                end
                reset()
                refreshAll(panel)
            end })
    end, "Restore the settings on this page.", "danger")
end

function UI.SetEnabled(control, enabled)
    if not control then return end
    if control.SetEnabled then control:SetEnabled(enabled) end
    local shade = enabled and 1 or 0.5
    if control.Text then control.Text:SetTextColor(shade, shade, shade) end
    if control.hcTitle then control.hcTitle:SetTextColor(shade, shade, shade) end
end

-- Retail changed the colour-picker entry point; keep the compatibility work
-- here.  onChange receives { r, g, b, a } on change and on cancel.
function UI.ShowColourPicker(initial, onChange)
    if not ColorPickerFrame then return end
    initial = initial or {}
    local colour = { r = tonumber(initial.r) or 1, g = tonumber(initial.g) or 1,
        b = tonumber(initial.b) or 1, a = tonumber(initial.a) or 1 }
    local function apply()
        local r, g, b = ColorPickerFrame:GetColorRGB()
        onChange({ r = r, g = g, b = b, a = ColorPickerFrame:GetColorAlpha() })
    end
    local function restore(previous)
        previous = previous or {}
        onChange({ r = previous.r or colour.r, g = previous.g or colour.g,
            b = previous.b or colour.b, a = previous.opacity or previous.a or colour.a })
    end
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({ r = colour.r, g = colour.g, b = colour.b,
            opacity = colour.a, hasOpacity = true, swatchFunc = apply, opacityFunc = apply,
            cancelFunc = restore })
        return
    end
    ColorPickerFrame.func, ColorPickerFrame.opacityFunc = apply, apply
    ColorPickerFrame.cancelFunc = restore
    ColorPickerFrame.hasOpacity, ColorPickerFrame.opacity = true, colour.a
    ColorPickerFrame:SetColorRGB(colour.r, colour.g, colour.b)
    ColorPickerFrame:Show()
end
