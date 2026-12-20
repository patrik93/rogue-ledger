local name, addon = ...
local active = false
local history = {}
local limit = 500
local function append(line)
    if #history >= limit then table.remove(history, 1) end
    history[#history + 1] = line
end

local stages = {
    retained = "Kept previous open loot during new cast",
    resolved = "Verified living loot source through the game unit mapping",
    unresolved = "Could not verify living loot source",
    sent = "Pick Pocket sent",
    changed = "Live target no longer matches",
    missing = "Coin slot has no source",
    different = "Conflicting loot source or multiple coin slots",
    empty = "No coin slot in snapshot",
    label = "Coin label unavailable, awaiting receipt",
    cast = "Pick Pocket succeeded",
    repeatCast = "Ignored repeated Pick Pocket success",
    repeatPickup = "Ignored repeated pickup during rapid casts",
    blocked = "No live NPC selected, listening for receipt",
    review = "Pickup awaiting manual confirmation",
    existing = "Waiting for loot already open before Pick Pocket",
    snapshot = "Loot available at spell success",
    ready = "Loot ready",
    opened = "Loot opened",
    matched = "Matched NPC and coin slot",
    cleared = "Matched coin slot cleared",
    otherSlot = "Unmatched slot cleared",
    slotCredit = "Pickup confirmed from collected coin slot",
    walletCredit = "Pickup confirmed from matched coin amount and balance change",
    walletReview = "Coin amount and balance change matched for manual review",
    stealthCredit = "Credited by stealth and receipt timing",
    stealthCollected = "Collected Pick Pocket coin while stealthed",
    receipt = "Personal receipt recognized",
    unknown = "Receipt format unsupported",
    closed = "Loot closed",
    skipped = "Attempt unconfirmed",
    credited = "Pickup confirmed",
    readCount = "Loot slot count unavailable",
    readType = "Loot slot type unavailable",
    readSource = "Loot source unavailable",
    readClear = "Cleared slot index unavailable",
    readReceipt = "Money receipt hidden by client",
    share = "Group share recognized for manual review",
    restricted = "Unexpected gameplay read failure",
}

function addon.stage(key)
    if active and stages[key] then append(stages[key]) end
end

-- No generic event or message logger. The only input is a weapon slot.
local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function numberField(value)
    if readable(value) and type(value) == "number" and value >= 0
        and value <= 4294967295 and value == math.floor(value) then
        return tostring(value)
    end
    return "?"
end

local function inspect(slot)
    local query = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
    if not slot or not query then return "unavailable" end
    local info = query(slot)
    if not readable(info) then return "restricted" end
    if info == nil then return "no temporary enchant" end
    local duration = "?"
    if readable(info.hasExpirationTime) and info.hasExpirationTime then
        duration = numberField(info.remainingTimeMs)
    end
    return "enchant=" .. numberField(info.enchantID)
        .. " ms=" .. duration .. " charges=" .. numberField(info.chargesRemaining)
end

local function sample(label, slot)
    local ok, result = pcall(inspect, slot)
    if not ok then result = "unavailable" end
    local effect, status = addon.weaponEffect(slot)
    local second = effect and ("enchant=" .. numberField(effect.enchant) .. " seconds=" .. numberField(effect.seconds)) or status
    if effect and effect.stone then
        second = second .. " stone=" .. numberField(effect.stone.enchant) .. " seconds=" .. numberField(effect.stone.seconds)
    end
    local line = label .. " slot " .. result .. " / weapon " .. second
    append(line)
    print(line)
end

local function releaseName()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(name, "Version")
    return version and ("RogueLedger " .. version) or "RogueLedger"
end

local function stoneStatus(panelEnabled)
    local settings = addon.db.stones
    print(releaseName(), panelEnabled and "Panel on" or "Panel off",
        settings.enabled and "Stones on" or "Stones off", settings.strongest and "Strongest" or "All tiers")
    for _, slot in ipairs({INVSLOT_MAINHAND, INVSLOT_OFFHAND}) do
        local id, kind = addon.weaponID(slot)
        print(slot == INVSLOT_MAINHAND and "Main hand" or "Off hand",
            kind or (id and "unknown type" or "no eligible weapon"), "matching icons", #addon.stoneChoices(kind))
    end
    local found, unavailable = false, false
    for _, family in ipairs(addon.stones) do
        for _, id in ipairs(family) do
            local count = addon.stock(id)
            if not count then
                unavailable = true
            elseif count > 0 then
                found = true
                local _, _, usable = addon.bestRank({id})
                print(addon.itemName(id), family.stone, "x" .. count, usable and "usable" or "usability unconfirmed")
            end
        end
    end
    if unavailable then print("Some stone counts unavailable.") end
    if not found then print("No supported stones detected in bags.") end
end

function addon.diagnostics(command, poisonsEnabled)
    if command == "debug clear" then
        history = {}
        print("RogueLedger diagnostics cleared.")
    elseif command == "stones" then
        stoneStatus(poisonsEnabled)
    elseif command == "reminders" then
        local levels = {[0]="normal", "amber", "red"}
        for _, slot in ipairs({INVSLOT_MAINHAND, INVSLOT_OFFHAND}) do
            local hand = addon.readHand(slot)
            local level, _, muted, status = addon.reminderDisplay(slot, addon.weaponID(slot), hand)
            print(slot == INVSLOT_MAINHAND and "Main hand" or "Off hand", hand.state,
                hand.seconds and (hand.seconds .. "s") or "no timer", levels[level],
                status or (muted and ("muted - " .. muted)) or (hand.item and "alerts on" or "no tracked coating"))
            if hand.stone then
                local stoneLevel = addon.reminderDisplay(slot, addon.weaponID(slot), hand.stone)
                print("  Stone", hand.stone.seconds .. "s", levels[stoneLevel])
            end
        end
    elseif command == "debug" then
        active = not active
        if not active then history = {} end
        print(active and (releaseName() .. " diagnostics on. Use /rledger debug show.") or "Diagnostics off and cleared.")
    elseif command == "debug show" then
        print("Diagnostic entries in memory", #history)
        for i = math.max(1, #history - 9), #history do print(history[i]) end
    elseif command == "probe" then
        if not active or not poisonsEnabled then
            print("Enable the poison module and /rledger debug first.")
            return true
        end
        sample("MH", INVSLOT_MAINHAND)
        sample("OH", INVSLOT_OFFHAND)
    else
        return false
    end
    return true
end
