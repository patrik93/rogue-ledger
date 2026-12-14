local _, addon = ...

-- Provisional enchant -> carried item IDs. See the plan for sources.
-- These mappings are for display only, never for applying a coating.
local items = {
    -- Instant I to VI
    [323] = 6947, [324] = 6949, [325] = 6950,
    [623] = 8926, [624] = 8927, [625] = 8928,
    -- Deadly I to V
    [7] = 2892, [8] = 2893, [626] = 8984, [627] = 8985, [2630] = 20844,
    [22] = 3775, [603] = 3776,
    [35] = 5237, [23] = 6951, [643] = 9186,
    [703] = 10918, [704] = 10920, [705] = 10921, [706] = 10922,
}

-- Ordered highest rank first. Only inspect carried counts for these items.
addon.families = {
    {key = "Instant", 8928, 8927, 8926, 6950, 6949, 6947},
    {key = "Deadly", 20844, 8985, 8984, 2893, 2892},
    {key = "Crippling", 3776, 3775},
    {key = "Mind-numbing", 9186, 6951, 5237},
    {key = "Wound", 10922, 10921, 10920, 10918},
}

-- Each standard tier is a separate clickable choice. The two Elemental
-- item IDs share an effect, so prefer the character-bound version first.
addon.stones = {
    {stone = "sharp", bonus = "+8", enchant = 1643, 12404},
    {stone = "sharp", bonus = "+6", enchant = 483, 7964},
    {stone = "sharp", bonus = "+4", enchant = 14, 2871},
    {stone = "sharp", bonus = "+3", enchant = 13, 2863},
    {stone = "sharp", bonus = "+2", enchant = 40, 2862},
    {stone = "blunt", bonus = "+8", enchant = 1703, 12643},
    {stone = "blunt", bonus = "+6", enchant = 484, 7965},
    {stone = "blunt", bonus = "+4", enchant = 21, 3241},
    {stone = "blunt", bonus = "+3", enchant = 20, 3240},
    {stone = "blunt", bonus = "+2", enchant = 19, 3239},
    {stone = "either", bonus = "2%", enchant = 2506, 287980, 18262},
}
local stoneEffects = {}
for _, family in ipairs(addon.stones) do
    stoneEffects[family.enchant] = family[#family]
end

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function number(value)
    if readable(value) and type(value) == "number" and value >= 0
        and value <= 4294967295 and math.floor(value) == value then
        return value
    end
end

local function coating(id, ms, charges)
    local hand = {item = items[id] or stoneEffects[id]}
    hand.state = items[id] and "poison" or (stoneEffects[id] and "stone" or "other")
    if ms then hand.seconds = math.ceil(ms / 1000) end
    if hand.state == "poison" and charges and charges > 0 then hand.charges = charges end
    return hand
end

-- This API takes a WeaponSlot enum, not an inventory slot number.
local function weaponEffect(slot)
    local slots = Enum and Enum.WeaponSlot
    local types = Enum and Enum.ItemEnchantType
    if not slots or not types or not C_Item or not C_Item.GetWeaponEnchantInfo then return end
    local index
    if slot == INVSLOT_MAINHAND then index = slots.MainHand
    elseif slot == INVSLOT_OFFHAND then index = slots.OffHand end
    if index == nil then return end
    local entries = C_Item.GetWeaponEnchantInfo(index)
    if not readable(entries) or type(entries) ~= "table" then return end
    local poison, stone, other
    for _, entry in ipairs(entries) do
        if not readable(entry) or not readable(entry.hasEnchant) then return nil, "restricted" end
        if entry.hasEnchant then
            local kind = number(entry.enchantType)
            if not kind then return nil, "restricted" end
            if kind == types.Temporary or kind == types.Imbue then
                local id, ms = number(entry.enchantID), number(entry.timeLeft)
                if not id or not ms then return nil, "restricted" end
                if ms > 0 then
                    local effect = coating(id, ms, number(entry.charges))
                    effect.enchant = id
                    if effect.state == "poison" then poison = effect
                    elseif effect.state == "stone" then stone = effect
                    else other = effect end
                end
            end
        end
    end
    if poison then poison.stone = stone end
    local found = poison or stone or other
    return found, found and "active" or "none"
end

function addon.weaponEffect(slot)
    local ok, hand, status = pcall(weaponEffect, slot)
    if ok then return hand, status or "unavailable" end
    return nil, "restricted"
end

local function readSlot(slot)
    if not slot then return { state = "unknown" } end
    local equipped = GetInventoryItemID("player", slot)
    if not readable(equipped) then return { state = "unknown" } end
    if not equipped then return { state = "empty" } end
    local hand = { state = "unknown" }
    local query = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
    if not query then return addon.weaponEffect(slot) or hand end
    local info = query(slot)
    if not readable(info) then return hand end
    if not info then
        local fallback, status = addon.weaponEffect(slot)
        if fallback then return fallback end
        if status ~= "restricted" then hand.state = "bare" end
        return hand
    end
    local id = number(info.enchantID)
    if not id then return hand end
    local ms
    if readable(info.hasExpirationTime) and info.hasExpirationTime then
        ms = number(info.remainingTimeMs)
    end
    local primary = coating(id, ms, number(info.chargesRemaining))
    -- The slot API can return just the poison while a stone is also active.
    -- Keep its timing for the matching effect and merge the other category.
    local list, status = addon.weaponEffect(slot)
    primary.partial = status == "restricted" or status == "unavailable"
    if list and primary.state == "poison" then
        primary.stone = list.state == "stone" and list or list.stone
        if list.item == primary.item then
            primary.seconds = primary.seconds or list.seconds
            primary.charges = primary.charges or list.charges
        end
    elseif list and primary.state == "stone" then
        local stone = list.stone or list
        if stone.item == primary.item then primary.seconds = primary.seconds or stone.seconds end
        if list.state == "poison" then
            list.stone = primary
            return list
        end
    end
    return primary
end

function addon.activeCoating(hand, isStone)
    if isStone then
        if hand.state == "stone" then return hand end
        return hand.stone
    end
    if hand.state == "poison" then return hand end
end

function addon.readHand(slot)
    -- Never reuse a previous weapon's timer or charges after a failed read.
    local ok, hand = pcall(readSlot, slot)
    if not ok then return { state = "unknown" } end
    return hand
end

function addon.warning(hand)
    if hand.state ~= "poison" and hand.state ~= "stone" then return 0 end
    local seconds, charges = hand.seconds or math.huge, hand.charges or math.huge
    if seconds <= 60 or charges <= 3 then return 2 end
    if seconds <= 300 or charges <= 10 then return 1 end
    return 0
end

function addon.stock(item)
    if not C_Item or not C_Item.GetItemCount then return nil end
    local ok, count = pcall(C_Item.GetItemCount, item, false, false, false, false)
    if ok then return number(count) end
end

function addon.bestRank(family)
    local carried, count
    for _, id in ipairs(family) do
        local n = addon.stock(id)
        if n and n > 0 then
            if not carried then carried, count = id, n end
            local ok, usable = pcall(C_Item.IsUsableItem, id)
            if ok and readable(usable) and usable then return id, n, true end
        end
    end
    return carried or family[#family], count or 0, false
end

function addon.stoneChoices(kind)
    local choices = {}
    local fallback
    local config = addon.db.stones
    if not config.enabled or (kind ~= "sharp" and kind ~= "blunt") then return choices end
    for _, family in ipairs(addon.stones) do
        if family.stone == kind or family.stone == "either" then
            local id, count, usable = addon.bestRank(family)
            if count > 0 then
                local choice = {family = family, id = id, count = count, usable = usable}
                if not config.strongest then
                    choices[#choices + 1] = choice
                elseif usable then
                    return {choice}
                elseif not fallback then
                    fallback = choice
                end
            end
        end
    end
    -- Keep stock visible without enabling a click when usability is unconfirmed.
    if fallback then return {fallback} end
    return choices
end

function addon.itemName(item)
    local ok, name = pcall(C_Item.GetItemNameByID, item)
    if ok and readable(name) and name then return name end
    return "Item " .. item
end
