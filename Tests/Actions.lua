local addon = {db = {poisons = {enabled = true}}}
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
local combat, modified = false, false
local weapons, stock = {[16] = 100, [17] = 200}, {[6947] = 4}
function InCombatLockdown() return combat end
function IsShiftKeyDown() return modified end
function IsAltKeyDown() return false end
function IsControlKeyDown() return false end
function GetInventoryItemID(unit, slot) assert(unit == "player") return weapons[slot] end
function GetInventoryItemTexture(unit, slot) return GetInventoryItemID(unit, slot) end
local effect
C_PaperDollInfo = {GetTemporaryEnchantmentInfo = function() return effect end}
C_Item = {
    GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_WEAPON" end,
    GetItemCount = function(id) return stock[id] or 0 end,
    IsUsableItem = function() return true end,
}
local function noOp() end
local widget = {SetSize=noOp, SetPoint=noOp, RegisterForClicks=noOp, SetAllPoints=noOp,
    SetHighlightTexture=noOp, SetColorTexture=noOp, SetTexture=noOp, SetDesaturated=noOp,
    SetAlpha=noOp, SetText=noOp, SetShown=noOp}
function widget:CreateTexture() return self end
function widget:CreateFontString() return self end
function widget:SetAttribute(key, value) self.attributes[key] = value end
function widget:SetScript(key, fn) self.scripts[key] = fn end
function CreateFrame(kind, _, _, template)
    assert(kind == "Button" and template == "InsecureActionButtonTemplate")
    return setmetatable({scripts = {}, attributes = {}}, {__index = widget})
end
GameTooltip = {IsOwned = function() return false end}
for _, file in ipairs({"Poisons", "Actions"}) do
    assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
end
for slot = 16, 17 do
    local b = addon.createPoisonButton({slot = slot}, addon.families[1], 1)
    local function click(expected)
        b.scripts.PreClick(b)
        assert(b.attributes["target-slot"] == slot)
        if expected then
            assert(b.attributes.type == "item" and b.attributes.item == "item:6947")
        else
            assert(not b.attributes.type and not b.attributes.item)
        end
        b.scripts.PostClick(b)
        assert(not b.attributes.type and not b.attributes.item)
    end
    addon.paintPoison(b, addon.readHand(slot), weapons[slot], {id=6947, count=4, usable=true})
    click(true)
    combat = true
    click(false)
    combat, modified = false, true
    click(false)
    modified = false
    stock[6947] = nil
    click(false)
    stock[6947] = 4
    effect = {enchantID = 99999}
    click(false)
    effect = nil
    weapons[slot] = 300
    click(false)
end
addon.db.stones = {enabled = true, strongest = true}
local classes = {[100] = 15, [200] = 4}
weapons[16], weapons[17] = 100, 200
C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, "INVTYPE_WEAPON", nil, 2, classes[id]
end
stock[12404], stock[12643] = 1, 2
for slot = 16, 17 do
    local _, kind = addon.weaponID(slot)
    local choice = addon.stoneChoices(kind)[1]
    assert(choice.id == (slot == 16 and 12404 or 12643))
    local b = addon.createPoisonButton({slot=slot}, choice.family, 1)
    effect = {enchantID=323}
    addon.paintPoison(b, addon.readHand(slot), weapons[slot], choice)
    b.scripts.PreClick(b)
    assert(b.attributes.item == "item:" .. choice.id and b.attributes["target-slot"] == slot)
    b.scripts.PostClick(b)
    stock[choice.id] = 0
    b.scripts.PreClick(b)
    assert(b.attributes.type == nil)
end
C_Item.GetItemInfoInstant = function(id)
    return id, nil, "synthetic subtype", "INVTYPE_WEAPON"
end
C_Item.GetItemSubClassInfo = function(class, code)
    assert(class == 2)
    if code == 15 then return "synthetic subtype" end
end
local _, kind = addon.weaponID(16)
assert(kind == "sharp")
stock[12404], stock[7964] = 2, 4
C_Item.IsUsableItem = function() return false end
local choice = addon.stoneChoices(kind)[1]
local b = addon.createPoisonButton({slot=16}, choice.family, 1)
addon.paintPoison(b, addon.readHand(16), weapons[16], choice)
b.scripts.PreClick(b)
assert(b.blocked and not b.attributes.type and not b.attributes.item)
local both = {state="poison", item=6947, stone={state="stone", item=12404, seconds=44}}
addon.paintPoison(b, both, weapons[16], choice)
assert(b.active == both.stone and b.coating == 12404)
local p = addon.createPoisonButton({slot=16}, addon.families[1], 1)
addon.paintPoison(p, both, weapons[16], {id=6947, count=4, usable=true})
assert(p.active == both and p.coating == 6947)
assert(loadfile("RogueLedger/Diagnostics.lua"))("RogueLedger", addon)
C_Item.GetItemNameByID = function(id) return "test" .. id end
local output, original = {}, print
print = function(...) output[#output+1] = table.concat({...}, " ") end
addon.diagnostics("stones", true)
addon.diagnostics("debug show", true)
print = original
assert(output[2] == "Main hand sharp matching icons 1")
assert(output[4] == "test12404 sharp x2 usability unconfirmed")
assert(output[5] == "test7964 sharp x4 usability unconfirmed")
assert(output[6] == "Diagnostic entries in memory 0")
print("Poison and stone bindings passed synthetic checks")
