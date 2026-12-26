-- The shared icon styles: drawing, clearing, resizing and the dropdown.
package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")
local checks = 0
local function equal(actual, expected, why)
    checks = checks + 1
    if actual ~= expected then error(why .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2) end
end

wow.Install({ TestAddon = { Version = "1.0.0" } })
UnitClass = function() return "Druid", "DRUID" end
RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } }
local HC = wow.LoadHammerCore("src", "TestAddon").HammerCore
local db = { hammerCore = { startupMessage = false } }
HC:Init({ name = "TestAddon", command = "testaddon", db = function() return db end })
local Masque, IconStyle = HC.Masque, HC.IconStyle

local function newButton(size)
    local button = CreateFrame("Button", nil, UIParent)
    button:SetSize(size, size)
    button.icon = button:CreateTexture()
    button.secret = button:CreateTexture()
    button.cooldown = CreateFrame("Cooldown", nil, button)
    button:SetHighlightTexture("glow", "ADD")
    return button
end
local function shown(button, twin)
    local count = 0
    IconStyle.EachPart(button, twin, function(part) if part:IsShown() then count = count + 1 end end)
    return count
end

-- Every style in the dropdown exists, draws, and comes off cleanly.
local values, labels = Masque.OutlineChoices("Mine")
equal(#values, #labels, "each choice has a label")
equal(values[1], "DEFAULT", "the addon's own look stays first")
equal(labels[1], "Mine", "the addon names its own look")
equal(values[2], "SOFT", "Soft leads the new styles")
equal(#values, #IconStyle.order + 3, "no Masque choice without the library")
equal(#Masque.OutlineChoices("Plain", true), #IconStyle.order + 2, "a plain default has no separate None")
for _, style in ipairs(IconStyle.order) do
    local button = newButton(40)
    equal(Masque.Outline(button, style, {}), style, style .. " is drawn")
    equal(shown(button) > 0, true, style .. " puts something on screen")
    equal(button.icon.texCoord[1], 0.08, style .. " crops the icon's baked-in edge")
    local mask = IconStyle.styles[style].mask
    equal(next(button.icon.masks or {}) ~= nil, mask ~= nil, style .. " masks only when it's rounded")
    if mask then
        for _, name in ipairs({ mask, IconStyle.styles[style].frame }) do
            local file = io.open("src/Textures/" .. name .. ".tga", "rb")
            equal(file ~= nil, true, name .. " art exists")
            file:close()
        end
    end
    local parts = {}
    IconStyle.EachPart(button, false, function(part) parts[#parts + 1] = part end)
    equal(Masque.Outline(button, "DEFAULT", { plain = true }), "DEFAULT", "back to the default")
    for _, part in ipairs(parts) do equal(part:IsShown(), false, style .. " hides its border") end
    equal(next(button.icon.masks or {}), nil, style .. " removes its mask")
    equal(button.icon.texCoord[1], 0, style .. " restores the crop")
    equal(button.icon.points[1][2], 0, "a plain icon fills the button")
end

-- Rounded styles round the highlight and cooldown too, then put them back.
do
    local button = newButton(40)
    Masque.Outline(button, "SOFT", {})
    equal(next(button:GetHighlightTexture().masks) ~= nil, true, "the highlight is rounded")
    equal(button.cooldown.swipeTexture:find("IconSoftMask", 1, true) ~= nil, true, "the cooldown swipe is rounded")
    Masque.Outline(button, "THIN", {})
    equal(button.cooldown.swipeTexture:find("IconSoftMask", 1, true), nil, "a square style squares the swipe")
    equal(next(button:GetHighlightTexture().masks), nil, "and the highlight")
    equal(shown(button), 4, "Thin is four edges, with Soft's frame gone")
end

-- Size, class colour, and repeat calls.
do
    local button = newButton(40)
    Masque.Outline(button, "PIXEL", {})
    equal(shown(button), 8, "Pixel adds four corner blocks")
    equal(button.icon.points[1][2], 2, "Pixel is two pixels at normal size")
    button:SetSize(80, 80)
    Masque.Outline(button, "PIXEL", {})
    equal(button.icon.points[1][2], 4, "and grows with the icon")
    Masque.Outline(button, "CLASS", {})
    IconStyle.EachPart(button, false, function(part)
        if part:IsShown() then equal(part.colour[1] == 1 and part.colour[2] == 0.49, true, "class colour is the player's") end
    end)
    local before = button.hcIconStyle.key
    Masque.Outline(button, "CLASS", {})
    equal(button.hcIconStyle.key, before, "an unchanged style isn't redrawn")
end

-- Stacked icons that fade apart each get their own decoration.
do
    local button = newButton(40)
    Masque.Outline(button, "BOLD", { extra = button.secret, twin = true })
    equal(shown(button, true), 4, "the second icon has its own border")
    equal(button.secret.points[1][2], 3, "and the same inset")
    Masque.Outline(button, "BOLD", { extra = button.secret })
    equal(shown(button, true), 0, "a reused button drops the second border")
    equal(shown(button), 4, "and keeps the first")
end

-- Combat leaves secure buttons alone; unknown and missing choices fall back.
do
    local button = newButton(40)
    Masque.Outline(button, "SOFT", { secure = true })
    local combat = InCombatLockdown
    InCombatLockdown = function() return true end
    equal(Masque.Outline(button, "BOLD", { secure = true }), "SOFT", "no restyling in combat")
    InCombatLockdown = combat
    equal(Masque.Outline(button, "NOPE", {}), "DEFAULT", "an unknown style falls back")
    Masque.Outline(button, "SOFT", {})
    local original = button.icon
    Masque.Library = function()
        return { Group = function() return { AddButton = function() end, RemoveButton = function() end, ReSkin = function() end } end }
    end
    equal(Masque.Outline(button, "MASQUE", { id = "x", name = "X", size = 40 }), "MASQUE", "Masque takes over")
    equal(next(original.masks), nil, "Masque starts from the bare icon")
    equal(Masque.Outline(button, "SOFT", {}), "SOFT", "and hands back")
    equal(button.icon, original, "on the button's own icon")
    equal(next(original.masks) ~= nil, true, "rounded again")
end

print("icon style: " .. checks .. " checks passed")
