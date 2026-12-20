local _, addon = ...

-- Zero keeps the banner until the coating or buff is restored.
addon.bannerDurations = {30, 60, 120, 300, 0}
addon.recentLimit = 4

-- Rebuild the allowlist on every load, including upgrades from schema 1.
local function enabled(module)
    if type(module) == "table" and type(module.enabled) == "boolean" then
        return module.enabled
    end
    return true
end

local function knownItem(id, catalog)
    if type(id) ~= "number" then return nil end
    for _, family in ipairs(catalog) do
        for _, item in ipairs(family) do
            if item == id then return id end
        end
    end
end

local function weaponNumber(weapon)
    if type(weapon) == "number" and weapon > 0 and weapon <= 4294967295
        and weapon == math.floor(weapon) then return weapon end
end

local function savedCoatings(record)
    if type(record) ~= "table" then return end
    local weapon = weaponNumber(record.weapon)
    if not weapon then return end
    local poison = knownItem(record.poison, addon.families)
    local stone = knownItem(record.stone, addon.stones)
    if poison or stone then return {weapon=weapon, poison=poison, stone=stone} end
end

local function dismissal(record)
    record = type(record) == "table" and record or {}
    return {poison=weaponNumber(record.poison), stone=weaponNumber(record.stone)}
end

local function integer(value, minimum, maximum, fallback)
    if type(value) == "number" and value >= minimum and value <= maximum
        and value == math.floor(value) then return value end
    return fallback
end

local function restockSettings(raw)
    local r = type(raw) == "table" and raw or {}
    local now = GetServerTime and GetServerTime() or 0
    local low = integer(r.low, 1, 100, 5)
    local settings = {
        enabled=r.enabled ~= false, cities=r.cities ~= false, departure=r.departure ~= false,
        sound=r.sound == true, highest=r.highest == true, sharp=r.sharp == true, blunt=r.blunt == true,
        flash=r.flash ~= false, blinding=r.blinding ~= false,
        mode=(r.mode == "Manual" or r.mode == "Visible") and r.mode or "Recent",
        low=low, critical=integer(r.critical, 0, low, math.min(low, 2)),
        target=integer(r.target, low, 200, math.max(low, 20)),
        minutes=integer(r.minutes, 1, 60, 5), snooze=integer(r.snooze, 1, now+3600),
        dismissed=r.dismissed == true, selected={}, used={}, limits={}, quiet={},
    }
    for _, family in ipairs(addon.families) do
        local k = family.key
        settings.selected[k] = type(r.selected) == "table" and r.selected[k] == true
        settings.used[k] = integer(type(r.used) == "table" and r.used[k], math.max(1,now-604800), now)
        settings.limits[k] = integer(type(r.limits) == "table" and r.limits[k], 1, settings.target)
        if type(r.quiet) == "table" and r.quiet[k] == true then settings.quiet[k] = true end
    end
    for _, k in ipairs({"sharp","blunt","flash","blinding"}) do
        if type(r.quiet) == "table" and r.quiet[k] == true then settings.quiet[k] = true end
    end
    return settings
end

function addon.prepareDatabase(saved)
    if saved == nil then
        saved = { schema = 1, ledger = { lifetimeCopper = 0 } }
    end
    -- Never downgrade a newer schema or silently replace a damaged total.
    if type(saved) ~= "table" or (saved.schema ~= 1 and saved.schema ~= 2 and saved.schema ~= 3)
        or type(saved.ledger) ~= "table" then
        return nil
    end
    local copper = saved.ledger.lifetimeCopper
    if type(copper) ~= "number" or copper < 0 or copper > 9007199254740991
        or copper ~= math.floor(copper) then
        return nil
    end
    -- Older installs have a lifetime total but no individual pickups.
    local recent, recentVendor, remaining = {}, {}, copper
    local vendorCopper = integer(saved.ledger.lifetimeVendorCopper, 0, 9007199254740991, 0)
    local vendorRemaining = vendorCopper
    local history = saved.ledger.recentCopper
    local vendorHistory = saved.ledger.recentVendorCopper
    if type(history) == "table" then
        for i = 1, addon.recentLimit do
            local amount = integer(history[i], 0, remaining)
            if amount == nil then break end
            local rawVendor = type(vendorHistory) == "table" and vendorHistory[i]
            local vendor = integer(rawVendor, 0, vendorRemaining, 0)
            if amount > 0 or vendor > 0 then
                local index = #recent + 1
                recent[index], recentVendor[index] = amount, vendor
                remaining, vendorRemaining = remaining - amount, vendorRemaining - vendor
            elseif rawVendor ~= 0 then
                break
            end
        end
    end
    local positions = {}
    if saved.schema >= 2 then
        for _, key in ipairs({"money", "poisons", "alerts", "restock"}) do
            local pos = type(saved.positions) == "table" and saved.positions[key]
            if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number"
                and math.abs(pos.x) <= 10000 and math.abs(pos.y) <= 10000 then
                positions[key] = { x = pos.x, y = pos.y }
            end
        end
    end
    local step = saved.minimapStep
    -- Fractional steps allow free dragging and preserve old 30-degree positions.
    if type(step) ~= "number" or not (step >= 0 and step < 12) then
        step = 7
    end
    local stored = type(saved.poisons) == "table" and saved.poisons.visible
    local visible = {}
    for _, family in ipairs(addon.families) do
        visible[family.key] = type(stored) ~= "table" or stored[family.key] ~= false
    end
    local stones = type(saved.stones) == "table" and saved.stones or {}
    local reminders = type(saved.reminders) == "table" and saved.reminders or {}
    local bannerSeconds = 120
    for _, seconds in ipairs(addon.bannerDurations) do
        if reminders.bannerSeconds == seconds then bannerSeconds = seconds end
    end
    local restock = restockSettings(saved.restock)
    if saved.restock == nil and GetServerTime then
        for _, key in ipairs({"mainCoatings","offCoatings"}) do
            local previous = savedCoatings(reminders[key])
            for _, family in ipairs(addon.families) do
                if previous and knownItem(previous.poison, {family}) then
                    restock.used[family.key] = GetServerTime()
                end
            end
        end
    end
    return {
        schema = 3, restock = restock,
        reminders = {
            enabled = reminders.enabled ~= false,
            missing = reminders.missing ~= false,
            wellFed = reminders.wellFed ~= false,
            wellFedDismissed = reminders.wellFedDismissed == true,
            wellFedFood = integer(reminders.wellFedFood, 1, 4294967295, nil),
            bannerSeconds = bannerSeconds,
            mainCoatings = savedCoatings(reminders.mainCoatings),
            offCoatings = savedCoatings(reminders.offCoatings),
            mainDismissed = dismissal(reminders.mainDismissed),
            offDismissed = dismissal(reminders.offDismissed),
            main = reminders.main ~= false, off = reminders.off ~= false,
            dead = reminders.dead ~= false, mounted = reminders.mounted ~= false,
            resting = reminders.resting ~= false, combat = reminders.combat == true,
        },
        stones = {enabled = stones.enabled == true, strongest = stones.strongest ~= false},
        minimap = saved.minimap == true,
        showOnLogin = saved.minimap ~= true or saved.showOnLogin ~= false,
        minimapStep = step,
        locked = saved.locked == true,
        positions = positions,
        ledger = { enabled = enabled(saved.ledger), lifetimeCopper = copper,
            lifetimeVendorCopper = vendorCopper, recentCopper = recent, recentVendorCopper = recentVendor,
            visible = saved.ledger.visible ~= false },
        poisons = { enabled = enabled(saved.poisons), visible = visible },
    }
end
