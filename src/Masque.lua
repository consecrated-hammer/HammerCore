local _, ns = ...
local HC = ns.HammerCore

-- Masque decorates separate artwork. Protected actions and their layout
-- belong to the addon that owns the button.
local Masque = {}
HC.Masque = Masque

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
    art:SetAllPoints()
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
    -- Masque measures the art frame when it skins. During login and /reload
    -- the anchored frame has no final size yet, so skin it again once it does.
    art:SetScript("OnSizeChanged", function()
        if skin.group then skin.group:ReSkin(art) end
    end)
    button.hcMasque = skin
    return skin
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
    elseif size ~= skin.size then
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
