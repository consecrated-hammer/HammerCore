local addonName, ns = ...
local HC = ns.HammerCore

-- A hand-rolled minimap button: no LibDBIcon or LibDataBroker, so its
-- position never depends on which other addons are loaded.  Left-click
-- opens settings by default.  Right-click opens a small menu (settings,
-- Profiles, then the addon's own items from spec.minimap.menu) or, with the
-- "Minimap right-click" setting on Settings, opens settings.  An addon that
-- passes spec.minimap.rightClick keeps its own right-click and label.

local MinimapButton = {}
HC.Minimap = MinimapButton

local RIGHT_CLICK = { menu = true, settings = true }

local function minimapSpec()
    return type(HC.spec.minimap) == "table" and HC.spec.minimap or {}
end

-- "menu" or "settings"; "custom" when the addon supplies its own rightClick.
function MinimapButton.RightClickMode()
    if minimapSpec().rightClick then return "custom" end
    local state = HC.State and HC.State()
    local mode = state and state.minimapRightClick
    return RIGHT_CLICK[mode] and mode or "menu"
end

-- Opens settings from the minimap button, its menu or a data bar: on the page
-- spec.minimap.page names, or the last one you had open. `toggle` closes a
-- window that's already open instead.
function MinimapButton.OpenSettings(toggle)
    if toggle and HC.Settings:IsShown() then return HC.Settings:Hide() end
    local page = minimapSpec().page
    if type(page) == "function" then page = page() end
    HC.Settings:Show(page)
end

-- The default right-click menu: settings, Profiles when the addon has them,
-- then the addon's items after a line.  Addons can open the same menu from
-- their own frames, so every right-click menu matches.
function MinimapButton:MenuItems()
    local items = { { text = HC.name .. " settings", func = function() MinimapButton.OpenSettings() end } }
    local profilesPage = HC.Settings and HC.Settings.ProfilesPageName and HC.Settings:ProfilesPageName()
    if profilesPage and HC.Profiles and HC.Profiles.enabled then
        items[#items + 1] = { text = "Profiles", func = function() HC.Settings:Show(profilesPage) end }
    end
    local extra = minimapSpec().menu
    if type(extra) == "function" then
        local ok, result = pcall(extra)
        if ok then
            extra = result
        else
            extra = nil
            if geterrorhandler then geterrorhandler()(result) end
        end
    end
    if type(extra) == "table" and #extra > 0 then
        items[#items + 1] = { separator = true }
        for _, item in ipairs(extra) do
            if type(item) == "table" then items[#items + 1] = item end
        end
    end
    return items
end

-- anchor: a frame to open beneath, or nil for the cursor.
function MinimapButton:OpenMenu(anchor)
    if not HC.Menu then return MinimapButton.OpenSettings(true) end
    return HC.Menu:Open(self:MenuItems(), anchor)
end

function MinimapButton:RightClick()
    local spec, mode = minimapSpec(), MinimapButton.RightClickMode()
    if mode == "custom" then
        spec.rightClick()
    elseif mode == "settings" then
        MinimapButton.OpenSettings(true)
    else
        self:OpenMenu()
    end
end

function MinimapButton.RightClickLabel()
    local mode = MinimapButton.RightClickMode()
    if mode == "custom" then return tostring(minimapSpec().rightClickLabel or "options") end
    return mode == "settings" and "settings" or "menu"
end

-- ☠ math.atan is unary in WoW's Lua 5.1; the two-argument form is 5.3+.
local atan2 = math.atan2 or math.atan

function MinimapButton:Create()
    if self.button or not Minimap then return self.button end
    local spec = HC.spec.minimap or {}
    local b = CreateFrame("Button", HC.FrameName("MinimapButton"), Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local highlight = b:GetHighlightTexture()
    if highlight then highlight:SetBlendMode("ADD") end

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetAllPoints()
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 5, -5)
    icon:SetPoint("BOTTOMRIGHT", -5, 5)
    icon:SetTexture(spec.icon or HC.spec.icon)
    b.icon = icon
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT")

    -- Keep the icon just outside the minimap edge at any size or UI scale.
    local function radius()
        local diameter = math.min(Minimap:GetWidth() or 0, Minimap:GetHeight() or 0)
        if diameter <= 0 then return 80 end
        return diameter / 2 + b:GetWidth() / 2 - 10
    end
    local function place(angle)
        -- Collectors such as Ellesmere reparent the button into a tray. They
        -- own its anchors until it returns to the minimap; an update or resize
        -- must not pull a collected button out of its grid cell.
        if b:GetParent() ~= Minimap then return end
        local r = math.rad(angle or 225)
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(r) * radius(), math.sin(r) * radius())
    end
    local function follow()
        if b:GetParent() ~= Minimap then
            b:SetScript("OnUpdate", nil)
            return
        end
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        local mx, my = Minimap:GetCenter()
        if not mx or not my then return end
        local angle = math.deg(atan2(cy / scale - my, cx / scale - mx))
        HC.State().minimapAngle = angle
        place(angle)
    end

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    -- A drag release may have no OnClick. Clear its suppression on the next
    -- actual press so that the next ordinary click is never swallowed.
    b:SetScript("OnMouseDown", function(self) self.hcDragged = nil end)
    b:SetScript("OnDragStart", function(self)
        if self:GetParent() == Minimap then self:SetScript("OnUpdate", follow) end
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.hcDragged = true
    end)
    b:SetScript("OnClick", function(self, button)
        if self.hcDragged then self.hcDragged = nil; return end
        if button == "RightButton" then
            MinimapButton:RightClick()
        else
            if spec.leftClick then spec.leftClick() else MinimapButton.OpenSettings(true) end
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(HC.name)
        GameTooltip:AddLine("Click: " .. (spec.leftClick and tostring(spec.leftClickLabel) or "settings"), 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Right-click: " .. MinimapButton.RightClickLabel(), 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Drag: move", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button, self.place = b, place
    if Minimap.HookScript then
        Minimap:HookScript("OnSizeChanged", function() place(HC.State().minimapAngle) end)
    end
    self:Update()
    return b
end

function MinimapButton:Update()
    if not self.button then return end
    local state = HC.State()
    -- Minimap-button collectors replace Show/Hide on icons they collect; use
    -- those rather than SetShown so a collapsed icon stays collapsed.
    local combat = HC.spec.hideInCombat and InCombatLockdown and InCombatLockdown()
    if state.minimap and not combat then self.button:Show() else self.button:Hide() end
    self.place(state.minimapAngle)
end
