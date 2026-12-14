local _, addon = ...

-- This clock stays visible when the shared panel is collapsed.
local clock
local states, notices = {}, {}
local elapsed = 0

local function muteReason(settings)
    if settings.combat and InCombatLockdown() then return "in combat" end
    if settings.dead and UnitIsDeadOrGhost("player") then return "dead or ghost" end
    if settings.mounted and IsMounted and IsMounted() then return "mounted" end
    if settings.resting and IsResting and IsResting() then return "resting" end
end

local function disabledReason(slot, weapon)
    local settings = addon.db.reminders
    if not addon.db.poisons.enabled then return "coating panel disabled" end
    if not settings.enabled then return "reminders disabled" end
    if not settings[slot == INVSLOT_MAINHAND and "main" or "off"] then return "hand disabled" end
    if not weapon then return "no eligible weapon" end
end

function addon.remindersAllowed(slot, weapon)
    local reason = disabledReason(slot, weapon)
    if reason then return false, reason, false end
    local ok, muted = pcall(muteReason, addon.db.reminders)
    if not ok then return false, "player state unavailable", true end
    -- Muting suppresses attention-grabbing alerts. Keep timer colors readable.
    return not muted, muted, true
end

local function missingLabel(slot, weapon)
    local state = states[slot]
    if addon.db.reminders.missing and state and state.weapon == weapon and state.bare then
        return state.expired and "Expired" or "Missing"
    end
end

function addon.reminderDisplay(slot, weapon, hand)
    local active, reason, enabled = addon.remindersAllowed(slot, weapon)
    if active and hand.state == "bare" then
        local label = missingLabel(slot, weapon)
        if label then return 2, 2, nil, label end
    end
    local level = enabled and addon.warning(hand) or 0
    return level, active and level or 0, reason
end

local function hide(slot)
    if notices[slot] then notices[slot]:Hide() end
end

function addon.resetReminder(slot)
    states[slot], states[-slot] = nil, nil
    hide(slot)
    hide(-slot)
end

local function notify(slot, item)
    local main = math.abs(slot) == INVSLOT_MAINHAND
    local frame = notices[slot]
    if not frame then
        frame = CreateFrame("Frame", nil, UIParent)
        frame:SetFrameStrata("HIGH")
        frame:SetSize(348, 48)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, (main and 162 or 110) + (slot < 0 and 104 or 0))
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.025, 0.02, 0.92)
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetSize(36, 36)
        frame.icon:SetPoint("LEFT", 6, 0)
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 50, -8)
        title:SetText(main and "RogueLedger - Main hand coating expired" or "RogueLedger - Off hand coating expired")
        frame.nameText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        frame.nameText:SetPoint("BOTTOMLEFT", 50, 8)
        notices[slot] = frame
    end
    frame.icon:SetTexture(C_Item.GetItemIconByID(item) or 134400)
    frame.nameText:SetText(addon.itemName(item))
    frame:Show()
end

local function track(slot, weapon, dt, hand, active)
    local state = states[slot]
    if not active then
        -- Pause an existing banner during a temporary mute. A new coating
        -- applied while muted must still dismiss it.
        if state and state.weapon == weapon and state.visibleTime and hand.state == "bare" then
            hide(slot)
            state.paused = true
            return 0
        end
        states[slot] = nil
        hide(slot)
        return 0
    end
    if not state or state.weapon ~= weapon then
        hide(slot)
        state = {weapon = weapon}
        states[slot] = state
    end
    if hand.state == "poison" or hand.state == "stone" then
        hide(slot)
        state.item, state.pending = hand.item, nil
        state.visibleTime, state.paused = nil, nil
        state.bare, state.expired = nil, nil
        return addon.warning(hand)
    end
    -- Require two bare reads even on login. Only an observed transition
    -- from a known coating can trigger an expiration banner.
    if not state.pending then
        state.pending = true
        return 0
    end
    state.bare = true
    if state.item then
        notify(slot, state.item)
        state.item, state.visibleTime, state.expired = nil, 0, true
    elseif state.visibleTime then
        local limit = addon.db.reminders.bannerSeconds
        if not state.paused then state.visibleTime = state.visibleTime + dt end
        if limit > 0 and state.visibleTime >= limit then
            hide(slot)
            state.visibleTime = nil
        elseif state.paused then
            notices[slot]:Show()
            state.paused = nil
        end
    end
    return 0
end

local bare = {state="bare"}
local function poll(slot, dt)
    local weapon = addon.weaponID(slot)
    local active, _, enabled = addon.remindersAllowed(slot, weapon)
    if not enabled then addon.resetReminder(slot) return 0 end
    local hand = addon.readHand(slot)
    if hand.state ~= "bare" and hand.state ~= "stone" and hand.state ~= "poison" then
        addon.resetReminder(slot)
        return 0
    end
    -- Once both effects are observed, keep independent timers and banners.
    -- Negative keys are internal only and never passed to inventory APIs.
    local extra = states[-slot]
    local prior = states[slot]
    local dual = hand.stone or (extra and extra.weapon == weapon)
        or (prior and prior.weapon == weapon and prior.stacked)
    local level
    if dual then
        local poison = addon.activeCoating(hand, false) or bare
        local stone = addon.activeCoating(hand, true) or bare
        local poisonLevel = track(slot, weapon, dt, poison, active and (not hand.partial or poison ~= bare))
        local stoneLevel = track(-slot, weapon, dt, stone, active and (not hand.partial or stone ~= bare))
        if states[slot] then states[slot].stacked = true end
        level = math.max(poisonLevel, stoneLevel)
    else
        if extra then addon.resetReminder(slot) end
        level = track(slot, weapon, dt, hand, active)
    end
    if active and hand.state == "bare" and missingLabel(slot, weapon) then return 2 end
    return level
end

local function update(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    local main = poll(INVSLOT_MAINHAND, elapsed)
    local off = poll(INVSLOT_OFFHAND, elapsed)
    elapsed = 0
    addon.setReminderBorder(math.max(main, off))
end

function addon.setReminders(enabled)
    if not clock then clock = CreateFrame("Frame", nil, UIParent) end
    local active = enabled and addon.db.reminders.enabled
    clock:SetScript("OnUpdate", active and update or nil)
    elapsed = 0
    if active then
        addon.setReminderBorder(math.max(poll(INVSLOT_MAINHAND, 0), poll(INVSLOT_OFFHAND, 0)))
    else
        addon.resetReminder(INVSLOT_MAINHAND)
        addon.resetReminder(INVSLOT_OFFHAND)
        addon.setReminderBorder(0)
    end
end
