local _, addon = ...
local frame, strip, tracker, parse, victim, castMouse
local skipped = 0
local spell = 921
local ready = false
local status = "disabled"
local preexistingUntil = 0
-- The pickup guard survives a new macro press independently of cast replay.
local lastCast, replayUntil = nil, 0
local lastPickup
local reviewButton, reviewAmount, credit

local function dismissReview()
    reviewAmount = nil
    if reviewButton then reviewButton:Hide() end
end

local function coins(n, size)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        local ok, value = pcall(C_CurrencyInfo.GetCoinTextureString, n, size or 14)
        if ok and value and value ~= "" then return value end
    end
    return string.format("%dg %ds %dc", math.floor(n / 10000), math.floor(n / 100) % 100, n % 100)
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
            row:SetText("+" .. coins(amount, 11))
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
        GameTooltip:AddLine(coins(addon.db.ledger.lifetimeCopper))
        local history = addon.db.ledger.recentCopper
        if history[1] then GameTooltip:AddLine("Recent pickups (newest first)") end
        for _, amount in ipairs(history) do GameTooltip:AddLine("+" .. coins(amount)) end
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
        local amount = reviewAmount
        dismissReview()
        if amount and button == "LeftButton" then credit(amount) end
    end)
    dismissReview()
end

-- Check the target's type before querying a GUID. Only a temporary NPC
-- reference is retained for the attempt and its short replay window.
local function liveNPC(unit)
    if not UnitExists(unit) or UnitIsPlayer(unit) or UnitPlayerControlled(unit)
        or UnitIsDeadOrGhost(unit) then return nil end
    local id = UnitGUID(unit)
    if id and id:match("^Creature%-") then return id end
end

-- The macro may have selected a new target by the time loot opens.
-- Resolve only the coin source and never cache a reusable nameplate token.
local function livePlate(source)
    if not UnitTokenFromGUID then return false end
    local token = UnitTokenFromGUID(source)
    if not token or not token:match("^nameplate%d+$") then return false end
    return liveNPC(token) == source
end

local function matchWindow(now)
    local slot
    for i = 1, GetNumLootItems() do
        if GetLootSlotType(i) == Enum.LootSlotType.Money then
            if slot then
                addon.stage("different")
                return tracker:cancel()
            end
            slot = i
        end
    end
    -- LOOT_READY can be repeated or contain an incomplete snapshot.
    if not slot then addon.stage("empty") return end
    local source, _, extra = GetLootSourceInfo(slot)
    if not source and not extra then
        local _, label = GetLootSlotInfo(slot)
        tracker:observeAmount(parse(label, false))
        addon.stage("missing")
        return
    end
    if extra or not source or not source:match("^Creature%-") then
        addon.stage("different")
        return tracker:cancel()
    end
    local target = liveNPC("target")
    local mouse = source ~= target and liveNPC("mouseover") or nil
    if victim and source ~= victim and source ~= castMouse then
        addon.stage("changed")
        return tracker:cancel()
    end
    if source ~= target and source ~= mouse then
        local ok, alive = pcall(livePlate, source)
        if not ok or not alive then
            tracker:requireSource()
            addon.stage("unresolved")
            return
        end
        addon.stage("plate")
    end
    victim = source
    castMouse = nil
    local _, label = GetLootSlotInfo(slot)
    local amount = parse(label, false)
    if not amount then addon.stage("label") end
    tracker:match(now, slot, amount)
    if tracker:waiting(now) then
        addon.stage("matched")
    end
end

local function stealthAtSend()
    if not IsStealthed then return false end
    local ok, value = pcall(IsStealthed)
    if not ok or (issecretvalue and issecretvalue(value)) then return false end
    return value == true or value == 1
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
    victim, castMouse = nil, nil
    frame:UnregisterEvent("CHAT_MSG_MONEY")
    frame:UnregisterEvent("LOOT_READY")
    frame:UnregisterEvent("LOOT_OPENED")
    frame:UnregisterEvent("LOOT_SLOT_CLEARED")
    frame:UnregisterEvent("LOOT_CLOSED")
    frame:UnregisterEvent("PLAYER_LEAVING_WORLD")
    frame:SetScript("OnUpdate", lastPickup and expirePickup or nil)
end

local function inspectAvailable(now)
    if tracker:windowClosed() then
        if GetNumLootItems() == 0 then tracker:verifyCollection(now) end
    elseif tracker:needsWindow() and GetNumLootItems() > 0 then
        addon.stage("snapshot")
        matchWindow(now)
    end
    if not tracker:waiting(now) then stopAttempt() end
end

local function offerReview(now, replacing)
    local amount = tracker:review(now, replacing)
    if not amount then return false end
    replayUntil = now + 0.5
    stopAttempt()
    addon.stage("review")
    if addon.db.ledger.visible then
        reviewAmount = amount
        reviewButton.text:SetText("Pick Pocket? Add " .. coins(amount) .. "   •   Right-click to skip")
        reviewButton:SetWidth(reviewButton.text:GetStringWidth() + 24)
        reviewButton:Show()
    end
    return true
end

local function onEvent(event, first, spellID, cast)
    local now = GetTime()
    if event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if first ~= "player" or spellID ~= spell then return end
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
        if sent then
            preexistingUntil = GetNumLootItems() > 0 and now + 2 or 0
            -- A new keypress cannot own an older open loot window.
            if now < preexistingUntil and tracker:waiting(now) then
                addon.stage("retained")
                inspectAvailable(now)
                return
            end
            if preexistingUntil == 0 and tracker:windowClosed() then
                inspectAvailable(now)
            end
            offerReview(now, true)
        elseif now < preexistingUntil and GetNumLootItems() > 0 then
            addon.stage("existing")
            return
        end
        if not sent and tracker:confirm(now) then
            inspectAvailable(now)
            return
        end
        local mouse = liveNPC("mouseover")
        local target = liveNPC("target") or mouse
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
        if sent and now < preexistingUntil then
            addon.stage("existing")
            skipped = skipped + 1
            victim = nil
            return
        end
        if mouse ~= target then castMouse = mouse end
        if sent then replayUntil = 0 end
        if not victim then addon.stage("blocked") end
        tracker:cast(now, sent, sent and stealthAtSend(), GetNumLootItems() == 0)
        frame:RegisterEvent("CHAT_MSG_MONEY")
        frame:RegisterEvent("LOOT_READY")
        frame:RegisterEvent("LOOT_OPENED")
        frame:RegisterEvent("LOOT_SLOT_CLEARED")
        frame:RegisterEvent("LOOT_CLOSED")
        frame:RegisterEvent("PLAYER_LEAVING_WORLD")
        local nextCheck = now
        frame:SetScript("OnUpdate", function()
            local tick = GetTime()
            if lastPickup and tick > lastPickup.untilTime then lastPickup = nil end
            if offerReview(tick) then return end
            if not tracker:waiting(tick) then stopAttempt() return end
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
        stopAttempt()
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        addon.stage(event == "LOOT_READY" and "ready" or "opened")
        if tracker:windowClosed() then tracker:cancel()
        else matchWindow(now) end
    elseif event == "LOOT_SLOT_CLEARED" then
        if not tracker:clear(now, first) then addon.stage("otherSlot")
        else addon.stage("cleared") end
    elseif event == "CHAT_MSG_MONEY" then
        local amount = parse(first, true)
        addon.stage(amount and "receipt" or "unknown")
        if amount and (tracker:needsWindow() or tracker:windowClosed()) and GetNumLootItems() > 0 then
            if tracker:windowClosed() then tracker:cancel()
            else matchWindow(now) end
        end
        -- Ignore an echo without consuming the new attempt. A later verified
        -- slot or a different receipt can still establish a separate pickup.
        if (tracker:needsWindow() or tracker:windowClosed())
            and addon.repeatedPickup(lastPickup, now, amount, nil) then
            addon.stage("repeatPickup")
        else
            tracker:receipt(now, amount)
        end
    elseif event == "LOOT_CLOSED" then
        addon.stage("closed")
        tracker:close(now)
        -- The closing window can still report its old slot count here.
        tracker:verifyCollection(now)
    else
        tracker:cancel()
    end
    if not tracker:waiting(now) then stopAttempt() end
end

credit = function(amount, fromSlot, fromStealth, fromWallet)
    local db = addon.db.ledger
    if not ready or not db.enabled or amount > 9007199254740991 - db.lifetimeCopper then return end
    -- Manual confirmations have no fromSlot flag and may refer to an older pickup.
    if fromSlot ~= nil then
        local now = GetTime()
        local source
        if not fromStealth and not fromWallet then source = victim end
        if addon.repeatedPickup(lastPickup, now, amount, source) then
            addon.stage("repeatPickup")
            return
        end
        replayUntil = now + 0.5
        lastPickup = {amount=amount, source=victim, untilTime=now + 1.5}
    end
    db.lifetimeCopper = db.lifetimeCopper + amount
    addon.stage(fromWallet and "walletCredit" or fromStealth and "stealthCredit"
        or (fromSlot and "slotCredit" or "credited"))
    local recent = db.recentCopper
    for i = addon.recentLimit, 2, -1 do recent[i] = recent[i-1] end
    recent[1] = amount
    draw()
end

function addon.setLedger(enabled)
    dismissReview()
    lastCast, replayUntil = nil, 0
    lastPickup = nil
    preexistingUntil = 0
    if not frame then
        frame = CreateFrame("Frame")
        createStrip()
        parse = addon.coinParser(GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT, YOU_LOOT_MONEY)
        tracker = addon.newLedger(credit, function()
            addon.stage("skipped")
            skipped = skipped + 1
        end, readMoney)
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
