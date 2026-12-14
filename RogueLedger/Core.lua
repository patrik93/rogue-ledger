local name, addon = ...
local frame = CreateFrame("Frame")

local function state(module)
    return module.enabled and "enabled" or "disabled"
end

local function command(input)
    local db = addon.db
    if input == "options" then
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
    elseif input == "lock" then
        db.locked = not db.locked
        print(db.locked and "Frames locked." or "Shift-drag to move.")
    elseif input == "center" then
        addon.center()
    elseif input == "check" then
        local ok, passed = pcall(addon.ledgerCheck)
        print(ok and passed and "Synthetic ledger checks passed." or "Ledger checks failed.")
        return
    elseif input ~= "" then
        addon.diagnostics(input, db.poisons.enabled)
        return
    end
    print("Poisons", state(db.poisons), "Ledger", addon.moneyStatus())
    print("Saved Pick Pocket copper", db.ledger.lifetimeCopper)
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
end)
