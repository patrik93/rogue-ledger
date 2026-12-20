local name, addon = ...
local frame = CreateFrame("Frame")

local help = {
    {"", "List available commands."},
    {"options", "Open or close RogueLedger settings."},
    {"minimap", "Move the panel to the minimap icon."},
    {"always", "Keep the panel visible."},
    {"poisons", "Toggle the weapon coating panel and module."},
    {"money", "Show or hide Pocket Money."},
    {"ledger", "Toggle Pick Pocket income tracking."},
    {"record <copper>", "Record a confirmed Pick Pocket pickup you saw in game."},
    {"status", "Show module status and saved Pick Pocket copper."},
    {"lock", "Lock or unlock frame movement."},
    {"center", "Reset the saved panel and reminder positions."},
    {"stones", "Show bag stock and weapon compatibility for stones."},
    {"reminders", "Show coating timers and reminder status."},
    {"check", "Run the synthetic ledger self-test."},
    {"debug", "Toggle diagnostics. Turning off clears the history."},
    {"probe", "Inspect both weapon coatings while diagnostics are on."},
    {"debug show", "Show up to ten recent diagnostic entries."},
    {"debug clear", "Clear the diagnostic history."},
}

local function showHelp()
    print("RogueLedger commands")
    for _, entry in ipairs(help) do
        local slash = entry[1] == "" and "/rledger" or "/rledger " .. entry[1]
        print(slash .. " - " .. entry[2])
    end
end

local function state(module)
    return module.enabled and "enabled" or "disabled"
end

local function command(input)
    input = input:lower():match("^%s*(.-)%s*$"):gsub("%s+", " ")
    local db = addon.db
    if input == "" then
        showHelp()
        return
    elseif input == "options" then
        addon.toggleOptions()
        return
    elseif input == "poisons" or input == "ledger" then
        local module = db[input]
        module.enabled = not module.enabled
        if input == "poisons" then addon.setPoisonDisplay(module.enabled) end
        if input == "ledger" then addon.setLedger(module.enabled) end
    elseif input == "minimap" or input == "always" then
        addon.setMinimapMode(input == "minimap")
        print(db.minimap and "Minimap mode. Left-click the poison icon to toggle the panel." or "Always-visible mode.")
        return
    elseif input == "money" then
        addon.toggleMoney()
    elseif input == "record" or input:match("^record ") then
        local digits = input:match("^record (%d+)$")
        if not digits or #digits > 16 or tonumber(digits) == 0 then
            print("Enter the confirmed pickup in copper, for example /rledger record 125.")
        elseif addon.recordPickup(tonumber(digits)) then
            print("Pick Pocket pickup recorded.")
        else
            print("Could not record pickup. Check that the ledger is enabled and the amount fits.")
        end
        return
    elseif input == "lock" then
        db.locked = not db.locked
        print(db.locked and "Frames locked." or "Shift-drag to move.")
    elseif input == "center" then
        addon.center()
    elseif input == "check" then
        local ok, passed = pcall(addon.ledgerCheck)
        print(ok and passed and "Synthetic ledger checks passed." or "Ledger checks failed.")
        return
    elseif input ~= "status" then
        if not addon.diagnostics(input, db.poisons.enabled) then
            print("Unknown RogueLedger command. Type /rledger to see available commands.")
        end
        return
    end
    print("Poisons", state(db.poisons), "Ledger", addon.moneyStatus())
    print("Saved Pick Pocket copper", db.ledger.lifetimeCopper)
    if db.ledger.lifetimeVendorCopper > 0 then
        print("Saved Pick Pocket item value in copper", db.ledger.lifetimeVendorCopper)
    end
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, loaded)
    if loaded ~= name then return end
    self:UnregisterEvent("ADDON_LOADED")
    local _, class = UnitClass("player")
    if class ~= "ROGUE" then return end
    local db = addon.prepareDatabase(RogueLedgerDB)
    if not db then
        print("RogueLedger disabled. Saved data is damaged or unsupported and was left unchanged.")
        return
    end
    RogueLedgerDB = db
    addon.db = db
    SLASH_ROGUELEDGER1 = "/rledger"
    SlashCmdList.ROGUELEDGER = command
    addon.setLedger(db.ledger.enabled)
    addon.setPoisonDisplay(db.poisons.enabled)
    addon.setMinimapMode(db.minimap, db.showOnLogin)
    addon.startRestock()
    print("|cffffd35eWelcome to RogueLedger!|r Type /rledger to see available commands.")
end)
