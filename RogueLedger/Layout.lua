local _, addon = ...
local panel, divider
local poisonWidth, moneyWidth = 0, 0
local launcher
local expanded = false
local foodStatus

local coatingLevel, supplyLevel = 0, 0
function addon.setReminderBorder(level)
    coatingLevel = level
    level = math.max(level, supplyLevel)
    if not launcher or launcher.warning == level then return end
    launcher.warning = level
    if level == 2 then launcher.border:SetVertexColor(1, 0.15, 0.12)
    elseif level == 1 then launcher.border:SetVertexColor(1, 0.72, 0.1)
    else launcher.border:SetVertexColor(1, 1, 1) end
end

function addon.setSupplyBorder(level)
    supplyLevel = level
    addon.setReminderBorder(coatingLevel)
end

local function syncVisibility()
    if not panel then return end
    local visible = not addon.db.minimap or expanded
    panel:SetShown(visible and poisonWidth + moneyWidth > 0)
end
local function place()
    local pos = addon.db.positions.poisons or {x = 0, y = -164}
    panel:ClearAllPoints()
    -- Keep the old 176-unit poison area stationary as the coin count grows.
    panel:SetPoint("LEFT", UIParent, "CENTER", pos.x - 88, pos.y)
end

function addon.sharedPanel()
    if panel then return panel end
    panel = CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("LOW")
    panel:SetSize(176, 112)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.03, 0.045, 0.65)
    divider = panel:CreateTexture(nil, "BORDER")
    divider:SetSize(1, 100)
    divider:SetPoint("LEFT", 176, 0)
    divider:SetColorTexture(0.91, 0.83, 0.65, 0.28)
    divider:Hide()
    place()
    return panel
end

function addon.setFoodStatus(icon, text, level)
    if not text then
        if foodStatus then foodStatus:Hide() end
        return
    end
    if not foodStatus then
        local parent = addon.sharedPanel()
        foodStatus = CreateFrame("Frame", nil, parent)
        foodStatus:SetPoint("BOTTOMLEFT", parent, "TOPLEFT")
        foodStatus:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT")
        foodStatus:SetHeight(22)
        local bg = foodStatus:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.03, 0.03, 0.045, 0.65)
        foodStatus.text = foodStatus:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        foodStatus.text:SetPoint("CENTER")
    end
    if not foodStatus.food and not InCombatLockdown() then
        foodStatus.food = addon.createFoodButton(foodStatus, 18)
        foodStatus.food:SetPoint("LEFT", 6, 0)
    end
    if foodStatus.food then addon.refreshFoodButton(foodStatus.food) end
    local prefix = foodStatus.food and "" or ("|T" .. icon .. ":14:14|t  ")
    foodStatus.text:SetText(prefix .. "Well Fed  " .. text)
    if level == 2 then foodStatus.text:SetTextColor(1, 0.26, 0.20)
    elseif level == 1 then foodStatus.text:SetTextColor(1, 0.65, 0.12)
    else foodStatus.text:SetTextColor(0.91, 0.83, 0.65) end
    foodStatus:Show()
end

function addon.sectionWidth(section, width)
    if section == "poisons" then poisonWidth = width else moneyWidth = width end
    panel:SetWidth(math.max(1, poisonWidth + moneyWidth))
    divider:ClearAllPoints()
    divider:SetPoint("LEFT", poisonWidth, 0)
    divider:SetShown(poisonWidth > 0 and moneyWidth > 0)
    syncVisibility()
end

local function placeLauncher(step)
    local angle = math.rad((step or addon.db.minimapStep) * 30)
    launcher:ClearAllPoints()
    launcher:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * Minimap:GetWidth() / 2,
        math.sin(angle) * Minimap:GetHeight() / 2)
end

local function finishDrag(self)
    self:SetScript("OnUpdate", nil)
    self.dragging = nil
    if self.step then
        addon.db.minimapStep = self.step
        self.step = nil
    end
end

local function followRim(self)
    if not self.dragging then return end
    if addon.db.locked or InCombatLockdown() then finishDrag(self) return end
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local w, h = Minimap:GetWidth(), Minimap:GetHeight()
    if not cx or not cy or scale <= 0 or w <= 0 or h <= 0 then return end
    -- Convert the active drag into an angle. Never retain cursor coordinates.
    local x, y = GetCursorPosition()
    local dx, dy = (x / scale - cx) / w, (y / scale - cy) / h
    if dx * dx + dy * dy < 0.0004 then return end
    self.step = (math.deg(math.atan2(dy, dx)) / 30) % 12
    placeLauncher(self.step)
end

local function launcherTip(self)
    if self.dragging then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("RogueLedger")
    if addon.supplyTip then addon.supplyTip(GameTooltip) end
    GameTooltip:AddLine(expanded and "Left-click to hide the panel" or "Left-click to open the panel")
    GameTooltip:AddLine("Right-click for options")
    GameTooltip:AddLine("Shift-right-click to keep the panel visible")
    GameTooltip:AddLine(addon.db.locked and "Use /rledger lock to unlock movement" or "Left-drag around the minimap")
    GameTooltip:Show()
end

local function createLauncher()
    local button = CreateFrame("Button", nil, Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnMouseDown", function(self) self.wasDragged = nil end)
    button:SetScript("OnDragStart", function(self)
        self.wasDragged = true
        if addon.db.locked or InCombatLockdown() then return end
        addon.hideTooltip(self)
        self.dragging = true
        self:SetScript("OnUpdate", followRim)
        followRim(self)
    end)
    button:SetScript("OnDragStop", function(self)
        followRim(self)
        finishDrag(self)
    end)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER")
    icon:SetTexture(C_Item.GetItemIconByID(6947) or 134400)
    local border = button:CreateTexture(nil, "OVERLAY")
    button.border = border
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:SetScript("OnEnter", launcherTip)
    button:SetScript("OnLeave", addon.hideTooltip)
    button:SetScript("OnHide", function(self)
        finishDrag(self)
        addon.hideTooltip(self)
    end)
    button:SetScript("OnClick", function(self, click)
        if self.wasDragged then return end
        if click == "RightButton" then
            addon.hideTooltip(self)
            if IsShiftKeyDown() then addon.setMinimapMode(false)
            else addon.toggleOptions() end
            return
        end
        if poisonWidth + moneyWidth == 0 then
            print("No visible sections. Use /rledger poisons or enable the money display.")
        else
            expanded = not expanded
            syncVisibility()
        end
        if GameTooltip:IsOwned(self) then launcherTip(self) end
    end)
    return button
end

function addon.setMinimapMode(enabled, openPanel)
    if enabled and not Minimap then
        print("Minimap unavailable. Keeping the panel visible.")
        enabled = false
    end
    if enabled then
        if not launcher then launcher = createLauncher() end
        placeLauncher()
        launcher:Show()
        addon.setReminderBorder(coatingLevel)
    elseif launcher then
        launcher:Hide()
    end
    addon.db.minimap = enabled
    if not enabled then addon.db.showOnLogin = true end
    expanded = enabled and openPanel == true
    syncVisibility()
    if addon.syncDisplayOptions then addon.syncDisplayOptions() end
end

function addon.drag(handle)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function(self)
        if addon.db.locked or InCombatLockdown() or not IsShiftKeyDown() then return end
        self.moving = true
        panel:StartMoving()
    end)
    handle:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        panel:StopMovingOrSizing()
        local x, y = panel:GetCenter()
        local cx, cy = UIParent:GetCenter()
        if x and cx then
            addon.db.positions.poisons = { x = panel:GetLeft() + 88 - cx, y = y - cy }
            place()
        end
    end)
end

local anchors = {}
function addon.noticeAnchor(key, width, height, x, y)
    local anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(width, height)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:SetFrameStrata("LOW")
    local function placeAnchor()
        local p = addon.db.positions[key]
        anchor:ClearAllPoints()
        anchor:SetPoint("CENTER", UIParent, "CENTER", p and p.x or x, p and p.y or y)
    end
    anchors[key] = placeAnchor
    placeAnchor()
    return anchor
end

function addon.moveNotice(handle, anchor, key)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function(self)
        if addon.db.locked or InCombatLockdown() then return end
        self.moving = true
        anchor:StartMoving()
    end)
    local function stop(self)
        if not self.moving then return end
        self.moving = nil
        anchor:StopMovingOrSizing()
        local x,y = anchor:GetCenter()
        local cx,cy = UIParent:GetCenter()
        if x and y and cx and cy then addon.db.positions[key] = {x=x-cx, y=y-cy} end
        anchors[key]()
    end
    handle:SetScript("OnDragStop", stop)
    handle:SetScript("OnHide", stop)
end

function addon.center()
    addon.db.positions = {}
    if panel then place() end
    for _, reset in pairs(anchors) do reset() end
end
