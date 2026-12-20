-- Run from the project root with Lua 5.1. All inputs are synthetic.
local callback, event, output, optionsOpened
local class = "MAGE"
local frame = {}
function frame:RegisterEvent(key)
    assert(key == "ADDON_LOADED" and not event)
    event = key
end
function frame:UnregisterEvent(key)
    assert(event == key)
    event = nil
end
function frame:SetScript(key, fn)
    assert(key == "OnEvent")
    callback = fn
end
function CreateFrame(kind) assert(kind == "Frame") return frame end
function UnitClass(unit) assert(unit == "player") return "", class end
SlashCmdList = {}
local report = print
function print(...)
    output = table.concat({...}, " ")
    assert(not output:find("SENTINEL"))
end

local function boot()
    -- Isolate startup and saved settings from the UI.
    local addon = { startRestock = function() end, toggleOptions = function() optionsOpened = true end,
        setMinimapMode = function(enabled, open)
            assert(type(enabled) == "boolean" and type(open) == "boolean")
            assert(open == RogueLedgerDB.showOnLogin)
        end,
        setLedger = function(enabled) assert(type(enabled) == "boolean") end,
        moneyStatus = function() return "preview" end, setPoisonDisplay = function(enabled)
        assert(type(enabled) == "boolean")
    end }
    for _, file in ipairs({"Database", "Diagnostics", "Poisons", "Core"}) do
        assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
    end
    callback(frame, event, "Other")
    assert(event == "ADDON_LOADED")
    callback(frame, event, "RogueLedger")
    assert(not event)
    return addon
end

boot()
assert(not RogueLedgerDB and not SlashCmdList.ROGUELEDGER)
class = "ROGUE"
local future = {schema = 4}
RogueLedgerDB = future
boot()
assert(RogueLedgerDB == future and not SlashCmdList.ROGUELEDGER)
RogueLedgerDB = nil
local addon = boot()
local old = addon.prepareDatabase({schema = 1, ledger = {lifetimeCopper = 87, enabled = false}})
assert(old.schema == 3 and old.ledger.lifetimeCopper == 87 and not old.ledger.enabled)
assert(old.ledger.lifetimeVendorCopper == 0 and not next(old.ledger.recentVendorCopper))
local upgradedLedger = addon.prepareDatabase({schema = 2,
    ledger = {lifetimeCopper = 87, recentCopper = {12, 4}}}).ledger
assert(upgradedLedger.recentCopper[1] == 12 and upgradedLedger.recentVendorCopper[1] == 0)
local itemLedger = addon.prepareDatabase({schema = 3, ledger = {
    lifetimeCopper = 1, lifetimeVendorCopper = 24, recentCopper = {0, 1},
    recentVendorCopper = {7, 17, extra = "SENTINEL"}, items = {"SENTINEL"},
}}).ledger
assert(itemLedger.recentCopper[1] == 0 and itemLedger.recentCopper[2] == 1)
assert(itemLedger.recentVendorCopper[1] == 7 and itemLedger.recentVendorCopper[2] == 17)
assert(not itemLedger.recentVendorCopper.extra and not itemLedger.items)
for _, bad in ipairs({-1, 0.1, "123", math.huge, 0/0}) do
    assert(not addon.prepareDatabase({schema = 1, ledger = {lifetimeCopper = bad}}))
end
local db = RogueLedgerDB
db.reminders.mainCoatings = {weapon=101, poison=6947, stone=2862, extra="SENTINEL"}
db.reminders.offCoatings = {weapon=102, poison=2862, stone=6947}
local restored = addon.prepareDatabase(db).reminders
assert(restored.mainCoatings.weapon == 101 and restored.mainCoatings.poison == 6947)
assert(restored.mainCoatings.stone == 2862 and not restored.mainCoatings.extra and not restored.offCoatings)
db.reminders.mainCoatings = {weapon="SENTINEL", poison=6947}
assert(not addon.prepareDatabase(db).reminders.mainCoatings)
assert(db.minimap == false and db.minimapStep == 7)
assert(db.showOnLogin and old.showOnLogin)
db.showOnLogin = false
assert(addon.prepareDatabase(db).showOnLogin)
db.minimap, db.showOnLogin = true, "SENTINEL"
assert(addon.prepareDatabase(db).showOnLogin)
db.minimap, db.showOnLogin = false, true
assert(not db.stones.enabled and db.stones.strongest)
assert(db.reminders.enabled and db.reminders.main and db.reminders.off and not db.reminders.combat)
assert(db.reminders.missing)
assert(db.reminders.bannerSeconds == 120)
for _, invalid in ipairs({-1, 5, 600, "30", true, {}}) do
    db.reminders.bannerSeconds = invalid
    assert(addon.prepareDatabase(db).reminders.bannerSeconds == 120)
end
db.reminders.missing = false
assert(not addon.prepareDatabase(db).reminders.missing)
db.reminders = {main = false, mounted = false, combat = true, off = "SENTINEL", extra = true}
db.stones = {enabled = true, strongest = false, extra = "SENTINEL"}
local invalidMode = addon.prepareDatabase({schema = 2, ledger = {lifetimeCopper = 0},
    minimap = "SENTINEL", minimapStep = 12})
assert(not invalidMode.minimap and invalidMode.minimapStep == 7)
local invalidAngle = addon.prepareDatabase({schema = 2, ledger = {lifetimeCopper = 0}, minimapStep = 0/0})
assert(invalidAngle.minimapStep == 7)
db.minimap, db.minimapStep = true, 3.125
db.showOnLogin = false
assert(db.ledger.lifetimeCopper == 0 and db.ledger.enabled and db.poisons.enabled)
local run = SlashCmdList.ROGUELEDGER
run("options")
assert(optionsOpened)
for _, family in ipairs(addon.families) do assert(db.poisons.visible[family.key] == true) end
db.poisons.visible.Instant = false
db.poisons.visible.Deadly = "SENTINEL"
db.poisons.visible.unrelated = false
run("ledger")
assert(not db.ledger.enabled and db.poisons.enabled)
db.ledger.lifetimeCopper = 42
assert(#db.ledger.recentCopper == 0)
for _, invalid in ipairs({-2, 0, 0.1, 0/0, 41, "SENTINEL", {}}) do
    db.ledger.recentCopper = {2, invalid, 4}
    local checked = addon.prepareDatabase(db).ledger
    assert(#checked.recentCopper == 1 and checked.lifetimeCopper == 42)
end
db.ledger.recentCopper = {20, 12, 5, 4, 1, extra="SENTINEL"}
db.extra = "SENTINEL"
db.ledger.extra = "SENTINEL"
db.poisons.preferred = {OH = "SENTINEL"}
db.positions = {money = {x = 10, y = 12, extra = "SENTINEL"}, poisons = {x = 1/0, y = 2}}
boot()
db = RogueLedgerDB
assert(not db.extra and not db.ledger.extra and not db.ledger.enabled)
assert(db.ledger.lifetimeCopper == 42)
local recent = db.ledger.recentCopper
assert(#recent == 4 and recent[1] == 20 and recent[2] == 12 and recent[3] == 5 and recent[4] == 4 and not recent.extra)
assert(db.stones.enabled and not db.stones.strongest and not db.stones.extra)
assert(not db.reminders.main and db.reminders.off and db.reminders.combat)
assert(not db.reminders.mounted and db.reminders.dead and db.reminders.resting and not db.reminders.extra)
assert(db.minimap and db.minimapStep == 3.125 and db.showOnLogin == false)
assert(not db.poisons.preferred)
assert(db.poisons.visible.Instant == false and db.poisons.visible.Deadly == true)
assert(db.poisons.visible.unrelated == nil)
assert(db.positions.money.x == 10 and not db.positions.money.extra and not db.positions.poisons)
run = SlashCmdList.ROGUELEDGER
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
local calls = 0
C_PaperDollInfo = {
    GetTemporaryEnchantmentInfo = function(slot)
        calls = calls + 1
        if slot == 17 then error("SENTINEL") end
        return {enchantID = 10, chargesRemaining = "SENTINEL", extra = "SENTINEL"}
    end,
}
run("SENTINEL")
run("probe")
assert(calls == 0)
run("debug")
for i = 1, 251 do run("probe") end
assert(calls == 502 and output == "OH slot unavailable / weapon unavailable")
local previous = print
local count
function print(key, value)
    if key == "Diagnostic entries in memory" then count = value end
    previous(key, value)
end
run("debug show")
assert(count == 500)
run("debug clear")
addon.stage("SENTINEL")
run("debug show")
assert(count == 0)
run("probe")
run("debug")
run("debug show")
assert(count == 0 and not db.history and not db.debug)
report("Foundation tests passed")
