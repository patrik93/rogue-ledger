local _, addon = ...

-- At most one live attempt. All events are reduced to gameplay facts first.
function addon.newLedger(credit, skip)
    local pending
    local tracker = {}
    function tracker:cancel()
        if pending then
            pending = nil
            skip()
        end
    end
    function tracker:cast(now, provisional)
        self:cancel()
        pending = { deadline = now + 2, confirmed = not provisional }
    end
    function tracker:waiting(now)
        if pending and pending.deadline and now > pending.deadline then self:cancel() end
        return pending ~= nil
    end
    function tracker:needsWindow()
        return pending and not pending.slot and not pending.closed
    end
    -- An isolated personal receipt has no source of its own. Only the player
    -- can attribute it when the client never supplies a matching coin slot.
    function tracker:review(now, replacing)
        if pending and pending.confirmed and pending.paid and not pending.slot
            and (replacing or now >= pending.reviewAt) then
            local amount = pending.amount
            pending = nil
            return amount
        end
    end
    function tracker:match(now, slot, amount)
        if not self:waiting(now) then return end
        if not slot or pending.closed then return self:cancel() end
        if pending.slot and (slot ~= pending.slot or (pending.amount and amount and pending.amount ~= amount)) then
            return self:cancel()
        end
        if pending.paid and not pending.slot then
            if not amount or amount ~= pending.amount then return self:cancel() end
            pending.exactReceipt = true
        end
        pending.slot, pending.amount = slot, amount or pending.amount
        if amount then pending.slotAmount = amount end
        if pending.confirmed then pending.deadline = nil end
    end
    local function settle()
        if not pending.confirmed or not pending.slot then return end
        -- Forever can clear and close verified Pick Pocket loot without
        -- delivering a money receipt. Closing alone never proves collection.
        local collectedSlot = pending.cleared and pending.closed and pending.slotAmount
        local collectedReceipt = pending.paid and
            (pending.cleared or (pending.closed and pending.exactReceipt))
        if not collectedSlot and not collectedReceipt then return end
        local amount = pending.amount
        local fromSlot = not pending.paid
        pending = nil
        credit(amount, fromSlot)
    end
    function tracker:confirm(now)
        if not self:waiting(now) or pending.confirmed then return false end
        pending.confirmed = true
        if not pending.closed then
            pending.deadline = nil
            if not pending.slot then pending.deadline = now + 2 end
        end
        settle()
        return true
    end
    function tracker:clear(now, slot)
        if not self:waiting(now) or not pending.slot or slot ~= pending.slot then return false end
        pending.cleared = true
        settle()
        return true
    end
    function tracker:receipt(now, amount)
        if not self:waiting(now) then return end
        if not amount or (pending.amount and amount ~= pending.amount) then
            return self:cancel()
        end
        if not pending.slot then
            if pending.paid then return self:cancel() end
            pending.paid, pending.amount, pending.reviewAt = true, amount, now + 0.35
            pending.deadline = math.max(pending.deadline, now + 0.5)
            return
        end
        -- An exact personal receipt for a known offer can also establish
        -- collection on close when auto-loot omits the slot-clear event.
        if not pending.paid then pending.exactReceipt = pending.amount ~= nil end
        pending.amount = amount
        pending.paid = true
        settle()
    end
    function tracker:close(now)
        if not self:waiting(now) or pending.closed then return end
        if not pending.slot then
            pending.closed, pending.deadline = true, now + 0.5
            return
        end
        if not pending.cleared and not pending.exactReceipt then return self:cancel() end
        pending.closed, pending.deadline = true, now + 0.4
        settle()
    end
    return tracker
end

-- Replay synthetic events without touching saved data. Fail closed if the
-- reducer or receipt parser no longer agrees with these invariants.
function addon.ledgerCheck()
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
    return total == before + 9
end
