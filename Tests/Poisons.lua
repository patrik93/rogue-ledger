-- Synthetic slot reads only. Run from the project root.
local addon = {}
assert(loadfile("RogueLedger/Poisons.lua"))("RogueLedger", addon)
local secret = {}
function issecretvalue(value) return value == secret end
local icons = { [16] = 100, [17] = 200 }
local effects = {}
function GetInventoryItemID(unit, slot)
    assert(unit == "player")
    return icons[slot]
end
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot) return effects[slot] end }
C_Item = {
    GetItemIconByID = function(id) return id + 1000 end,
    GetItemCount = function(id, bank, charges, reagent, account)
        assert(id == 6947 and bank == false and charges == false and reagent == false and account == false)
        return 4
    end,
}
assert(addon.readHand(16).state == "bare")
effects[16] = { enchantID = 323, hasExpirationTime = true, remainingTimeMs = 300001, chargesRemaining = 11 }
effects[17] = { enchantID = 7, hasExpirationTime = true, remainingTimeMs = 60001, chargesRemaining = 3 }
local main, off = addon.readHand(16), addon.readHand(17)
assert(main.item == 6947 and main.seconds == 301)
assert(addon.stock(main.item) == 4 and addon.warning(main) == 0)
assert(off.item == 2892 and off.seconds == 61 and addon.warning(off) == 2)
effects[17].chargesRemaining = 10
assert(addon.warning(addon.readHand(17)) == 1)
effects[16].remainingTimeMs = 300000
assert(addon.warning(addon.readHand(16)) == 1)
effects[16].remainingTimeMs = 60000
assert(addon.warning(addon.readHand(16)) == 2)
effects[16].chargesRemaining = 0
effects[16].remainingTimeMs = secret
main = addon.readHand(16)
assert(not main.charges and not main.seconds and addon.warning(main) == 0)
effects[16] = { enchantID = 99999, chargesRemaining = 1 }
main = addon.readHand(16)
assert(main.state == "other" and not main.charges)
effects[16] = secret
assert(addon.readHand(16).state == "unknown")
local bag = {[6947] = 4, [6949] = 1, [2892] = 2}
C_Item.GetItemCount = function(id) return bag[id] or 0 end
C_Item.IsUsableItem = function() return true end
assert(addon.bestRank(addon.families[1]) == 6949)
assert(addon.bestRank(addon.families[2]) == 2892)
C_Item.IsUsableItem = function(id) return id ~= 6949 end
assert(addon.bestRank(addon.families[1]) == 6947)
bag[6949] = nil
local _, count, usable = addon.bestRank(addon.families[5])
assert(count == 0 and not usable)
addon.db = {stones = {enabled = false, strongest = true}}
bag[2862], bag[7964], bag[12404], bag[3241], bag[18262] = 2, 1, 5, 6, 3
assert(#addon.stoneChoices("sharp") == 0)
addon.db.stones.enabled = true
assert(#addon.stoneChoices(nil) == 0)
assert(addon.stoneChoices("sharp")[1].id == 12404)
assert(addon.stoneChoices("blunt")[1].id == 3241)
C_Item.IsUsableItem = function(id) return id ~= 12404 end
assert(addon.stoneChoices("sharp")[1].id == 7964)
bag[7964], bag[2862] = nil, nil
assert(addon.stoneChoices("sharp")[1].id == 18262)
C_Item.IsUsableItem = function() return false end
local fallback = addon.stoneChoices("sharp")
assert(#fallback == 1 and fallback[1].id == 12404 and not fallback[1].usable)
C_Item.IsUsableItem = function() error("synthetic restriction") end
fallback = addon.stoneChoices("blunt")
assert(#fallback == 1 and fallback[1].id == 3241 and not fallback[1].usable)
addon.db.stones.strongest = false
assert(#addon.stoneChoices("sharp") == 2 and not addon.stoneChoices("sharp")[1].usable)
effects[16] = {enchantID = 1643, hasExpirationTime = true, remainingTimeMs = 59000, chargesRemaining = 1}
main = addon.readHand(16)
assert(main.state == "stone" and main.item == 12404 and not main.charges and addon.warning(main) == 2)
icons[17] = nil
off = addon.readHand(17)
assert(off.state == "empty" and not off.item and not off.seconds)
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() error("synthetic restriction") end
assert(addon.readHand(16).state == "unknown")
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
Enum = {WeaponSlot={MainHand=0, OffHand=1}, ItemEnchantType={Temporary=2, Imbue=3}}
local entries = {
    [0]={{hasEnchant=true, enchantType=1, enchantID=999, timeLeft=100000},
         {hasEnchant=true, enchantType=3, enchantID=323, timeLeft=59001, charges=8}},
    [1]={{hasEnchant=true, enchantType=2, enchantID=1643, timeLeft=59999}},
}
C_Item.GetWeaponEnchantInfo = function(index) return entries[index] end
icons[17] = 200
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() return nil end
main, off = addon.readHand(16), addon.readHand(17)
assert(main.state == "poison" and main.seconds == 60 and main.charges == 8)
assert(off.state == "stone" and off.item == 12404 and addon.warning(off) == 2)
entries[0][3] = {hasEnchant=true, enchantType=2, enchantID=40, timeLeft=131000}
main = addon.readHand(16)
assert(main.item == 6947 and main.stone.item == 2862 and main.stone.seconds == 131)
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function()
    return {enchantID=323, hasExpirationTime=true, remainingTimeMs=610000}
end
main = addon.readHand(16)
assert(main.seconds == 610 and main.stone.seconds == 131 and main.charges == 8)
assert(addon.activeCoating(main, "sharp").item == 2862 and addon.activeCoating(main, false).item == 6947)
entries[0][2], entries[0][3] = entries[0][3], entries[0][2]
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() return {enchantID=40} end
main = addon.readHand(16)
assert(main.item == 6947 and main.stone.seconds == 131)
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() return nil end
entries[0][3] = nil
entries[0][2].timeLeft = 0
assert(addon.readHand(16).state == "bare")
entries[1][1].timeLeft = secret
assert(addon.readHand(17).state == "unknown")
C_Item.GetWeaponEnchantInfo = nil
assert(addon.readHand(17).state == "bare")
print("Poison monitor tests passed")
