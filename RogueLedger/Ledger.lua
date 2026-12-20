local _, addon = ...

-- A fresh send clears the time guard. A distinct readable cast can also
-- start immediately, even when two pickups pay the same amount.
function addon.repeatedSuccess(cast, previous, now, replayUntil)
    if cast and previous then return cast == previous end
    return now < replayUntil
end

-- A second cast can receive the previous pickup's delayed money event.
-- A changed target alone is not proof of a new source after /cleartarget.
function addon.repeatedPickup(previous, now, amount, verifiedSource)
    if not previous or now > previous.untilTime or amount ~= previous.amount then return false end
    return not verifiedSource or not previous.source or verifiedSource == previous.source
end

-- At most one live attempt. All events are reduced to gameplay facts first.
function addon.newLedger(credit, skip, readMoney, reviewCollected)
    local pending
    local tracker = {}
    function tracker:cancel()
        if pending then
            pending = nil
            skip()
        end
    end
    function tracker:cast(now, provisional, stealthed, beforeLoot)
        self:cancel()
        pending = { deadline = now + 2, confirmed = not provisional,
            stealthAtSend = provisional and stealthed == true, freshCast = provisional and beforeLoot }
        if beforeLoot and readMoney then
            pending.walletBefore = readMoney()
            if pending.walletBefore then pending.walletUntil = now + 1.5 end
        end
    end
    function tracker:waiting(now)
        if pending and pending.deadline and now > pending.deadline then self:cancel() end
        if pending and pending.walletUntil and now > pending.walletUntil then
            pending.walletBefore, pending.walletUntil = nil, nil
        end
        return pending ~= nil
    end
    function tracker:needsWindow()
        return pending and not pending.slot and not pending.closed
    end
    function tracker:windowClosed()
        return pending and pending.closed
    end
    function tracker:hasOpenConfirmedSlot()
        return pending and pending.confirmed and (pending.slot or pending.itemWindow) and not pending.closed
    end
    function tracker:holdItemWindow()
        pending.itemWindow = true
        self:requireSource()
        if pending.confirmed then pending.deadline = nil end
    end
    function tracker:completeItemPickup()
        if not pending or not pending.confirmed or pending.slot or pending.paid then return false end
        pending = nil
        return true
    end
    function tracker:needsSourceCheck()
        return pending and pending.reviewOnly and not pending.manualOnly and not pending.closed
    end
    function tracker:verifySource()
        pending.reviewOnly = nil
    end
    -- Unresolved sources can still be verified later, but never by timing alone.
    function tracker:requireSource()
        if pending then
            pending.stealthAtSend, pending.stealthUntil = false, nil
        end
    end
    function tracker:discardWallet()
        pending.walletBefore, pending.walletUntil, pending.walletVerified = nil, nil, nil
        pending.walletBlocked = true
    end
    function tracker:requireFreshSlot()
        self:discardWallet()
        pending.requireSlot = true
    end
    function tracker:requireReview()
        self:requireSource()
        self:discardWallet()
        pending.manualOnly = true
    end
    function tracker:observeAmount(amount)
        if not pending or not amount then return end
        if pending.amount and pending.amount ~= amount then return self:cancel() end
        pending.amount = amount
    end
    function tracker:review(now, replacing)
        if pending and pending.confirmed and pending.paid and not pending.slot
            and (replacing or now >= pending.reviewAt) then
            local amount = pending.amount
            pending = nil
            return amount
        end
    end
    function tracker:match(now, slot, amount, reviewOnly, reviewWallet)
        if not self:waiting(now) then return end
        if not slot or pending.closed then return self:cancel() end
        if (pending.slot and slot ~= pending.slot) or (pending.amount and amount and pending.amount ~= amount) then
            return self:cancel()
        end
        if pending.paid and not pending.slot then
            if not amount or amount ~= pending.amount then return self:cancel() end
            pending.exactReceipt = true
        end
        if not pending.slot or not reviewOnly then pending.reviewOnly = reviewOnly end
        -- A readable creature source can support manual review with the
        -- pre-loot sample even when the client hides the live NPC identity.
        if pending.reviewOnly and not reviewWallet then
            pending.walletBefore, pending.walletUntil = nil, nil
        end
        pending.slot, pending.amount = slot, amount or pending.amount
        if amount then
            if not pending.reviewOnly and not pending.walletBlocked and not pending.slotAmount and not pending.walletBefore
                and not pending.paid and readMoney then
                pending.walletBefore = readMoney()
                if pending.walletBefore then pending.walletUntil = now + 0.75 end
            end
            pending.slotAmount = amount
        end
        if pending.confirmed then pending.deadline = nil end
    end
    local function settle()
        if not pending.confirmed or not pending.slot then return end
        -- Forever can clear and close verified Pick Pocket loot without
        -- delivering a money receipt. Closing alone never proves collection.
        local collectedSlot = pending.cleared and pending.closed and pending.slotAmount
        local collectedReceipt = pending.paid and
            (pending.cleared or (pending.closed and pending.exactReceipt))
        if not collectedSlot and not collectedReceipt and not pending.walletVerified
            and not pending.stealthCollected then return end
        local amount = pending.amount
        local fromSlot = not pending.paid
        local fromWallet = not collectedSlot and not collectedReceipt and pending.walletVerified
        local stealthCollected = pending.stealthCollected
        local reviewOnly = pending.manualOnly or (pending.reviewOnly and not stealthCollected)
        pending = nil
        if reviewOnly then reviewCollected(amount, fromWallet)
        else credit(amount, fromSlot, nil, fromWallet, stealthCollected) end
    end
    local function markStealthCollection(stealthed)
        if stealthed and pending.freshCast and pending.slotAmount and not pending.manualOnly then
            pending.stealthCollected = true
        end
    end
    function tracker:verifyCollection(now, lootSignaled, stealthed)
        if not self:waiting(now) or not pending.closed or not pending.slotAmount
            or not pending.walletBefore or (pending.reviewOnly and not lootSignaled) then return end
        local current = readMoney()
        if current == pending.walletBefore then return end
        local delta = current and current - pending.walletBefore
        pending.walletBefore, pending.walletUntil = nil, nil
        if delta ~= pending.slotAmount then return end
        pending.walletVerified = true
        markStealthCollection(stealthed)
        settle()
    end
    function tracker:confirm(now)
        if not self:waiting(now) or pending.confirmed then return false end
        pending.confirmed = true
        if pending.stealthAtSend then
            pending.stealthUntil = now + 1.5
            if pending.closed and not pending.slot then pending.deadline = pending.stealthUntil end
        end
        if not pending.closed then
            pending.deadline = nil
            if not pending.slot and not pending.itemWindow then pending.deadline = now + 2 end
        end
        settle()
        return true
    end
    function tracker:clear(now, slot, stealthed)
        if not self:waiting(now) or pending.closed or not pending.slot or slot ~= pending.slot then return false end
        pending.cleared = true
        markStealthCollection(stealthed)
        settle()
        return true
    end
    function tracker:receipt(now, amount, groupShare, stealthed)
        if not self:waiting(now) then return end
        if pending.requireSlot and not pending.slot then return end
        if groupShare then
            -- A share can come from another player looting. Offer only an
            -- unresolved amount and leave its attribution to the player.
            if pending.slot or pending.paid or (pending.amount and amount ~= pending.amount) then return end
            self:requireReview()
        end
        if not amount or (pending.amount and amount ~= pending.amount) then
            return self:cancel()
        end
        if not pending.slot then
            if pending.paid then return self:cancel() end
            -- Only a receipt arriving after success qualifies. Consume the
            -- attempt before updating the display or receiving another event.
            if pending.stealthUntil and now <= pending.stealthUntil then
                pending = nil
                credit(amount, false, true)
                return
            end
            pending.paid, pending.amount, pending.reviewAt = true, amount, now + 0.35
            pending.deadline = math.max(pending.deadline or now, now + 0.5)
            return
        end
        -- An exact personal receipt for a known offer can also establish
        -- collection on close when auto-loot omits the slot-clear event.
        if not pending.paid then pending.exactReceipt = pending.amount ~= nil end
        pending.amount = amount
        pending.paid = true
        if pending.exactReceipt then markStealthCollection(stealthed) end
        settle()
    end
    function tracker:close(now)
        if not self:waiting(now) or pending.closed then return end
        if not pending.slot then
            pending.closed = true
            pending.deadline = math.max(now + 0.5, pending.stealthUntil or 0)
            return
        end
        -- A verified coin amount can still match a receipt just after close.
        if not pending.cleared and not pending.exactReceipt and not pending.slotAmount then
            return self:cancel()
        end
        pending.closed, pending.deadline = true, now + 0.4
        settle()
    end
    return tracker
end

-- Replay synthetic events without touching saved data. Fail closed if the
-- reducer or receipt parser no longer agrees with these invariants.
function addon.ledgerCheck()
    local prior = {amount=9, source="Creature-1", untilTime=11.5}
    if not addon.repeatedPickup(prior, 10.1, 9, nil)
        or not addon.repeatedPickup(prior, 10.1, 9, "Creature-1")
        or addon.repeatedPickup(prior, 10.1, 9, "Creature-2")
        or addon.repeatedPickup(prior, 10.1, 10, nil)
        or addon.repeatedPickup(prior, 11.6, 9, nil) then return false end
    if not addon.repeatedSuccess("Cast-A", "Cast-A", 11, 10.5)
        or addon.repeatedSuccess("Cast-B", "Cast-A", 10, 10.5)
        or not addon.repeatedSuccess(nil, "Cast-A", 10, 10.5)
        or addon.repeatedSuccess(nil, nil, 10, 0) then return false end
    local parse = addon.coinParser("%d Gold", "%d Silver", "%d Copper", "You loot %s.")
    local amount = parse("You loot 2 Gold, 1 Silver 3 Copper.", true)
    if amount ~= 20103 or parse("Your share is 3 Copper.", true) then return false end
    local total = 0
    local t = addon.newLedger(function(n) total = total + n end, function() end)
    t:cast(0)
    t:match(1, 1, amount)
    t:receipt(20, amount)
    t:clear(21, 1)
    t:clear(21, 1)
    if total ~= amount then return false end
    t:cast(22)
    t:match(22, 1, amount)
    t:clear(22, 1)
    t:close(22)
    t:receipt(22.1, amount)
    t:cast(23)
    t:match(23, 1, amount)
    t:receipt(23, 1)
    t:clear(23, 1)
    t:cast(24)
    t:match(27, 1, amount)
    t:clear(27, 1)
    t:receipt(27, amount)
    if total ~= 2 * amount then return false end
    t:cast(30, true)
    t:match(30, 1, nil)
    t:clear(30, 1)
    t:receipt(30, amount)
    t:close(30)
    if total ~= 2 * amount then return false end
    t:confirm(30.1)
    t:confirm(30.2)
    if total ~= 3 * amount then return false end
    t:cast(31)
    t:match(31, 1, 22)
    t:receipt(31, 22)
    if total ~= 3 * amount then return false end
    t:close(31)
    t:close(31)
    if total ~= 3 * amount + 22 then return false end
    t:cast(32, true)
    t:receipt(32, 22)
    if t:review(32.4) then return false end
    t:confirm(32.4)
    if t:review(32.5) ~= 22 or t:review(32.6) then return false end
    t:cast(33)
    t:receipt(33, 22)
    t:match(33, 1, 22)
    t:clear(33, 1)
    local before = 3 * amount + 44
    if total ~= before then return false end
    -- Live trace: matched 9 Copper, slot cleared, two closes, no chat event.
    local nine = parse("9 Copper", false)
    if nine ~= 9 then return false end
    t:cast(34, true)
    t:confirm(34)
    t:match(34, 1, nine)
    t:clear(34, 1)
    t:close(34)
    if total ~= before + 9 then return false end
    t:close(34)
    t:receipt(34.1, nine)
    t:cast(35)
    t:match(35, 1, nine)
    t:clear(35, 2)
    t:close(35)
    t:cast(36, true)
    t:match(36, 1, nine)
    t:clear(36, 1)
    t:close(36)
    if total ~= before + 9 then return false end
    t:cast(40, true, true)
    t:confirm(41)
    t:close(41.1)
    t:receipt(42.5, nine)
    t:receipt(42.5, nine)
    if total ~= before + 18 then return false end
    t:cast(43, true, true)
    t:confirm(43)
    t:receipt(44.51, nine)
    if t:review(44.9) ~= nine then return false end
    t:cast(45, true, true)
    t:requireSource()
    t:confirm(45)
    t:receipt(45.1, nine)
    if total ~= before + 18 or t:review(45.5) ~= nine then return false end
    t:cast(47)
    t:match(47, 1, nine)
    t:close(47)
    if t:clear(47.1, 1) or total ~= before + 18 then return false end
    t:receipt(47.2, nine)
    t:receipt(47.3, nine)
    t:cast(48)
    t:match(48, 1, nine)
    t:close(48)
    t:receipt(48.5, nine)
    t:cast(49)
    t:match(49, 1, nine)
    t:close(49)
    t:receipt(49.2, 10)
    if total ~= before + 27 then return false end
    local balance = 100
    local verified
    local wallet = addon.newLedger(function(n, _, _, fromWallet)
        if fromWallet then verified = n end
    end, function() end, function() return balance end)
    wallet:cast(50, true, false, true)
    balance = balance + nine
    wallet:match(50, 1, nine)
    wallet:close(50.1)
    wallet:verifyCollection(50.1)
    if verified then return false end
    wallet:confirm(50.3)
    return verified == nine
end
