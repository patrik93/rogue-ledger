local _, addon = ...

local kinds = {[0]="sharp", [7]="sharp", [15]="sharp", [4]="blunt", [13]="blunt"}
local function weaponKind(class, subclass, subtype)
    if class ~= nil and class ~= 2 then return end
    if subclass ~= nil then return kinds[subclass] end
    if not subtype or subtype == "" or not C_Item.GetItemSubClassInfo then return end
    for code, kind in pairs(kinds) do
        if subtype == C_Item.GetItemSubClassInfo(2, code) then return kind end
    end
end

local function weapon(slot)
    if slot ~= INVSLOT_MAINHAND and slot ~= INVSLOT_OFFHAND then return nil end
    local id = GetInventoryItemID("player", slot)
    if not id then return nil end
    local _, _, subtype, equip, _, class, subclass = C_Item.GetItemInfoInstant(id)
    if equip == "INVTYPE_WEAPON" or
        (slot == INVSLOT_MAINHAND and equip == "INVTYPE_WEAPONMAINHAND") or
        (slot == INVSLOT_OFFHAND and equip == "INVTYPE_WEAPONOFFHAND") then
        -- WoW item class 2, one-handed axe/sword/dagger or mace/fist.
        local ok, kind = pcall(weaponKind, class, subclass, subtype)
        if ok then return id, kind end
        return id
    end
end

function addon.weaponID(slot)
    local ok, id, kind = pcall(weapon, slot)
    if ok and (not issecretvalue or not issecretvalue(id)) then return id, kind end
end

local function known(hand)
    return hand.state == "bare" or hand.state == "poison" or hand.state == "stone"
end

local function reason(button, hand, usable)
    if InCombatLockdown() then return "Unavailable in combat" end
    if not button.weapon then return "No eligible weapon" end
    if not known(hand) then return "Unverified temporary effect" end
    if button.count == 0 then return "Out of stock" end
    if not usable then
        return button.family.stone and "WoW did not confirm this stone is usable" or "No usable rank"
    end
end

local function clear(button)
    button:SetAttribute("type", nil)
    button:SetAttribute("item", nil)
end

local function beginClick(button)
    -- This unprotected Blizzard action template runs only outside combat.
    -- The weapon slot is fixed at creation. Never target a bag or cursor slot.
    clear(button)
    if not addon.db.poisons.enabled or InCombatLockdown()
        or IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() then return end
    if SpellIsTargeting and SpellIsTargeting() then return end
    return true
end

local function arm(button, id)
    button:SetAttribute("item", "item:" .. id)
    button:SetAttribute("type", "item")
end

local function prepare(button)
    if not beginClick(button) or button.blocked then return end
    local hand = addon.readHand(button.slot)
    local id, usable
    if button.family.stone then
        local _, kind = addon.weaponID(button.slot)
        for _, choice in ipairs(addon.stoneChoices(kind)) do
            if choice.family == button.family then
                id, usable = choice.id, choice.usable
                break
            end
        end
    else
        local item, _, canUse = addon.bestRank(button.family)
        id, usable = item, canUse
    end
    local effect = addon.activeCoating(hand, button.family.stone)
    if not usable or id ~= button.item or not button.weapon
        or addon.weaponID(button.slot) ~= button.weapon
        or hand.state ~= button.state or (effect and effect.item) ~= button.coating
        or not known(hand) then return end
    arm(button, id)
end

local function tooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(addon.itemName(self.item))
    if self.family.stone then
        GameTooltip:AddLine(self.family.stone == "either" and "+2% critical chance" or
            self.family.bonus .. " weapon damage")
    end
    GameTooltip:AddLine(self.label .. "  •  In bags at this rank: " .. self.count)
    if self.active then
        local time = self.active.seconds
        local suffix = time and string.format(" (%02d:%02d)", math.floor(time / 60), time % 60) or ""
        GameTooltip:AddLine("Active on " .. self.label .. suffix, 0.35, 0.96, 0.53)
    end
    if self.blocked then
        GameTooltip:AddLine(self.blocked, 1, 0.55, 0.35)
    else
        if self.coating then GameTooltip:AddLine("Replaces " .. addon.itemName(self.coating)) end
        GameTooltip:AddLine("Click to apply to " .. self.label, 0.45, 1, 0.55)
    end
    GameTooltip:Show()
end

local function actionButton(parent, slot, beforeClick)
    local b = CreateFrame("Button", nil, parent, "InsecureActionButtonTemplate")
    b.slot = slot
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    if b.slot then b:SetAttribute("target-slot", b.slot) end
    b:SetScript("PreClick", beforeClick)
    b:SetScript("PostClick", clear)
    return b
end

local foodIcon = "Interface\\Icons\\INV_Misc_Food_01"
local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function foodID(id)
    if not readable(id) or type(id) ~= "number" or id < 1
        or id > 4294967295 or id ~= math.floor(id) then return end
    local ok, _, _, _, _, _, class, subclass = pcall(C_Item.GetItemInfoInstant, id)
    -- Consumable / Food & Drink. The player chooses a Well Fed recipe.
    if ok and readable(class) and readable(subclass) and class == 0 and subclass == 5 then return id end
end

local function foodBlocked(id)
    if not id then return "Choose food in /rledger options" end
    if InCombatLockdown() then return "Unavailable in combat" end
    if UnitIsDeadOrGhost("player") then return "Unavailable while dead" end
    local count = addon.stock(id)
    if count == 0 then return "Out of stock" end
    local ok, usable = pcall(C_Item.IsUsableItem, id)
    if not count or not ok or not readable(usable) or usable ~= true then return "Food unavailable" end
end

local function foodTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    local id = button.item
    GameTooltip:SetText(id and addon.itemName(id) or "Well Fed food")
    if button.selectOnly then
        GameTooltip:AddLine("Drag food that grants Well Fed here from your bags.")
        if id then GameTooltip:AddLine("Right-click to clear your choice.") end
    else
        local blocked = foodBlocked(id)
        GameTooltip:AddLine(blocked or "Click to eat outside combat.")
        if id then GameTooltip:AddLine("Change food in /rledger options.") end
    end
    GameTooltip:Show()
end

local function refreshFoodButton(button)
    button.item = foodID(addon.db.reminders.wellFedFood)
    button.icon:SetTexture(button.item and C_Item.GetItemIconByID(button.item) or foodIcon)
    if GameTooltip:IsOwned(button) then foodTooltip(button) end
end

local function selectFood(button)
    if InCombatLockdown() or not CursorHasItem or not CursorHasItem()
        or not GetCursorInfo or not ClearCursor then return end
    local kind, id = GetCursorInfo()
    if not readable(kind) or kind ~= "item" then return end
    id = foodID(id)
    local count = id and addon.stock(id)
    if not count or count < 1 then return end
    ClearCursor()
    addon.db.reminders.wellFedFood = id
    refreshFoodButton(button)
end

local function eat(button)
    clear(button)
    local settings = addon.db.reminders
    if not settings.enabled or not settings.wellFed or InCombatLockdown()
        or IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown()
        or (SpellIsTargeting and SpellIsTargeting()) or (CursorHasItem and CursorHasItem()) then return end
    local id = foodID(settings.wellFedFood)
    if id and id == button.item and not foodBlocked(id) then arm(button, id) end
end

function addon.createFoodButton(parent, size, selectOnly)
    local button
    if selectOnly then
        button = CreateFrame("Button", nil, parent)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnReceiveDrag", selectFood)
        button:SetScript("OnClick", function(self, mouse)
            if mouse == "LeftButton" then selectFood(self)
            elseif mouse == "RightButton" and not InCombatLockdown() then
                addon.db.reminders.wellFedFood = nil
                refreshFoodButton(self)
            end
        end)
    else
        button = actionButton(parent, nil, eat)
    end
    button.selectOnly = selectOnly
    button:SetSize(size, size)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button:SetScript("OnEnter", foodTooltip)
    button:SetScript("OnLeave", addon.hideTooltip)
    button:SetScript("OnHide", addon.hideTooltip)
    refreshFoodButton(button)
    return button
end

function addon.refreshFoodButton(button)
    refreshFoodButton(button)
    if button.selectOnly then return end
    local blocked = foodBlocked(button.item)
    button.icon:SetDesaturated(blocked ~= nil)
    return blocked
end

-- A reminder identifies one expired rank, independent of panel filters.
-- The two Elemental Stone items share one effect and tier.
local expiredRanks = {}
for _, family in ipairs(addon.families) do
    for _, id in ipairs(family) do expiredRanks[id] = {id} end
end
for _, family in ipairs(addon.stones) do
    for _, id in ipairs(family) do expiredRanks[id] = family end
end

local function reminderItem(notice)
    local weapon, kind = addon.weaponID(notice.slot)
    if not weapon or weapon ~= notice.weapon then return nil, "Weapon changed" end
    if not addon.remindersAllowed(notice.slot, weapon) then return nil, "Muted" end
    local rank = expiredRanks[notice.item]
    if not rank then return nil, "Unknown coating" end
    if rank.stone and (not kind or (rank.stone ~= "either" and rank.stone ~= kind)) then
        return nil, "Incompatible"
    end
    local hand = addon.readHand(notice.slot)
    if not known(hand) or hand.partial then return nil, "Unverified" end
    if addon.activeCoating(hand, rank.stone) then return nil, "Already coated" end
    local id, count, usable = addon.bestRank(rank)
    if count == 0 then return nil, "Out of stock" end
    if not usable then return nil, "Unavailable" end
    return id
end

local function reapply(button)
    if not beginClick(button) or not button:IsVisible() then return end
    local id = reminderItem(button.notice)
    if id and id == button.item then arm(button, id) end
end

function addon.updateReminderAction(notice)
    local button = notice.action
    local id, blocked
    if InCombatLockdown() then
        blocked = "In combat"
    else
        id, blocked = reminderItem(notice)
    end
    if id and not button then
        button = actionButton(notice, notice.slot, reapply)
        button.notice = notice
        -- Keep the close button outside the application area.
        button:SetPoint("TOPLEFT", notice, "TOPLEFT")
        button:SetPoint("BOTTOMRIGHT", notice, "BOTTOMRIGHT", -32, 0)
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        notice.action = button
    end
    if button then
        button.item = id
        button:SetShown(id ~= nil)
    end
    notice.hint:SetText(blocked or (notice.suggested and "|cff80ef9bApply|r" or "|cff80ef9bReapply|r"))
end

function addon.createPoisonButton(parent, family, i)
    local b = actionButton(parent, parent.slot, prepare)
    b.label, b.family = parent.label, family
    b:SetSize(30, 30)
    b:SetPoint("TOPLEFT", 5 + (i-1)*34, -6)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", addon.hideTooltip)
    b:SetScript("OnHide", addon.hideTooltip)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetSize(32, 32)
    b.edge:SetPoint("CENTER")
    b.edge:SetColorTexture(0.35, 0.96, 0.53, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.countText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.countText:SetPoint("BOTTOMRIGHT", -1, 1)
    if family.stone then
        local bonus = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        bonus:SetPoint("TOPLEFT", 1, -1)
        bonus:SetText(family.bonus)
    end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    return b
end

function addon.paintPoison(button, hand, weaponID, rank)
    button.item, button.count = rank.id, rank.count
    local effect = addon.activeCoating(hand, button.family.stone)
    button.weapon, button.coating, button.state = weaponID, effect and effect.item, hand.state
    button.blocked = reason(button, hand, rank.usable)
    button.icon:SetTexture(rank.icon)
    button.icon:SetDesaturated(button.blocked ~= nil)
    button.icon:SetAlpha(button.blocked and 0.45 or 1)
    button.countText:SetText(rank.count)
    button.active = nil
    for _, item in ipairs(button.family) do
        if item == button.coating then button.active = effect break end
    end
    button.edge:SetShown(button.active ~= nil)
    if GameTooltip:IsOwned(button) then tooltip(button) end
end
