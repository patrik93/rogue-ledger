local _, addon = ...

local capitals = {
    [1453]="Stormwind City", [1454]="Orgrimmar", [1455]="Ironforge",
    [1456]="Thunder Bluff", [1457]="Darnassus", [1458]="Undercity",
}
local cityNames = {Stormwind=true}
local cityNamesReady
function addon.inCapital()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if capitals[map] then return true end
    if not cityNamesReady then
        for id, name in pairs(capitals) do
            cityNames[name] = true
            if C_Map and C_Map.GetMapInfo then
                local info = C_Map.GetMapInfo(id)
                if info and info.name then cityNames[info.name] = true end
            end
        end
        cityNamesReady = true
    end
    local zone = GetRealZoneText and GetRealZoneText()
    if not zone or zone == "" then return nil end
    if cityNames[zone] then return true end
    if C_Map and C_Map.GetBestMapForUnit and not map then return nil end
    return false
end

local function inTown(r)
    if not r.cities and IsResting and IsResting() then return true end
    return addon.inCapital()
end

local function observe(r, now)
    for _, slot in ipairs({INVSLOT_MAINHAND, INVSLOT_OFFHAND}) do
        local hand = addon.readHand(slot)
        if hand.state == "poison" then
            for _, family in ipairs(addon.families) do
                for _, id in ipairs(family) do
                    if hand.item == id then r.used[family.key] = now end
                end
            end
        end
    end
end

local function quantity(ids, highest)
    local total, icon = 0, ids[#ids]
    for _, id in ipairs(ids) do
        local n = addon.stock(id)
        if not n then return nil end
        if n > 0 then
            if highest then
                local ok, usable = pcall(C_Item.IsUsableItem, id)
                if not ok or (issecretvalue and issecretvalue(usable)) or usable == nil then return nil end
                if usable then return n, id end
            else
                if total == 0 then icon = id end
                total = total + n
            end
        end
    end
    return total, icon
end

local stones = {sharp={}, blunt={}}
for _, family in ipairs(addon.stones) do
    local list = stones[family.stone]
    if list then list[#list+1] = family[1] end
end

function addon.tracksPoison(key, now)
    local r = addon.db.restock
    if r.mode == "Manual" then return r.selected[key] end
    if r.mode == "Visible" then return addon.db.poisons.visible[key] end
    return r.used[key] ~= nil and now-r.used[key] <= 604800
end

local function known(id)
    local check = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell or IsSpellKnown
    if not check then return false end
    local ok, value = pcall(check, id)
    return ok and (not issecretvalue or not issecretvalue(value)) and value == true
end

function addon.knowsVanish()
    return known(1856) or known(1857)
end

function addon.knowsBlind()
    return known(2094)
end

local function scan(r, now)
    local rows, level, valid = {}, 0, true
    local function add(key, name, ids)
        local count, icon
        if type(ids) == "number" then
            -- Reagents have no use action. Count them directly, including zero.
            count, icon = addon.stock(ids), ids
        else
            count, icon = quantity(ids, r.highest)
        end
        if count == nil then valid = false return end
        if count > (r.limits[key] or r.low) then return end
        local critical = count <= r.critical
        level = math.max(level, critical and 2 or 1)
        rows[#rows+1] = {key=key, critical=critical, text=string.format(
            "|T%d:20|t  %s%s    %d / %d|r", C_Item.GetItemIconByID(icon) or 134400,
            critical and "|cffff6666" or "|cffffd35e", name, count, r.target)}
    end
    for _, family in ipairs(addon.families) do
        local key = family.key
        if r.used[key] and now-r.used[key] > 604800 then r.used[key] = nil end
        if addon.tracksPoison(key, now) then
            add(key, key .. " Poison", family)
        end
    end
    if r.sharp then add("sharp", "Sharpening stones", stones.sharp) end
    if r.blunt then add("blunt", "Weightstones", stones.blunt) end
    if r.flash and addon.knowsVanish() then add("flash", "Flash Powder (Vanish)", 5140) end
    if r.blinding and addon.knowsBlind() then add("blinding", "Blinding Powder (Blind)", 5530) end
    if valid then return rows, level end
end

local popup, rows, town, candidate, ready, showing, remaining
local function hide()
    showing = nil
    if popup then popup:Hide() end
end

local function makePopup(r)
    local f = addon.noticeAnchor("restock", 330, 110, 365, 75)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.055, 0.035, 0.03, 0.93)
    local handle = CreateFrame("Button", nil, f)
    handle:SetPoint("TOP")
    handle:SetSize(328, 30)
    addon.moveNotice(handle, f, "restock")
    f.title = handle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("CENTER")
    f.lines = {}
    for i=1,#addon.families+4 do
        local line = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("TOPLEFT", 16, -32-(i-1)*24)
        f.lines[i] = line
    end
    local function control(x, callback)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(148, 24)
        b:SetPoint("BOTTOMLEFT", x, 9)
        b:SetScript("OnClick", callback)
        return b
    end
    f.snooze = control(12, function()
        r.snooze = GetServerTime() + r.minutes*60
        hide()
    end)
    f.dismiss = control(170, function()
        if town then r.dismissed = true end
        hide()
    end)
    return f
end

local function draw(r, leaving, announce)
    popup = popup or makePopup(r)
    popup.title:SetText(leaving and "RogueLedger - Leaving with low supplies!" or "RogueLedger - Restock supplies")
    local n = 0
    for _, row in ipairs(rows) do
        if not leaving or row.critical then
            n = n+1
            popup.lines[n]:SetText(row.text)
        end
    end
    for i=n+1,#popup.lines do popup.lines[i]:SetText("") end
    popup:SetHeight(76+n*24)
    popup.snooze:SetShown(not leaving)
    popup.snooze:SetText("Snooze " .. r.minutes .. " min")
    popup.dismiss:SetText(leaving and "Close" or "Dismiss this visit")
    if announce and r.sound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    end
    popup:Show()
end

function addon.supplyTip(tip)
    for _, row in ipairs(rows or {}) do tip:AddLine(row.text) end
end

local function clearVisit(r)
    r.snooze, r.dismissed, r.quiet = nil, false, {}
    hide()
end

function addon.resetRestock()
    clearVisit(addon.db.restock)
    town, candidate, rows = nil, nil, nil
    addon.setSupplyBorder(0)
end

local function update(dt)
    local r = addon.db.restock
    if not r.enabled then return end
    if InCombatLockdown() or UnitIsDeadOrGhost("player") then
        if popup then popup:Hide() end
        return
    end
    local now = GetServerTime()
    observe(r, now)
    local current, level = scan(r, now)
    rows = current
    addon.setSupplyBorder(level or 0)
    local ok, here = pcall(inTown, r)
    if not current or not ok or here == nil then
        candidate = nil
        if popup then popup:Hide() end
        return
    end

    -- Require two matching samples across a boundary to filter loading transitions.
    if here ~= town then
        if candidate ~= here then
            candidate = here
            if popup then popup:Hide() end
            return
        end
        local leaving = town and not here and r.departure and level == 2 and not r.dismissed
        if not here or town ~= nil then clearVisit(r) end
        ready = now + (town == nil and 15 or 10)
        town = here
        if leaving then showing, remaining = "exit", 8 end
    end
    candidate = nil
    if not town then
        if showing == "exit" and level == 2 and remaining > 0 then
            draw(r, true, remaining == 8)
            remaining = remaining-dt
        else hide() end
        return
    end
    if now < ready or r.dismissed then return end
    local low, changed = {}, false
    for _, row in ipairs(rows) do
        low[row.key] = true
        if not r.quiet[row.key] then changed = true end
    end
    if level == 0 then
        r.snooze, r.quiet = nil, {}
        hide()
        return
    end
    if r.snooze and now < r.snooze then return end
    if changed or r.snooze then
        showing, remaining, r.snooze = "town", 30, nil
    end
    r.quiet = low
    if showing and remaining > 0 then
        draw(r, false, remaining == 30)
        remaining = remaining-dt
    else hide() end
end

function addon.startRestock()
    local clock = CreateFrame("Frame", nil, UIParent)
    local elapsed = 0
    clock:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed+dt
        if elapsed < 1 then return end
        local interval = elapsed
        elapsed = 0
        update(interval)
    end)
end
