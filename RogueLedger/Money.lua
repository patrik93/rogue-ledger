local _, addon = ...
local frame, strip, tracker, parse, parseShare, victim, castMouse, coinSource
local skipped = 0
local spell = 921
local ready = false
local status = "disabled"
local lootBoundary, lootSignaled, snapshotProblem
-- The pickup guard survives a new macro press independently of cast replay.
local lastCast, replayUntil = nil, 0
local lastPickup
local reviewButton, reviewAmount, reviewItems, credit
local itemLoot
local recentItemRows = {}
local maxCopper = 9007199254740991

local function dismissReview()
    reviewAmount, reviewItems = nil, nil
    if reviewButton then reviewButton:Hide() end
end

local function coins(n, size)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        local ok, value = pcall(C_CurrencyInfo.GetCoinTextureString, n, size or 14)
        if ok and value and value ~= "" then return value end
    end
    return string.format("%dg %ds %dc", math.floor(n / 10000), math.floor(n / 100) % 100, n % 100)
end

local function pickupText(amount, vendor, size)
    if vendor and vendor > 0 then
        local itemValue = "(+" .. coins(vendor, size) .. ")"
        if amount == 0 then return itemValue end
        return "+" .. coins(amount, size) .. " " .. itemValue
    end
    return "+" .. coins(amount, size)
end

local function draw()
    local db = addon.db.ledger
    strip:SetShown(db.visible and db.enabled)
    strip.text:SetText((ready and "" or "Paused  ") .. coins(db.lifetimeCopper))
    local width = math.max(100, strip.text:GetStringWidth() + 20)
    for i = 1, addon.recentLimit do
        local row = strip.rows[i]
        local amount = db.recentCopper[i]
        if amount then
            row:SetText(pickupText(amount, db.recentVendorCopper[i], 11))
            if i == 1 then row:SetTextColor(0.50, 0.94, 0.61)
            else row:SetTextColor(0.91, 0.91, 0.94) end
            width = math.max(width, row:GetStringWidth() + 20)
        else
            row:SetText("")
        end
    end
    strip:SetWidth(width)
    addon.sectionWidth("money", db.visible and db.enabled and width or 0)
end

local function vendorPrice(itemID)
    local ok, value = pcall(function() return (select(11, C_Item.GetItemInfo(itemID))) end)
    if ok and (not issecretvalue or not issecretvalue(value)) and type(value) == "number"
        and value >= 0 and value <= maxCopper and value == math.floor(value) then return value end
end

local function valueCollectedItems(loot)
    local collected = loot.collected
    local row = loot.row
    loot.collected = {}
    for itemID, quantity in pairs(collected) do
        local function apply(price)
            if not price or price == 0 then return end
            local db = addon.db.ledger
            local amount = price * quantity
            if amount > maxCopper - db.lifetimeVendorCopper then return end
            db.lifetimeVendorCopper = db.lifetimeVendorCopper + amount
            for i = 1, addon.recentLimit do
                if recentItemRows[i] == row then
                    db.recentVendorCopper[i] = db.recentVendorCopper[i] + amount
                    break
                end
            end
            draw()
        end
        local price = vendorPrice(itemID)
        if price then
            apply(price)
        elseif Item and Item.CreateFromItemID then
            local id = itemID
            pcall(function()
                Item:CreateFromItemID(id):ContinueOnItemLoad(function() apply(vendorPrice(id)) end)
            end)
        end
    end
end

local function createStrip()
    strip = CreateFrame("Frame", nil, addon.sharedPanel())
    strip:SetSize(100, 112)
    strip:SetPoint("RIGHT")
    strip:EnableMouse(true)
    addon.drag(strip)
    local heading = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    heading:SetPoint("TOP", 0, -3)
    heading:SetText("Pocket Money")
    strip.text = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    strip.text:SetPoint("TOP", 0, -17)
    local recent = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    recent:SetPoint("TOP", 0, -35)
    recent:SetText("Recent")
    strip.rows = {}
    for i = 1, addon.recentLimit do
        local row = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row:SetPoint("TOP", strip, "TOP", 0, -49 - (i-1)*15)
        strip.rows[i] = row
    end
    strip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Pocket Money • Lifetime")
        local db = addon.db.ledger
        GameTooltip:AddLine(coins(db.lifetimeCopper))
        if db.lifetimeVendorCopper > 0 then
            GameTooltip:AddLine("Lifetime item value " .. coins(db.lifetimeVendorCopper))
        end
        local history = db.recentCopper
        if history[1] then GameTooltip:AddLine("Recent pickups (newest first)") end
        for i, amount in ipairs(history) do
            GameTooltip:AddLine(pickupText(amount, db.recentVendorCopper[i]))
        end
        GameTooltip:AddLine("Unconfirmed attempts since reload: " .. skipped)
        GameTooltip:AddLine("Shift-drag to move the panel")
        GameTooltip:Show()
    end)
    local function leave(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    strip:SetScript("OnLeave", leave)
    strip:SetScript("OnHide", leave)
    reviewButton = CreateFrame("Button", nil, strip)
    reviewButton:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT", 0, -3)
    reviewButton:SetSize(265, 26)
    reviewButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local backdrop = reviewButton:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints()
    backdrop:SetColorTexture(0.08, 0.06, 0.02, 0.95)
    reviewButton.text = reviewButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reviewButton.text:SetPoint("CENTER")
    reviewButton:SetScript("OnClick", function(_, button)
        local amount, items = reviewAmount, reviewItems
        dismissReview()
        if amount and button == "LeftButton" then credit(amount, nil, nil, nil, nil, items) end
    end)
    dismissReview()
end

local function readGameplay(query, ...)
    local ok, value = pcall(query, ...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value, true end
end

-- Check the target's type before querying a GUID. Only a temporary NPC
-- reference is retained for the attempt and its short replay window.
local function liveNPC(unit)
    local exists, readable = readGameplay(UnitExists, unit)
    if not exists then return nil, not readable end
    for _, query in ipairs({UnitIsPlayer, UnitPlayerControlled, UnitIsDeadOrGhost}) do
        local excluded, readable = readGameplay(query, unit)
        if not readable or excluded then return nil, not readable, nil, readable and excluded end
    end
    local ok, id = pcall(UnitGUID, unit)
    if not ok or (issecretvalue and issecretvalue(id)) then return nil, true, true end
    if type(id) == "string" and id:match("^Creature%-") then return id end
end

-- Resolve only the known creature GUID and use the returned token immediately.
local function liveLootSource(source)
    local target, targetRestricted = liveNPC("target")
    if source == target then return true end
    local mouse, mouseRestricted = liveNPC("mouseover")
    if source == mouse then return true end
    local restricted = targetRestricted or mouseRestricted
    if not UnitTokenFromGUID then return false, restricted end
    local token, readable = readGameplay(UnitTokenFromGUID, source)
    if type(token) ~= "string" or
        (token ~= "target" and token ~= "mouseover" and not token:match("^nameplate%d+$")) then
        return false, restricted or not readable
    end
    local id, idRestricted, checkedLiving, excluded = liveNPC(token)
    -- The API already mapped the exact source. A second readable GUID must
    -- agree. A hidden GUID is fine if all living-NPC checks succeeded.
    if id == source or checkedLiving then
        addon.stage("resolved")
        return true
    end
    return false, restricted or idRestricted, excluded
end

local function retryLootSource()
    if not coinSource or not tracker:needsSourceCheck() then return end
    local alive, _, excluded = liveLootSource(coinSource)
    if excluded then
        addon.stage("different")
        tracker:cancel()
    elseif alive then
        victim, castMouse = coinSource, nil
        tracker:verifySource()
        addon.stage("matched")
    end
end

local function lootCount()
    local count = readGameplay(GetNumLootItems)
    if type(count) == "number" then return count end
end

local function coinLabel(slot)
    local ok, _, label = pcall(GetLootSlotInfo, slot)
    if ok then return parse(label, false) end
end

local function lootItem(index)
    local link = readGameplay(GetLootSlotLink, index)
    local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)"))
    if not id or id < 1 or id > 4294967295 then return end
    local ok, _, _, quantity, _, _, locked = pcall(GetLootSlotInfo, index)
    if ok and (not issecretvalue or (not issecretvalue(quantity) and not issecretvalue(locked)))
        and not locked and type(quantity) == "number" and quantity >= 1
        and quantity <= 2147483647 and quantity == math.floor(quantity) then
        return {id=id, quantity=quantity}
    end
end

local function captureItems(slots, source)
    if not slots or not GetLootSlotLink or not C_Item or not C_Item.GetItemInfo then return end
    local itemOnly = source == nil
    if itemOnly and (coinSource or not lootSignaled) then return end
    for _, index in ipairs(slots) do
        local ok, itemSource, _, extra = pcall(GetLootSourceInfo, index)
        if ok and (not issecretvalue or (not issecretvalue(itemSource) and not issecretvalue(extra)))
            and not extra and type(itemSource) == "string" and itemSource:match("^Creature%-")
            and (not source or itemSource == source)
            and (not itemLoot or itemLoot.source == itemSource) then
            if not source and (not victim or victim == itemSource or castMouse == itemSource)
                and liveLootSource(itemSource) then source = itemSource end
            local item = source and lootItem(index)
            if item then
                itemLoot = itemLoot or {source=source, slots={}, collected={}, remaining=0, itemOnly=itemOnly}
                if itemLoot.slots[index] ~= false then
                    if not itemLoot.slots[index] then itemLoot.remaining = itemLoot.remaining + 1 end
                    itemLoot.slots[index] = item
                end
            end
        end
    end
    if itemOnly and itemLoot and not itemLoot.row then tracker:holdItemWindow() end
end

local function refreshItemSlot(slot)
    if itemLoot and not itemLoot.closed and (not issecretvalue or not issecretvalue(slot))
        and type(slot) == "number" and slot > 0 and slot == math.floor(slot)
        and readGameplay(GetLootSlotType, slot) == Enum.LootSlotType.Item then
        captureItems({slot}, coinSource)
    end
end

local function collectItem(slot)
    if not itemLoot or (issecretvalue and issecretvalue(slot)) or type(slot) ~= "number" then return false end
    local item = itemLoot.slots[slot]
    if not item then return false end
    itemLoot.slots[slot] = false
    itemLoot.remaining = itemLoot.remaining - 1
    local collected = itemLoot.collected
    collected[item.id] = (collected[item.id] or 0) + item.quantity
    if itemLoot.row then valueCollectedItems(itemLoot) end
    return true
end

local function incompleteSnapshot(reason)
    if snapshotProblem ~= reason then addon.stage(reason) end
    snapshotProblem = reason
    tracker:requireSource()
end

local function matchWindow(now, count)
    if not count then
        incompleteSnapshot("readCount")
        return
    end
    local slot, itemSlots
    for i = 1, count do
        local kind = readGameplay(GetLootSlotType, i)
        if kind == nil then
            incompleteSnapshot("readType")
            return
        end
        if kind == Enum.LootSlotType.Money then
            if slot then
                addon.stage("different")
                return tracker:cancel()
            end
            slot = i
        elseif kind == Enum.LootSlotType.Item then
            itemSlots = itemSlots or {}
            itemSlots[#itemSlots + 1] = i
        end
    end
    -- LOOT_READY can be repeated or contain an incomplete snapshot.
    if not slot then
        captureItems(itemSlots)
        addon.stage("empty")
        return
    end
    if itemLoot then itemLoot.itemOnly = false end
    local ok, source, _, extra = pcall(GetLootSourceInfo, slot)
    if not ok or (issecretvalue and (issecretvalue(source) or issecretvalue(extra))) then
        incompleteSnapshot("readSource")
        local amount = coinLabel(slot)
        if amount then tracker:match(now, slot, amount, true) end
        return
    end
    if not source and not extra then
        tracker:observeAmount(coinLabel(slot))
        addon.stage("missing")
        return
    end
    if extra or type(source) ~= "string" or not source:match("^Creature%-") then
        addon.stage("different")
        return tracker:cancel()
    end
    if (coinSource and coinSource ~= source) or (victim and source ~= victim and source ~= castMouse) then
        addon.stage("changed")
        return tracker:cancel()
    end
    local alive, restricted, excluded = liveLootSource(source)
    if excluded then
        addon.stage("different")
        return tracker:cancel()
    end
    if not alive then
        tracker:requireSource()
        addon.stage("unresolved")
        if not restricted then return end
    else
        victim = source
        castMouse = nil
    end
    coinSource = source
    if itemLoot and itemLoot.source ~= source then itemLoot = nil end
    if itemLoot then itemLoot.itemOnly = false end
    captureItems(itemSlots, source)
    local amount = coinLabel(slot)
    if not amount then addon.stage("label") end
    snapshotProblem = nil
    tracker:match(now, slot, amount, not alive, true)
    if alive and tracker:waiting(now) then
        addon.stage("matched")
    end
end

local function readStealth()
    if not IsStealthed then return false end
    local ok, value = pcall(IsStealthed)
    if not ok or (issecretvalue and issecretvalue(value)) then return false end
    return value == true or value == 1
end

local function stealthedCollection()
    return lootSignaled and coinSource and readStealth()
end

local function readMoney()
    if not GetMoney then return end
    local ok, value = pcall(GetMoney)
    if ok and (not issecretvalue or not issecretvalue(value)) and type(value) == "number"
        and value >= 0 and value <= 9007199254740991 and value == math.floor(value) then
        return value
    end
end

local function expirePickup()
    if not lastPickup or GetTime() > lastPickup.untilTime then
        lastPickup = nil
        frame:SetScript("OnUpdate", nil)
    end
end

local function stopAttempt()
    victim, castMouse, coinSource = nil, nil, nil
    lootBoundary, lootSignaled, snapshotProblem = nil, nil, nil
    itemLoot = nil
    frame:UnregisterEvent("CHAT_MSG_MONEY")
    frame:UnregisterEvent("LOOT_READY")
    frame:UnregisterEvent("LOOT_OPENED")
    frame:UnregisterEvent("LOOT_SLOT_CHANGED")
    frame:UnregisterEvent("LOOT_SLOT_CLEARED")
    frame:UnregisterEvent("LOOT_CLOSED")
    frame:UnregisterEvent("PLAYER_LEAVING_WORLD")
    frame:SetScript("OnUpdate", lastPickup and expirePickup or nil)
end

local function finishAttempt()
    if itemLoot and not itemLoot.closed and itemLoot.remaining > 0
        and (itemLoot.row or itemLoot == reviewItems) then
        frame:UnregisterEvent("CHAT_MSG_MONEY")
        frame:SetScript("OnUpdate", lastPickup and expirePickup or nil)
    else
        stopAttempt()
    end
end

local function finishItemOnly()
    if itemLoot and itemLoot.itemOnly and itemLoot.closed and next(itemLoot.collected)
        and tracker:completeItemPickup() then
        credit(0, true, nil, nil, nil, itemLoot)
    end
end

local function inspectAvailable(now)
    local count = lootCount()
    if lootBoundary then
        if count == 0 then lootBoundary = nil end
        return
    end
    if tracker:windowClosed() then
        if count == 0 then tracker:verifyCollection(now, lootSignaled, stealthedCollection()) end
    elseif tracker:needsWindow() then
        if not count or count > 0 then
            if count then addon.stage("snapshot") end
            matchWindow(now, count)
        end
    end
    if not tracker:waiting(now) then finishAttempt() end
end

local function showReview(amount, items)
    addon.stage("review")
    if addon.db.ledger.visible then
        reviewAmount, reviewItems = amount, items
        reviewButton.text:SetText("Pick Pocket? Add " .. coins(amount) .. "   •   Right-click to skip")
        reviewButton:SetWidth(reviewButton.text:GetStringWidth() + 24)
        reviewButton:Show()
    end
end

local function offerReview(now, replacing)
    local amount = tracker:review(now, replacing)
    if not amount then return false end
    replayUntil = now + 0.5
    stopAttempt()
    showReview(amount)
    return true
end

local function onEvent(event, first, spellID, cast)
    local now = GetTime()
    if event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if (issecretvalue and issecretvalue(first)) or first ~= "player" or spellID ~= spell then return end
        local sent = event == "UNIT_SPELLCAST_SENT"
        if not sent then
            -- The second success argument identifies a spell cast. Ignore
            -- restricted values and all other identifier types.
            if (issecretvalue and issecretvalue(cast)) or type(cast) ~= "string"
                or not cast:match("^Cast%-") then cast = nil end
            if addon.repeatedSuccess(cast, lastCast, now, replayUntil) then
                addon.stage("repeatCast")
                if tracker:waiting(now) then inspectAvailable(now) end
                return
            end
            lastCast = cast
        end
        addon.stage(sent and "sent" or "cast")
        local count = lootCount()
        if sent then
            -- A new keypress cannot own an older open loot window.
            if count ~= 0 and tracker:waiting(now) and tracker:hasOpenConfirmedSlot() then
                addon.stage("retained")
                inspectAvailable(now)
                return
            end
            if count == 0 and tracker:windowClosed() then
                inspectAvailable(now)
            end
            offerReview(now, true)
        end
        if not sent and tracker:confirm(now) then
            finishItemOnly()
            inspectAvailable(now)
            return
        end
        local mouse, mouseRestricted = liveNPC("mouseover")
        local target, targetRestricted = liveNPC("target")
        target = target or mouse
        -- Forever can report success repeatedly, including after loot becomes
        -- readable. Keep any earlier receipt and slot evidence for this NPC.
        if not sent and tracker:waiting(now) and
            (victim == target or not target or not tracker:needsWindow()) then
            inspectAvailable(now)
            return
        end
        tracker:cancel()
        stopAttempt()
        victim = target
        if sent then
            if not count then
                lootBoundary = "unreadable"
                addon.stage("readCount")
            elseif count > 0 then
                lootBoundary = "waiting"
                addon.stage("existing")
            end
        end
        if mouse ~= target then castMouse = mouse end
        if sent then replayUntil = 0 end
        if not victim then addon.stage("blocked") end
        tracker:cast(now, sent, sent and not lootBoundary and readStealth(), count == 0)
        if lootBoundary == "waiting" then tracker:requireFreshSlot()
        elseif lootBoundary == "unreadable" then tracker:requireReview() end
        if targetRestricted or mouseRestricted or not count then tracker:requireSource() end
        frame:RegisterEvent("CHAT_MSG_MONEY")
        frame:RegisterEvent("LOOT_READY")
        frame:RegisterEvent("LOOT_OPENED")
        frame:RegisterEvent("LOOT_SLOT_CHANGED")
        frame:RegisterEvent("LOOT_SLOT_CLEARED")
        frame:RegisterEvent("LOOT_CLOSED")
        frame:RegisterEvent("PLAYER_LEAVING_WORLD")
        local nextCheck = now
        frame:SetScript("OnUpdate", function()
            local tick = GetTime()
            if lastPickup and tick > lastPickup.untilTime then lastPickup = nil end
            if offerReview(tick) then return end
            if not tracker:waiting(tick) then finishAttempt() return end
            if tick >= nextCheck and (tracker:needsWindow() or tracker:windowClosed()) then
                nextCheck = tick + 0.1
                if not pcall(inspectAvailable, tick) then
                    addon.stage("restricted")
                    tracker:cancel()
                    stopAttempt()
                end
            end
        end)
        if not sent then inspectAvailable(now) end
    elseif not tracker:waiting(now) then
        if event == "LOOT_SLOT_CLEARED" then collectItem(first)
        elseif event == "LOOT_SLOT_CHANGED" then refreshItemSlot(first)
        elseif itemLoot and (event == "LOOT_CLOSED" or event == "PLAYER_LEAVING_WORLD") then itemLoot.closed = true end
        finishAttempt()
    elseif lootBoundary and event ~= "PLAYER_LEAVING_WORLD" then
        -- Ignore the old window, including its receipts and slot clears.
        -- At close the old slot count can still be visible.
        local count = lootCount()
        if event == "LOOT_CLOSED" then
            lootBoundary = "closed"
            if count == 0 then lootBoundary = nil end
        elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
            if lootBoundary ~= "waiting" or count == 0 then
                lootBoundary = nil
                lootSignaled = true
                addon.stage(event == "LOOT_READY" and "ready" or "opened")
                matchWindow(now, count)
            end
        elseif count == 0 then
            lootBoundary = nil
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        lootSignaled = true
        addon.stage(event == "LOOT_READY" and "ready" or "opened")
        if tracker:windowClosed() then tracker:cancel()
        else matchWindow(now, lootCount()) end
    elseif event == "LOOT_SLOT_CHANGED" then
        if lootSignaled and tracker:needsWindow() then matchWindow(now, lootCount()) end
        if tracker:waiting(now) or (itemLoot and itemLoot.row) then refreshItemSlot(first) end
    elseif event == "LOOT_SLOT_CLEARED" then
        retryLootSource()
        if issecretvalue and issecretvalue(first) then addon.stage("readClear")
        elseif not collectItem(first) then
            if tracker:clear(now, first, stealthedCollection()) then addon.stage("cleared")
            else addon.stage("otherSlot") end
        end
    elseif event == "CHAT_MSG_MONEY" then
        local amount = parse(first, true)
        local secret = issecretvalue and issecretvalue(first)
        local groupShare
        if not amount then
            tracker:discardWallet()
            if lootSignaled and snapshotProblem then amount = parseShare(first, true) end
            if not amount then
                addon.stage(secret and "readReceipt" or "unknown")
                return
            end
            groupShare = true
        end
        addon.stage(groupShare and "share" or "receipt")
        if tracker:needsWindow() or tracker:windowClosed() then
            local count = lootCount()
            if tracker:windowClosed() then
                if not count then tracker:requireReview()
                elseif count > 0 then tracker:cancel() end
            elseif not count or count > 0 then
                matchWindow(now, count)
            end
        end
        if itemLoot and itemLoot.itemOnly then return end
        -- Ignore an echo without consuming the new attempt. A later verified
        -- slot or a different receipt can still establish a separate pickup.
        if (tracker:needsWindow() or tracker:windowClosed())
            and addon.repeatedPickup(lastPickup, now, amount, nil) then
            addon.stage("repeatPickup")
        elseif not groupShare or snapshotProblem then
            tracker:receipt(now, amount, groupShare, not groupShare and stealthedCollection())
        end
    elseif event == "LOOT_CLOSED" then
        addon.stage("closed")
        if itemLoot then itemLoot.closed = true end
        finishItemOnly()
        retryLootSource()
        tracker:close(now)
        -- The closing window can still report its old slot count here.
        tracker:verifyCollection(now, lootSignaled, stealthedCollection())
    else
        tracker:cancel()
    end
    if not tracker:waiting(now) then finishAttempt() end
end

credit = function(amount, fromSlot, fromStealth, fromWallet, stealthCollected, items)
    local db = addon.db.ledger
    if not ready or not db.enabled or amount > maxCopper - db.lifetimeCopper then return end
    if not items and fromSlot ~= nil and not fromStealth and itemLoot and itemLoot.source == coinSource then
        items = itemLoot
    end
    -- Manual confirmations have no fromSlot flag and may refer to an older pickup.
    if fromSlot ~= nil then
        local now = GetTime()
        local source
        if amount == 0 and items then source = items.source
        elseif stealthCollected then source = coinSource
        elseif not fromStealth and not fromWallet then source = victim end
        if addon.repeatedPickup(lastPickup, now, amount, source) then
            addon.stage("repeatPickup")
            return
        end
        replayUntil = now + 0.5
        lastPickup = {amount=amount, source=source or victim, untilTime=now + 1.5}
    end
    db.lifetimeCopper = db.lifetimeCopper + amount
    addon.stage(stealthCollected and "stealthCollected" or fromWallet and "walletCredit" or fromStealth and "stealthCredit"
        or (fromSlot and "slotCredit" or "credited"))
    local recent, vendor = db.recentCopper, db.recentVendorCopper
    for i = addon.recentLimit, 2, -1 do
        recent[i], vendor[i], recentItemRows[i] = recent[i-1], vendor[i-1], recentItemRows[i-1]
    end
    recent[1], vendor[1], recentItemRows[1] = amount, 0, nil
    if items then
        items.row = {}
        recentItemRows[1] = items.row
        valueCollectedItems(items)
    end
    draw()
    return true
end

function addon.recordPickup(amount)
    if not ready or not addon.db.ledger.enabled then return false end
    if type(amount) ~= "number" or amount ~= math.floor(amount) or amount < 1
        or amount > maxCopper - addon.db.ledger.lifetimeCopper then return false end
    dismissReview()
    tracker:cancel()
    stopAttempt()
    return credit(amount)
end

function addon.setLedger(enabled)
    dismissReview()
    lastCast, replayUntil = nil, 0
    lastPickup = nil
    if not frame then
        frame = CreateFrame("Frame")
        createStrip()
        parse = addon.coinParser(GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT, YOU_LOOT_MONEY)
        parseShare = addon.coinParser(GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT, LOOT_MONEY_SPLIT)
        tracker = addon.newLedger(credit, function()
            addon.stage("skipped")
            skipped = skipped + 1
        end, readMoney, function(amount, fromWallet)
            if fromWallet then addon.stage("walletReview") end
            replayUntil = GetTime() + 0.5
            showReview(amount, itemLoot and itemLoot.source == coinSource and itemLoot)
        end)
        frame:SetScript("OnEvent", function(_, event, first, second, third, fourth)
            local spellID, cast
            if event == "UNIT_SPELLCAST_SENT" then
                spellID = fourth
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
                spellID = third
                cast = second
            end
            if issecretvalue and issecretvalue(spellID) then return end
            if not pcall(onEvent, event, first, spellID, cast) then
                addon.stage("restricted")
                tracker:cancel()
                stopAttempt()
            end
        end)
    end
    tracker:cancel()
    stopAttempt()
    frame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    frame:UnregisterEvent("UNIT_SPELLCAST_SENT")
    local ok, passed = pcall(addon.ledgerCheck)
    local localOK, localAmount = pcall(function()
        return parse(string.format(YOU_LOOT_MONEY, string.format(COPPER_AMOUNT, 7)), true)
    end)
    local supported = type(GetLootSourceInfo) == "function" and type(GetLootSlotType) == "function"
        and type(GetLootSlotInfo) == "function" and type(UnitPlayerControlled) == "function"
        and Enum and Enum.LootSlotType and Enum.LootSlotType.Money ~= nil
    if not enabled then status = "disabled"
    elseif not ok or not passed then status = "paused (ledger self-test failed)"
    elseif not localOK or localAmount ~= 7 then status = "paused (coin format unsupported)"
    elseif not supported then status = "paused (loot or NPC API missing)"
    else status = "listening" end
    ready = status == "listening"
    if ready then
        frame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
        frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    end
    draw()
end

function addon.toggleMoney()
    dismissReview()
    local db = addon.db.ledger
    db.visible = not db.visible
    draw()
end

function addon.moneyStatus()
    return status
end
