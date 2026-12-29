local _, ns = ...
local HC = ns.HammerCore

-- Masque decorates separate artwork. Protected actions and their layout
-- belong to the addon that owns the button.
local Masque = {}
HC.Masque = Masque

local IconStyle = HC.IconStyle

local HIGHLIGHT = "Interface\\Buttons\\ButtonHilight-Square"
local groups = {}

function Masque.Library()
    return LibStub and LibStub("Masque", true)
end

local function masqueGroup(id, name)
    local masque = Masque.Library()
    if not masque then return end
    local record = groups[id]
    if not record then
        local group = masque:Group(HC.addonName, name, id)
        record = { group = group, name = name }
        groups[id] = record
    elseif record.name ~= name and record.group.SetName then
        record.group:SetName(name)
        record.name = name
    end
    return record.group
end

local function masqueArt(button)
    -- Masque can create its own textures. Keep all of them on one art frame
    -- so turning it off can hide the entire skin without touching the action.
    local highlight = button:GetObjectType() == "Button"
    local art = CreateFrame(highlight and "Button" or "Frame", nil, button)
    -- Masque reads the art frame's size when it skins. An anchored frame has
    -- no size until layout runs, which is after login skinning on /reload,
    -- so the art always carries an explicit size instead (see artSize).
    art:SetPoint("CENTER")
    art:SetFrameLevel(button:GetFrameLevel())
    art:EnableMouse(false)
    local icon = art:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local regions = { Icon = icon, Normal = art:CreateTexture(nil, "ARTWORK") }
    local originalHighlight
    if highlight then
        originalHighlight = button:GetHighlightTexture()
        art:SetHighlightTexture(HIGHLIGHT, "ADD")
        regions.Highlight = art:GetHighlightTexture()
        button:HookScript("OnEnter", function()
            if button.hcMasqueHighlight ~= false then art:LockHighlight() end
        end)
        button:HookScript("OnLeave", function() art:UnlockHighlight() end)
    end
    if button.cooldown then
        local cooldown = CreateFrame("Cooldown", nil, art, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:EnableMouse(false)
        regions.Cooldown = cooldown
    end
    local skin = { frame = art, regions = regions, icon = button.icon, cooldown = button.cooldown,
        highlight = originalHighlight }
    button.hcMasque = skin
    return skin
end

-- Match the art to the button's own explicit size; fall back to the
-- consumer's requested size if the button has none yet.
local function artSize(button, size)
    local width, height = button:GetSize()
    if not (type(width) == "number" and width > 0 and type(height) == "number" and height > 0) then
        if type(size) ~= "number" or size <= 0 then return end
        width, height = size, size
    end
    return width, height
end

local function cannotChangeSkin(secure)
    return secure and InCombatLockdown and InCombatLockdown()
end

function Masque.Clear(button, secure)
    local skin = button.hcMasque
    if not (skin and skin.group) or cannotChangeSkin(secure) then return end
    skin.group:RemoveButton(skin.frame)
    skin.group, skin.size = nil, nil
    skin.frame:Hide()
    button.icon, button.cooldown = skin.icon, skin.cooldown
    button.icon:Show()
    if button.cooldown then button.cooldown:SetShown(skin.cooldownShown) end
    if skin.highlight then skin.highlight:SetAlpha(button.hcMasqueHighlight == false and 0 or 1) end
    return true
end

-- Resize only when requested dimensions change. Mask, icon, and cooldown
-- remain in the same Masque group when a consumer reuses its button.
function Masque.Apply(button, id, name, size, secure)
    local skin = button.hcMasque
    if cannotChangeSkin(secure) then return skin and skin.group ~= nil end
    local group = masqueGroup(id, name)
    if not group then return false end
    if skin and skin.group ~= group then Masque.Clear(button, secure) end
    skin = skin or masqueArt(button)
    local width, height = artSize(button, size)
    local resized = width and (width ~= skin.width or height ~= skin.height)
    if resized then
        skin.frame:SetSize(width, height)
        skin.width, skin.height = width, height
    end
    if not skin.group then
        skin.icon:Hide()
        if skin.cooldown then
            skin.cooldownShown = skin.cooldown:IsShown()
            skin.cooldown:Hide()
        end
        if skin.highlight then skin.highlight:SetAlpha(0) end
        button.icon, button.cooldown = skin.regions.Icon, skin.regions.Cooldown
        skin.frame:Show()
        group:AddButton(skin.frame, skin.regions, nil, true)
        skin.group = group
    elseif resized or size ~= skin.size then
        group:ReSkin(skin.frame)
    end
    skin.size = size
    return true
end

function Masque.SetHighlight(button, enabled)
    button.hcMasqueHighlight = not not enabled
    local skin = button.hcMasque
    local original = button:GetHighlightTexture()
    if original then original:SetAlpha(enabled and not (skin and skin.group) and 1 or 0) end
    if not enabled and skin and skin.regions.Highlight then skin.frame:UnlockHighlight() end
end

-- ── Button outlines ──────────────────────────────────────────────────────
-- The shared border choices: the addon's own flat edge ("DEFAULT"), the
-- shared icon styles (IconStyle.lua), the Blizzard action-bar frame, none, or
-- Masque. Each consumer supplies its own name for the default.

local ACTION_FRAME = "UI-HUD-ActionBar-IconFrame"
local OUTLINE_INSET = { DEFAULT = 1, BLIZZARD = 2, NONE = 0 }

-- Dropdown choices; Masque is offered only while the library is loaded. An
-- addon whose default is a bare icon passes plain, which drops None.
function Masque.OutlineChoices(defaultLabel, plain)
    local values, labels = { "DEFAULT" }, { defaultLabel }
    for _, style in ipairs(HC.IconStyle.order) do
        values[#values + 1], labels[#labels + 1] = style, HC.IconStyle.styles[style].label
    end
    values[#values + 1], labels[#labels + 1] = "BLIZZARD", "Blizzard-style"
    if not plain then values[#values + 1], labels[#labels + 1] = "NONE", "None" end
    if Masque.Library() then
        values[#values + 1], labels[#labels + 1] = "MASQUE", "Masque"
    end
    return values, labels
end

local ACTION_SLOT = "UI-HUD-ActionBar-IconFrame-Slot"

local function blizzardFrame(button)
    if not button.hcActionFrame then
        -- Blizzard's slot is rounded, and its frame art is a pixel wider than
        -- the slot and offset right and down; Masque's Blizzard Modern skin
        -- uses the same geometry. Offsets scale from its 36-pixel base.
        local slot = button:CreateTexture(nil, "BACKGROUND")
        slot:SetAllPoints()
        slot:SetAtlas(ACTION_SLOT)
        local frame = button:CreateTexture(nil, "OVERLAY")
        frame:SetAtlas(ACTION_FRAME)
        button.hcActionSlot, button.hcActionFrame = slot, frame
    end
    local scale = (button:GetWidth() or 36) / 36
    if scale <= 0 then scale = 1 end
    local frame = button.hcActionFrame
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", 0.5 * scale, -0.5 * scale)
    frame:SetPoint("BOTTOMRIGHT", 1.5 * scale, -0.5 * scale)
    button.hcActionSlot:Show()
    frame:Show()
end

local function hideBlizzardFrame(button)
    if button.hcActionFrame then button.hcActionFrame:Hide() end
    if button.hcActionSlot then button.hcActionSlot:Hide() end
end

local function drawOutline(button, style, skin)
    local Theme = HC.Theme
    hideBlizzardFrame(button)
    IconStyle.Clear(button)
    if IconStyle.Has(style) then
        -- No fill behind: it would show past a rounded corner.
        if button.SetBackdrop then button:SetBackdrop(nil) end
        IconStyle.Draw(button, style, skin)
        return
    end
    local plain = skin and skin.plain and style == "DEFAULT"
    if style == "BLIZZARD" then
        local getAtlas = C_Texture and C_Texture.GetAtlasInfo or GetAtlasInfo
        if getAtlas and getAtlas(ACTION_FRAME) and getAtlas(ACTION_SLOT) then
            if button.SetBackdrop then button:SetBackdrop(nil) end
            blizzardFrame(button)
        elseif button.SetBackdrop then
            button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 6 })
            button:SetBackdropColor(Theme.Unpack("field"))
            button:SetBackdropBorderColor(0.72, 0.69, 0.62, 1)
        end
    elseif plain then
        if button.SetBackdrop then button:SetBackdrop(nil) end
    elseif style == "NONE" then
        Theme.Surface(button, "field", nil, "flat")
    else
        Theme.Surface(button, "field", "edge", "flat")
    end
    local inset = plain and 0 or OUTLINE_INSET[style]
    for _, icon in pairs({ button.icon, skin and skin.extra }) do
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
end

-- Applies a saved outline choice and returns the style actually drawn.
-- skin = { id, name, size, secure } names the Masque group for "MASQUE";
-- without Masque the button falls back to the default edge. plain makes the
-- default a bare icon; extra and twin are IconStyle.Draw's.
function Masque.Outline(button, style, skin)
    local secure = skin and skin.secure
    if cannotChangeSkin(secure) then return button.hcOutline end
    if style == "MASQUE" and skin and skin.id and Masque.Library() then
        -- Masque works on its own copy of the icon, so ours goes back first.
        IconStyle.Clear(button)
        Masque.Apply(button, skin.id, skin.name, skin.size, secure)
        hideBlizzardFrame(button)
        if button.SetBackdrop then button:SetBackdrop(nil) end
        button.hcOutline = "MASQUE"
        return "MASQUE"
    end
    if Masque.Clear(button, secure) then button.hcOutline = nil end
    if not (OUTLINE_INSET[style] or IconStyle.Has(style)) then style = "DEFAULT" end
    -- Frames and thickness follow the size, so a resize redraws too.
    local width, twin = button:GetWidth(), skin and skin.twin or false
    if button.hcOutline ~= style or button.hcOutlineWidth ~= width or button.hcOutlineTwin ~= twin then
        drawOutline(button, style, skin)
        button.hcOutline, button.hcOutlineWidth, button.hcOutlineTwin = style, width, twin
    end
    return style
end
