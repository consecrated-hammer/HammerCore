local addonName, ns = ...
local HC = ns.HammerCore

-- An entry for Titan Panel and other data bars, through LibDataBroker.
--
-- The library is never embedded or required. A bar that can show the entry
-- brings its own copy, so with none loaded there's nothing to do. The minimap
-- button stays HammerCore's own either way: it's never handed to LibDBIcon,
-- since its position would then depend on which other addons are on.
--
-- Addons opt in with spec.broker (see Core.lua). Clicks match the minimap
-- button unless spec.broker.leftClick says otherwise.

local Broker = {}
HC.Broker = Broker

local function library()
    if not LibStub then return nil end
    local ok, lib = pcall(LibStub.GetLibrary, LibStub, "LibDataBroker-1.1", true)
    return ok and lib or nil
end

local function brokerSpec() return type(HC.spec.broker) == "table" and HC.spec.broker or {} end

local function report(err)
    if geterrorhandler then geterrorhandler()(err) end
end

-- What a left-click does, and the word for it in the tooltip.
local function leftClick()
    local own = brokerSpec()
    if not own.leftClick then own = type(HC.spec.minimap) == "table" and HC.spec.minimap or {} end
    if not own.leftClick then return function() HC.Minimap.OpenSettings(true) end, "settings" end
    local label = own.leftClickLabel
    if type(label) == "function" then label = label() end
    return own.leftClick, tostring(label or "open")
end

function Broker.Click(_, button)
    -- The minimap button is hidden then, but a bar stays put.
    if HC.spec.hideInCombat and InCombatLockdown and InCombatLockdown() then return end
    if button == "RightButton" then return HC.Minimap:RightClick() end
    leftClick()()
end

function Broker.Tooltip(tooltip)
    if not tooltip or not tooltip.AddLine then return end
    tooltip:AddLine(HC.name)
    local extra = brokerSpec().tooltip
    if extra then
        local ok, err = pcall(extra, tooltip)
        if not ok then report(err) end
        tooltip:AddLine(" ")
    end
    local _, label = leftClick()
    tooltip:AddLine("Click: " .. label, 0.85, 0.85, 0.85)
    tooltip:AddLine("Right-click: " .. HC.Minimap.RightClickLabel(), 0.85, 0.85, 0.85)
end

function Broker:Create()
    if self.object or not HC.spec.broker then return self.object end
    local lib = library()
    if not lib then return nil end
    local spec = brokerSpec()
    local ok, object = pcall(lib.NewDataObject, lib, HC.name, {
        -- Some bars only list data sources, so an entry with text has to be one.
        type = spec.text and "data source" or "launcher",
        label = HC.name,
        text = spec.text and (self.text or HC.name) or nil,
        icon = spec.icon or HC.spec.icon,
        OnClick = Broker.Click,
        OnTooltipShow = Broker.Tooltip,
    })
    -- Nil if something else already uses the name.
    self.object = ok and object or nil
    return self.object
end

-- Every write redraws the bar, so only a change is written. Text set before
-- the entry exists is used when it's made.
function Broker:SetText(text)
    self.text = text
    if self.object and self.object.text ~= text then self.object.text = text end
end

function Broker:Start()
    if not HC.spec.broker or self:Create() or self.events then return end
    -- The addon that brings the library may load after this one, or much later
    -- if it only loads on demand.
    local events = CreateFrame("Frame")
    self.events = events
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_LOGIN")
    events:SetScript("OnEvent", function(frame)
        if self:Create() then frame:UnregisterAllEvents() end
    end)
end
