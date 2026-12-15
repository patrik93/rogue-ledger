local _, addon = ...
local panel
local labels = {bare = "Uncoated", other = "Other effect", unknown = "Unavailable", empty = "No weapon"}
local colors = {[0] = {0.91, 0.83, 0.65}, {1, 0.65, 0.12}, {1, 0.26, 0.20}}

function addon.hideTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function handTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label)
    GameTooltip:AddLine(self.hand.item and addon.itemName(self.hand.item) or labels[self.hand.state])
    if self.hand.charges then GameTooltip:AddLine("Charges: " .. self.hand.charges) end
    if self.hand.stone then GameTooltip:AddLine(addon.itemName(self.hand.stone.item), 0.35, 0.96, 0.53) end
    if self.muted then GameTooltip:AddLine("Alerts muted - " .. self.muted, 1, 0.75, 0.35) end
    if self.hand.state == "other" then GameTooltip:AddLine("Unrecognized effect. No expiration alert.") end
    GameTooltip:AddLine("Use /rledger options to choose poisons and stones.")
    GameTooltip:AddLine("Shift-drag this header to move the panel.")
    GameTooltip:AddLine("Right-click to minimize to the minimap.")
    GameTooltip:Show()
end

local function row(label, slot, offset)
    local cell = CreateFrame("Frame", nil, panel)
    cell.label, cell.slot = label, slot
    -- Keep the action buttons' original 6-unit inset below a 20-unit header.
    cell:SetSize(176, 42)
    cell:SetPoint("TOPLEFT", 0, -offset - 14)
    cell.buttons = {}
    for i, family in ipairs(addon.families) do
        cell.buttons[i] = addon.createPoisonButton(cell, family, i)
    end
    local handle = CreateFrame("Frame", nil, cell)
    handle:SetSize(176, 19)
    handle:SetPoint("TOPLEFT", 0, 14)
    handle:EnableMouse(true)
    handle.label = label
    handle:SetScript("OnEnter", handTip)
    handle:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then addon.setMinimapMode(true) end
    end)
    handle:SetScript("OnLeave", addon.hideTooltip)
    handle:SetScript("OnHide", addon.hideTooltip)
    addon.drag(handle)
    cell.handle = handle
    cell.highlight = handle:CreateTexture(nil, "BACKGROUND")
    cell.highlight:SetAllPoints()
    local title = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 6, 0)
    title:SetText(label)
    cell.timer = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cell.timer:SetPoint("RIGHT", -6, 0)
    cell.stoneTimer = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cell.stoneTimer:SetPoint("RIGHT", -6, 0)
    return cell
end

local function position(button, x)
    if button.offset == x then return end
    button.offset = x
    if x then
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", x, -6)
    end
    button:SetShown(x ~= false)
end

local function prepareRow(cell)
    local weaponID, kind = addon.weaponID(cell.slot)
    cell.weapon = weaponID
    cell.handle.hand = addon.readHand(cell.slot)
    if addon.db.stones.enabled and not cell.stones and not InCombatLockdown() then
        cell.stones = {}
        for i, family in ipairs(addon.stones) do
            local b = addon.createPoisonButton(cell, family, i)
            b:SetShown(false)
            cell.stones[family] = b
        end
    end
    cell.choices = cell.stones and addon.stoneChoices(kind) or {}
    return #cell.choices
end

local function paintTimer(text, effect, level, alert, status, withIcon)
    local color = colors[level]
    local seconds = effect.seconds
    local timer = seconds and string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60) or "--:--"
    local prefix = ""
    if withIcon then
        prefix = "|T" .. (C_Item.GetItemIconByID(effect.item) or 134400) .. ":14:14|t "
    end
    text:SetText(status or (prefix .. (alert == 2 and "! " or "") .. timer))
    text:SetTextColor(color[1], color[2], color[3])
end

local function render(cell, ranks, count, width, left)
    local hand = cell.handle.hand
    local level, alert, muted, status = addon.reminderDisplay(cell.slot, cell.weapon, hand)
    cell.handle.muted = muted
    local dual = hand.stone ~= nil
    if cell.dual ~= dual then
        cell.dual = dual
        cell.timer:ClearAllPoints()
        cell.timer:SetPoint("RIGHT", dual and -80 or -6, 0)
        cell.stoneTimer:SetShown(dual)
    end
    paintTimer(cell.timer, hand, level, alert, status, dual or hand.state == "stone")
    if dual then
        local stoneLevel, stoneAlert = addon.reminderDisplay(cell.slot, cell.weapon, hand.stone)
        paintTimer(cell.stoneTimer, hand.stone, stoneLevel, stoneAlert, nil, true)
        alert = math.max(alert, stoneAlert)
    end
    if alert == 2 then cell.highlight:SetColorTexture(0.7, 0.025, 0.01, 0.55)
    elseif alert == 1 then cell.highlight:SetColorTexture(0.65, 0.32, 0.01, 0.38) end
    cell.highlight:SetShown(alert > 0)
    local empty = count + #cell.choices == 0
    if cell.width ~= width or cell.empty ~= empty then
        cell.width, cell.empty = width, empty
        cell:SetWidth(width)
        cell.handle:SetWidth(width)
        cell.handle:ClearAllPoints()
        cell.handle:SetPoint("TOPLEFT", 0, empty and -4 or 14)
    end
    local x = left
    for i, button in ipairs(cell.buttons) do
        position(button, ranks[i] and x or false)
        if ranks[i] then
            addon.paintPoison(button, hand, cell.weapon, ranks[i])
            x = x + 34
        end
    end
    if cell.stones then
        if count > 0 then x = x + 8 end
        local selected = {}
        for _, choice in ipairs(cell.choices) do
            local button = cell.stones[choice.family]
            selected[button] = true
            position(button, x)
            choice.icon = C_Item.GetItemIconByID(choice.id) or 134400
            addon.paintPoison(button, hand, cell.weapon, choice)
            x = x + 34
        end
        for _, button in pairs(cell.stones) do
            if not selected[button] then position(button, false) end
        end
    end
    if GameTooltip:IsOwned(cell.handle) then handTip(cell.handle) end
end

local function refresh()
    if not panel or not panel.main or not addon.db.poisons.enabled then return end
    local ranks, count = {}, 0
    for i, family in ipairs(addon.families) do
        if addon.db.poisons.visible[family.key] then
            local id, stock, usable = addon.bestRank(family)
            ranks[i] = {id = id, count = stock, usable = usable, icon = C_Item.GetItemIconByID(id) or 134400}
            count = count + 1
        end
    end
    local stones = math.max(prepareRow(panel.main), prepareRow(panel.off))
    local gap = count > 0 and stones > 0 and 8 or 0
    local span = (count + stones) * 34 + gap
    local main, off = panel.main.handle.hand, panel.off.handle.hand
    local dual = main.stone or off.stone
    local singleStone = main.state == "stone" or off.state == "stone"
    local width = math.max(dual and 226 or (singleStone and 154 or 132), span + 6)
    local left = (width - span + 4) / 2
    render(panel.main, ranks, count, width, left)
    render(panel.off, ranks, count, width, left)
    if panel.width ~= width then
        panel.width = width
        panel:SetWidth(width)
        addon.sectionWidth("poisons", width)
    end
    panel.elapsed = 0
end

local function enable()
    if not panel.main then
        panel.main = row("Main hand", INVSLOT_MAINHAND, 0)
        panel.off = row("Off hand", INVSLOT_OFFHAND, 56)
    end
    panel:RegisterEvent("BAG_UPDATE_DELAYED")
    panel:RegisterEvent("PLAYER_REGEN_DISABLED")
    panel:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    refresh()
    panel:Show()
end

function addon.setPoisonDisplay(enabled)
    addon.setReminders(enabled)
    if not panel and not enabled then return end
    if not panel then
        panel = CreateFrame("Frame", nil, addon.sharedPanel())
        panel:SetSize(176, 112)
        panel:SetPoint("LEFT")
        panel:SetScript("OnShow", function(self)
            if self.main then refresh() end
        end)
        panel:SetScript("OnUpdate", function(self, dt)
            self.elapsed = self.elapsed + dt
            if self.elapsed >= 1 then refresh() end
        end)
        panel:SetScript("OnEvent", function(_, event, slot)
            if event == "PLAYER_EQUIPMENT_CHANGED" and (slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND) then
                addon.resetReminder(slot)
            end
            if event == "PLAYER_REGEN_ENABLED" and not panel.main then enable()
            elseif event ~= "PLAYER_EQUIPMENT_CHANGED" or slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
                refresh()
            end
        end)
    end
    if not enabled then
        panel:UnregisterEvent("PLAYER_REGEN_ENABLED")
        panel:UnregisterEvent("PLAYER_REGEN_DISABLED")
        panel:UnregisterEvent("BAG_UPDATE_DELAYED")
        panel:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        panel:Hide()
        panel.width = nil
        addon.sectionWidth("poisons", 0)
        return
    end
    panel:RegisterEvent("PLAYER_REGEN_ENABLED")
    if InCombatLockdown() and not panel.main then panel:Hide() return end
    enable()
end

local options

local function buildOptions()
    local window = CreateFrame("Frame", nil, UIParent)
    window:SetSize(648, 452)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    window:SetFrameStrata("LOW")
    window:SetFrameLevel(window:GetFrameLevel() + 10)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local bg = window:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.035, 0.035, 0.05, 0.65)
    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("RogueLedger")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function() window:Hide() end)
    local divider = window:CreateTexture(nil, "ARTWORK")
    divider:SetSize(1, 352)
    divider:SetPoint("TOPLEFT", 324, -43)
    divider:SetColorTexture(0.91, 0.83, 0.65, 0.24)
    local subtitle = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    subtitle:SetPoint("TOPLEFT", 16, -43)
    subtitle:SetText("Visible poisons for both hands")

    local checks = {}
    local foodChoice
    local visible = addon.db.poisons.visible
    local function sync()
        for key, check in pairs(checks) do check:SetChecked(visible[key]) end
        if foodChoice then addon.refreshFoodButton(foodChoice) end
        if addon.syncDisplayOptions then addon.syncDisplayOptions() end
    end
    for i, family in ipairs(addon.families) do
        local check = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
        check:SetSize(28, 28)
        check:SetPoint("TOPLEFT", 14, -67 - (i-1)*36)
        check:SetHitRectInsets(0, -246, 0, 0)
        check.familyKey = family.key
        checks[family.key] = check
        local icon = check:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("LEFT", check, "RIGHT", 6, 0)
        icon:SetTexture(C_Item.GetItemIconByID(family[#family]) or 134400)
        local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", icon, "RIGHT", 10, 0)
        label:SetText(family.key .. " Poison")
        check:SetScript("OnClick", function(self)
            visible[self.familyKey] = not not self:GetChecked()
            refresh()
        end)
    end
    local note = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    note:SetPoint("TOPLEFT", 16, -249)
    note:SetText("Hidden poisons still show on the timers.")
    local heading = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 16, -278)
    heading:SetText("Weapon stones")
    for i, item in ipairs({12404, 12643}) do
        local art = window:CreateTexture(nil, "ARTWORK")
        art:SetSize(20, 20)
        art:SetPoint("TOPLEFT", 288 - (2-i)*24, -274)
        art:SetTexture(C_Item.GetItemIconByID(item) or 134400)
    end
    local function toggle(settings, key, text, y, x, width, onChange)
        local box = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
        box:SetSize(28, 28)
        box:SetPoint("TOPLEFT", x or 14, y)
        box:SetHitRectInsets(0, -(width or 258), 0, 0)
        box:SetChecked(settings[key])
        local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", box, "RIGHT", 6, 0)
        label:SetText(text)
        box:SetScript("OnClick", function(self)
            local checked = not not self:GetChecked()
            if onChange then onChange(checked) return end
            settings[key] = checked
            if settings == addon.db.reminders then addon.setReminders(addon.db.poisons.enabled) end
            refresh()
        end)
        return box
    end
    toggle(addon.db.stones, "enabled", "Show sharpening stones and weightstones", -297)
    toggle(addon.db.stones, "strongest", "Only show the strongest usable stone", -329)
    local hint = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 16, -366)
    hint:SetText("Strongest prefers flat damage over critical chance.\nTurn it off to choose from all carried tiers.")
    hint:SetJustifyH("LEFT")
    local reminders = addon.db.reminders
    local headingAlerts = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    headingAlerts:SetPoint("TOPLEFT", 340, -43)
    headingAlerts:SetText("Coating and Well Fed reminders")
    toggle(reminders, "enabled", "Visual warnings and expiration alerts", -64, 338)
    toggle(reminders, "main", "Main hand", -92, 338, 116)
    toggle(reminders, "off", "Off hand", -92, 490, 116)
    local mute = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mute:SetPoint("TOPLEFT", 340, -150)
    mute:SetText("Mute alerts while (timer colors stay visible)")
    toggle(reminders, "dead", "Dead or ghost", -166, 338, 116)
    toggle(reminders, "mounted", "Mounted", -166, 490, 116)
    toggle(reminders, "resting", "Resting", -194, 338, 116)
    toggle(reminders, "combat", "In combat", -194, 490, 116)
    toggle(reminders, "missing", "Highlight missing or expired effects", -222, 338)
    local duration = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    duration:SetPoint("TOPLEFT", 340, -254)
    local choices = {}
    local function selectDuration(seconds)
        reminders.bannerSeconds = seconds
        duration:SetText("Expiration banner duration  |cffffffff" ..
            (seconds == 0 and "Until reapply" or seconds .. "s") .. "|r")
        for value, button in pairs(choices) do
            button:SetEnabled(value ~= seconds)
        end
    end
    for i, seconds in ipairs(addon.bannerDurations) do
        local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        button:SetSize(seconds == 0 and 100 or 44, 25)
        button:SetPoint("TOPLEFT", 340 + (i-1)*48, -271)
        button:SetText(seconds == 0 and "Until reapply" or seconds .. "s")
        button:SetScript("OnClick", function() selectDuration(seconds) end)
        choices[seconds] = button
    end
    selectDuration(reminders.bannerSeconds)
    local display = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    display:SetPoint("TOPLEFT", 340, -316)
    display:SetText("Panel visibility")
    local iconBox = toggle(addon.db, "minimap", "Show minimap icon", -335, 338, nil, function(checked)
        addon.setMinimapMode(checked, true)
    end)
    local startupBox = toggle(addon.db, "showOnLogin", "Show panel on login and reload", -363, 338, nil, function(checked)
        addon.db.showOnLogin = checked
        if not checked and not addon.db.minimap then addon.setMinimapMode(true, true) end
    end)
    toggle(reminders, "wellFed", "Well Fed (muted in cities)", -119, 338, 172)
    foodChoice = addon.createFoodButton(window, 23, true)
    foodChoice:SetPoint("TOPLEFT", 600, -121)
    local foodLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    foodLabel:SetPoint("RIGHT", foodChoice, "LEFT", -5, 0)
    foodLabel:SetText("Food")
    function addon.syncDisplayOptions()
        iconBox:SetChecked(addon.db.minimap)
        startupBox:SetChecked(addon.db.showOnLogin)
    end
    local displayHint = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    displayHint:SetPoint("TOPLEFT", 340, -398)
    displayHint:SetText("Starting hidden keeps the minimap icon available.")
    local all = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    all:SetSize(112, 25)
    all:SetPoint("BOTTOMLEFT", 14, 14)
    all:SetText("All poisons")
    all:SetScript("OnClick", function()
        for key in pairs(checks) do visible[key] = true end
        sync()
        refresh()
    end)
    local restock = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    restock:SetSize(172, 25)
    restock:SetPoint("BOTTOMLEFT", 136, 14)
    restock:SetText("Restock reminders")
    restock:SetScript("OnClick", function() addon.openRestockOptions(window) end)
    local done = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    done:SetSize(96, 25)
    done:SetPoint("BOTTOMRIGHT", -14, 14)
    done:SetText("Done")
    done:SetScript("OnClick", function() window:Hide() end)
    window:SetScript("OnShow", sync)
    sync()
    return window
end

function addon.toggleOptions()
    if not options then options = buildOptions()
    else options:SetShown(not options:IsShown()) end
end
