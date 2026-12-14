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

local function readSlot(slot)
    if not slot then return { state = "unknown" } end
    local equipped = GetInventoryItemID("player", slot)
    if not readable(equipped) then return { state = "unknown" } end
    if not equipped then return { state = "empty" } end
    local hand = { state = "unknown" }
    local query = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
    if not query then return hand end
    local info = query(slot)
    if not readable(info) then return hand end
    if not info then
        hand.state = "bare"
        return hand
    end
    local id = number(info.enchantID)
    if not id then return hand end
    hand.item = items[id] or stoneEffects[id]
    hand.state = items[id] and "poison" or (stoneEffects[id] and "stone" or "other")
    if readable(info.hasExpirationTime) and info.hasExpirationTime then
        local ms = number(info.remainingTimeMs)
        if ms then hand.seconds = math.ceil(ms / 1000) end
    end
    if hand.state == "poison" then
        local charges = number(info.chargesRemaining)
        if charges and charges > 0 then hand.charges = charges end
    end
    return hand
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
