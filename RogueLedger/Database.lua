local _, addon = ...

-- Zero keeps the banner until the hand is coated again.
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

local function savedCoatings(record)
    if type(record) ~= "table" then return end
    local weapon = record.weapon
    if type(weapon) ~= "number" or not (weapon > 0 and weapon <= 4294967295)
        or weapon ~= math.floor(weapon) then return end
    local poison = knownItem(record.poison, addon.families)
    local stone = knownItem(record.stone, addon.stones)
    if poison or stone then return {weapon=weapon, poison=poison, stone=stone} end
end

function addon.prepareDatabase(saved)
    if saved == nil then
        saved = { schema = 1, ledger = { lifetimeCopper = 0 } }
    end
    -- Never downgrade a newer schema or silently replace a damaged total.
    if type(saved) ~= "table" or (saved.schema ~= 1 and saved.schema ~= 2) or type(saved.ledger) ~= "table" then
        return nil
    end
    local copper = saved.ledger.lifetimeCopper
    if type(copper) ~= "number" or copper < 0 or copper > 9007199254740991
        or copper ~= math.floor(copper) then
        return nil
    end
    -- Older installs have a lifetime total but no individual pickups.
    local recent, remaining = {}, copper
    local history = saved.ledger.recentCopper
    if type(history) == "table" then
        for i = 1, addon.recentLimit do
            local amount = history[i]
            if type(amount) ~= "number" or not (amount > 0 and amount <= remaining)
                or amount ~= math.floor(amount) then break end
            recent[i], remaining = amount, remaining - amount
        end
    end
    local positions = {}
    if saved.schema == 2 then
        for _, key in ipairs({"money", "poisons"}) do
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
    return {
        schema = 2,
        reminders = {
            enabled = reminders.enabled ~= false,
            missing = reminders.missing ~= false,
            bannerSeconds = bannerSeconds,
            mainCoatings = savedCoatings(reminders.mainCoatings),
            offCoatings = savedCoatings(reminders.offCoatings),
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
            recentCopper = recent, visible = saved.ledger.visible ~= false },
        poisons = { enabled = enabled(saved.poisons), visible = visible },
    }
end
