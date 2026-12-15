local _, addon = ...

-- This clock stays visible when the shared panel is collapsed.
local clock, stack
local states, notices = {}, {}
local restored = {}
local elapsed = 0
local foodSeen, foodMissing, foodOutside, foodTime = false, 0, 0, nil
local foodName
local foodIcon = "Interface\\Icons\\INV_Misc_Food_01"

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

local function createStack()
    -- Reserve room above the top row while preserving saved row offsets.
    stack = addon.noticeAnchor("alerts", 380, 352, 0, 188)
    local grip = CreateFrame("Button", nil, stack)
    grip:SetSize(94, 20)
    local bg = grip:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.025, 0.02, 0.85)
    local label = grip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetText("Move frame")
    grip:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    addon.moveNotice(grip, stack, "alerts")
    stack.grip = grip
end

local function setVisible(frame, visible)
    if not frame or frame.active == visible then return end
    frame.active = visible
    if visible then frame:Show() else frame:Hide() end
    local top
    for _, row in pairs(notices) do
        if row.active and (not top or row.offset > top.offset) then top = row end
    end
    local grip = stack.grip
    grip:ClearAllPoints()
    if top then grip:SetPoint("BOTTOM", top, "TOP", 0, 2) end
    grip:SetShown(top ~= nil)
end

local function hide(slot)
    setVisible(notices[slot], false)
end

function addon.resetReminder(slot)
    states[slot], states[-slot] = nil, nil
    hide(slot)
    hide(-slot)
end

local stoneIDs = {}
for _, family in ipairs(addon.stones) do
    for _, id in ipairs(family) do stoneIDs[id] = true end
end
local function dismissed(slot)
    return addon.db.reminders[math.abs(slot) == INVSLOT_MAINHAND and "mainDismissed" or "offDismissed"]
end

local function notice(key, offset, slot, onDismiss)
    local frame = notices[key]
    if not frame then
        if not stack then createStack() end
        frame = CreateFrame("Frame", nil, stack)
        frame.slot = slot
        frame:SetFrameStrata("HIGH")
        frame:SetSize(380, 48)
        frame.offset = offset
        frame:SetPoint("CENTER", stack, "CENTER", 0, frame.offset)
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetSize(26, 26)
        close:SetPoint("TOPRIGHT", -3, 0)
        close:SetScript("OnClick", function()
            onDismiss(frame)
            hide(key)
        end)
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.025, 0.02, 0.92)
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetSize(36, 36)
        frame.icon:SetPoint("LEFT", 6, 0)
        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 50, -8)
        frame.title = title
        frame.nameText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        frame.nameText:SetPoint("BOTTOMLEFT", 50, 8)
        frame.nameText:SetWidth(188)
        frame.nameText:SetJustifyH("LEFT")
        frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        frame.hint:SetPoint("BOTTOMRIGHT", -42, 8)
        notices[key] = frame
    end
    return frame
end

local function notify(slot, item, weapon, restoredItem, suggested)
    local main = math.abs(slot) == INVSLOT_MAINHAND
    local category = stoneIDs[item] and "stone" or "poison"
    if dismissed(slot)[category] == weapon then return false end
    local offset = (main and -26 or -78) + (slot < 0 and 104 or 0)
    local frame = notice(slot, offset, math.abs(slot), function(row)
        dismissed(slot)[row.category] = row.weapon
        if states[slot] then states[slot].visibleTime = nil end
    end)
    local label = main and "Main hand" or "Off hand"
    frame.title:SetText("RogueLedger - " .. label .. (restoredItem and " coating missing" or " coating expired"))
    frame.suggested, frame.category = suggested, category
    frame.icon:SetTexture(C_Item.GetItemIconByID(item) or 134400)
    frame.nameText:SetText(addon.itemName(item))
    frame.item, frame.weapon = item, weapon
    addon.updateReminderAction(frame)
    setVisible(frame, true)
    return true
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
        state.restoredItem, state.suggested = nil, nil
        state.visibleTime, state.paused = nil, nil
        state.bare, state.expired = nil, nil
        return addon.warning(hand)
    end
    -- Require two bare reads before showing a restored or expired coating.
    if not state.pending then
        state.pending = true
        return 0
    end
    state.bare = true
    if state.item then
        local shown = notify(slot, state.item, weapon, state.restoredItem, state.suggested)
        state.item, state.visibleTime, state.expired = nil, shown and 0 or nil, not state.restoredItem
    elseif state.visibleTime then
        local limit = addon.db.reminders.bannerSeconds
        if not state.paused then state.visibleTime = state.visibleTime + dt end
        if limit > 0 and state.visibleTime >= limit then
            hide(slot)
            state.visibleTime = nil
        else
            addon.updateReminderAction(notices[slot])
            if state.paused then
                setVisible(notices[slot], true)
                state.paused = nil
            end
        end
    end
    return 0
end

local bare = {state="bare"}

local function suggestions(kind)
    local poison, stone
    for _, family in ipairs(addon.families) do
        if addon.db.poisons.visible[family.key] then
            local id, _, usable = addon.bestRank(family)
            if usable then poison = id break end
        end
    end
    for _, choice in ipairs(addon.stoneChoices(kind)) do
        if choice.usable then stone = choice.id break end
    end
    return poison, stone
end

local function rememberAndRestore(slot, weapon, kind, hand, active)
    local settings = addon.db.reminders
    local key = slot == INVSLOT_MAINHAND and "mainCoatings" or "offCoatings"
    local saved = settings[key]
    local poison = addon.activeCoating(hand, false)
    local stone = addon.activeCoating(hand, true)
    if poison then dismissed(slot).poison = nil end
    if stone then dismissed(slot).stone = nil end
    if saved and saved.weapon ~= weapon then saved = nil end
    if not restored[slot] and active and not hand.partial then
        local p, s
        if saved then
            p, s = saved.poison, saved.stone
        elseif hand.state == "bare" and settings.missing then
            p, s = suggestions(kind)
            -- Bags may still be loading on the first frame.
            if not p and not s then return end
        end
        restored[slot] = true
        local function seed(index, item)
            states[index] = {weapon=weapon, item=item, restoredItem=true, suggested=not saved}
        end
        if p and not poison then seed(slot, p) end
        if s and not stone then seed((p or poison) and -slot or slot, s) end
        if p and not poison and stone then states[-slot] = {weapon=weapon} end
    end
    if poison or stone then
        if not saved then
            saved = {weapon=weapon}
            settings[key] = saved
        end
        if poison then saved.poison = poison.item end
        if stone then saved.stone = stone.item end
    end
end

local function poll(slot, dt)
    local weapon, kind = addon.weaponID(slot)
    local active, _, enabled = addon.remindersAllowed(slot, weapon)
    if not enabled then addon.resetReminder(slot) return 0 end
    local hand = addon.readHand(slot)
    if hand.state ~= "bare" and hand.state ~= "stone" and hand.state ~= "poison" then
        addon.resetReminder(slot)
        return 0
    end
    -- Let the client populate equipment and bags before choosing a startup item.
    if dt > 0 then rememberAndRestore(slot, weapon, kind, hand, active) end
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

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function readFood()
    if not C_Spell or not C_Spell.GetSpellName or not C_UnitAuras
        or not C_UnitAuras.GetAuraDataBySpellName then return end
    if not foodName then
        local name = C_Spell.GetSpellName(19709)
        if not readable(name) or type(name) ~= "string" or name == "" then return end
        foodName = name
    end
    local aura = C_UnitAuras.GetAuraDataBySpellName("player", foodName, "HELPFUL")
    if not readable(aura) then return end
    if not aura then return false end
    local expiry = aura.expirationTime
    if not readable(expiry) or type(expiry) ~= "number" or expiry <= 0 then return true end
    return true, math.max(0, math.ceil(expiry - GetTime()))
end

local function pollFood(dt, settings)
    local ok, active, seconds = pcall(readFood)
    if not ok or active == nil then
        hide("wellFed")
        addon.setFoodStatus()
        foodMissing = 0
        return 0
    end
    local cityOK, city = pcall(addon.inCapital)
    local muteOK, muted = pcall(muteReason, settings)
    foodOutside = cityOK and city == false and math.min(2, foodOutside + 1) or 0
    local allowed = foodOutside == 2 and muteOK and not muted
    if active then
        foodSeen, foodMissing, foodTime = true, 0, nil
        settings.wellFedDismissed = false
        hide("wellFed")
        local level = 0
        if city == false and seconds then
            level = seconds <= 60 and 2 or (seconds <= 300 and 1 or 0)
        end
        local text = seconds and string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60) or "Active"
        addon.setFoodStatus(foodIcon, text, level)
        return allowed and level or 0
    end

    foodMissing = math.min(2, foodMissing + 1)
    if city == true then foodTime = nil end
    if not allowed or foodMissing < 2 or (not foodSeen and not settings.missing) then
        hide("wellFed")
        addon.setFoodStatus()
        return 0
    end
    addon.setFoodStatus(foodIcon, foodSeen and "Expired" or "Missing", settings.missing and 2 or 0)
    local duration = settings.bannerSeconds
    if settings.wellFedDismissed or (duration > 0 and foodTime and foodTime >= duration) then
        hide("wellFed")
    else
        local row = notice("wellFed", 130, nil, function() settings.wellFedDismissed = true end)
        row.title:SetText("RogueLedger - Well Fed " .. (foodSeen and "expired" or "missing"))
        row.icon:SetTexture(foodIcon)
        if not row.food and not InCombatLockdown() then
            row.food = addon.createFoodButton(row, 36)
            row.food:SetPoint("LEFT", 6, 0)
            row.icon:Hide()
        end
        local blocked = row.food and addon.refreshFoodButton(row.food)
        local item = row.food and row.food.item
        row.nameText:SetText(item and addon.itemName(item) or "Eat food that grants Well Fed")
        if blocked == "Choose food in /rledger options" then blocked = "Choose food" end
        row.hint:SetText(blocked or (item and "|cff80ef9bClick icon to eat|r") or "In combat")
        foodTime = (foodTime or 0) + dt
        setVisible(row, true)
    end
    return settings.missing and 2 or 0
end

local trackWeapons
local function update(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    local level = 0
    if trackWeapons then
        level = math.max(poll(INVSLOT_MAINHAND, elapsed), poll(INVSLOT_OFFHAND, elapsed))
    end
    local settings = addon.db.reminders
    if settings.wellFed then level = math.max(level, pollFood(elapsed, settings)) end
    elapsed = 0
    addon.setReminderBorder(level)
end

function addon.setReminders(enabled)
    if not clock then clock = CreateFrame("Frame", nil, UIParent) end
    local settings = addon.db.reminders
    trackWeapons = enabled and settings.enabled
    local trackFood = settings.enabled and settings.wellFed
    clock:SetScript("OnUpdate", (trackWeapons or trackFood) and update or nil)
    elapsed = 0
    if not trackFood then
        foodSeen, foodMissing, foodOutside, foodTime = false, 0, 0, nil
        hide("wellFed")
        addon.setFoodStatus()
    end
    if trackWeapons then
        addon.setReminderBorder(math.max(poll(INVSLOT_MAINHAND, 0), poll(INVSLOT_OFFHAND, 0)))
    else
        addon.resetReminder(INVSLOT_MAINHAND)
        addon.resetReminder(INVSLOT_OFFHAND)
        addon.setReminderBorder(0)
    end
end
