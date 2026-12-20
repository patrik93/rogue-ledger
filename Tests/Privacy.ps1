$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\RogueLedger'
$manifest = Get-Content -LiteralPath (Join-Path $root 'RogueLedger.toc')
$files = $manifest | Where-Object { $_ -match '\.lua$' }
if (($files -join ',') -ne 'Database.lua,Diagnostics.lua,Poisons.lua,Layout.lua,Actions.lua,Reminders.lua,Restock.lua,RestockOptions.lua,Frames.lua,Receipts.lua,Ledger.lua,Money.lua,Core.lua') { throw 'Review manifest changes' }
$supply = Get-Content -LiteralPath (Join-Path $root 'Restock.lua') -Raw
if (-not $supply.Contains('if r.flash and addon.knowsVanish() then add("flash", "Flash Powder (Vanish)", 5140) end') -or
    -not $supply.Contains('if r.blinding and addon.knowsBlind() then add("blinding", "Blinding Powder (Blind)", 5530) end') -or
    -not $supply.Contains('return known(1856) or known(1857)') -or
    -not $supply.Contains('return known(2094)') -or
    $supply -match 'GetSpellBookItem|GetNumSpellBook|GetSpellBookSkillLine') { throw 'Review reagent and learned spell scope' }
if ($supply -match 'RegisterEvent|print\(|addon\.stage|RogueLedgerDB|GetContainer|UnitGUID|GetCursorPosition|SetAttribute|UseItem|:Click\(' -or
    -not $supply.Contains('addon.stock(id)') -or -not $supply.Contains('GetBestMapForUnit("player")') -or
    $supply -match 'r\.(map|zone|city|location|inventory|counts)\s*=') { throw 'Review restock privacy' }
$alerts = Get-Content -LiteralPath (Join-Path $root 'Reminders.lua') -Raw
if ($alerts -match 'RegisterEvent|print\(|RogueLedgerDB|addon\.stage|GetContainer|UnitGUID|PlaySound|addon\.db\.\w+\s*=' -or
    -not $alerts.Contains('UnitIsDeadOrGhost("player")') -or
    -not $alerts.Contains('addon.remindersAllowed(slot, weapon)')) { throw 'Review reminder privacy' }
if ((($manifest -match '^## SavedVariables') -join '') -ne '## SavedVariablesPerCharacter: RogueLedgerDB') { throw 'Review storage' }
$source = ($files | ForEach-Object { Get-Content -LiteralPath (Join-Path $root $_) -Raw }) -join "`n"
if ([regex]::Matches($source, '\bGetAuraDataBySpellName\b').Count -ne 2 -or
    -not $alerts.Contains('C_UnitAuras.GetAuraDataBySpellName("player", foodName, "HELPFUL")') -or
    -not $alerts.Contains('C_Spell.GetSpellName(19709)') -or
    ([regex]::Matches($alerts, '\baura\.\w+').Value -join ',') -ne 'aura.expirationTime' -or
    $alerts -match 'GetAuraDataByIndex|GetAuraSlots|GetPlayerAuraBySpellID') { throw 'Review Well Fed aura query scope' }
if ($source -match 'UnitName|GetAccount|SendChat|SendAddon|C_ChatInfo|CHAT_MSG_(?!MONEY")|RegisterAllEvents|loadstring|\bio\.|\bos\.|GetBattleNet|C_FriendList|C_Mail|C_AuctionHouse') {
    throw 'Unexpected API'
}
$money = Get-Content -LiteralPath (Join-Path $root 'Money.lua') -Raw
$ledgerDatabase = Get-Content -LiteralPath (Join-Path $root 'Database.lua') -Raw
if (-not $money.Contains('readGameplay(GetLootSlotLink, index)') -or
    -not $money.Contains('select(11, C_Item.GetItemInfo(itemID))') -or
    -not $money.Contains('Item:CreateFromItemID(id):ContinueOnItemLoad') -or
    $ledgerDatabase -match 'itemSource|itemLink|lootSlots|recentItemRows|collected') {
    throw 'Review item vendor value queries and saved aggregates'
}
if ([regex]::Matches($source, '\bGetMoney\b').Count -ne 2 -or
    -not $money.Contains('pcall(GetMoney)') -or -not $money.Contains('end, readMoney, function(amount, fromWallet)') -or
    (($files | Where-Object { $_ -ne 'Ledger.lua' } | ForEach-Object {
        Get-Content -LiteralPath (Join-Path $root $_) -Raw
    }) -join "`n") -match 'walletBefore|walletUntil|walletVerified') {
    throw 'Review temporary wallet verification scope'
}
if (-not $money.Contains('cast:match("^Cast%-")') -or
    (Get-Content -LiteralPath (Join-Path $root 'Database.lua') -Raw) -match 'lastCast|replayUntil|lastPickup' -or
    (Get-Content -LiteralPath (Join-Path $root 'Diagnostics.lua') -Raw) -match 'lastCast|replayUntil|lastPickup') {
    throw 'Review transient Pick Pocket cast markers'
}
if ([regex]::Matches($source, 'pcall\(IsStealthed\)').Count -ne 1 -or
    -not $money.Contains('tracker:cast(now, sent, sent and not lootBoundary and readStealth(), count == 0)') -or
    -not $money.Contains('return lootSignaled and coinSource and readStealth()') -or
    $money -match 'IsStealthed\(' -or
    (Get-Content -LiteralPath (Join-Path $root 'Database.lua') -Raw) -match 'stealth|receipt|castTime') {
    throw 'Review stealth sampling and retention'
}
if ([regex]::Matches($source, 'UnitGUID').Count -ne 1 -or
    $money -notmatch '(?s)ipairs\(\{UnitIsPlayer, UnitPlayerControlled, UnitIsDeadOrGhost\}\).*?local excluded, readable = readGameplay\(query, unit\)\s+if not readable or excluded then return nil, not readable, nil, readable and excluded end\s+end\s+local ok, id = pcall\(UnitGUID, unit\)\s+if not ok or \(issecretvalue and issecretvalue\(id\)\) then return nil, true, true end' -or
    ($money -replace 'function liveNPC\(unit\)|liveNPC\("(target|mouseover)"\)|local id, idRestricted, checkedLiving, excluded = liveNPC\(token\)', '') -match 'liveNPC\(' -or
    -not $money.Contains('(token ~= "target" and token ~= "mouseover" and not token:match("^nameplate%d+$"))') -or
    $money -match 'print\(|RogueLedgerDB|\.guid\s*=') { throw 'Review NPC scope and ledger output' }
$events = [regex]::Matches($source, ':Register\w*Event\([^)]*\)')
$core = Get-Content -LiteralPath (Join-Path $root 'Core.lua') -Raw
if (-not $core.Contains('print("|cffffd35eWelcome to RogueLedger!|r Type /rledger to see available commands.")') -or
    -not $core.Contains('print(slash .. " - " .. entry[2])') -or
    $core -match 'print\([^\r\n]*\binput\b') { throw 'Review local welcome and help output' }
$expected = @('BAG_UPDATE_DELAYED','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','PLAYER_EQUIPMENT_CHANGED','CHAT_MSG_MONEY',
    'LOOT_READY','LOOT_OPENED','LOOT_SLOT_CHANGED','LOOT_SLOT_CLEARED','LOOT_CLOSED','PLAYER_LEAVING_WORLD','ADDON_LOADED')
$allowed = @($expected | ForEach-Object { ':RegisterEvent("' + $_ + '")' })
$allowed += ':RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")'
$allowed += ':RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")'
if (Compare-Object $allowed @($events | ForEach-Object { $_.Value }) -CaseSensitive) { throw 'Review event subscriptions' }
$monitor = Get-Content -LiteralPath (Join-Path $root 'Poisons.lua') -Raw
if ($monitor -match 'RogueLedgerDB|GetContainer|GetInventoryItemLink|print\(') { throw 'Unexpected monitor data access' }
if ($monitor -notmatch 'GetInventoryItemID\("player", slot\)' -or
    $monitor -notmatch 'C_Item.GetItemCount, item, false, false, false, false') { throw 'Review inventory scope' }
if ($source -notmatch 'local active = false' -or $source -notmatch 'local limit = 500') { throw 'Review diagnostic defaults' }
$actions = Get-Content -LiteralPath (Join-Path $root 'Actions.lua') -Raw
if ([regex]::Matches($source, '\bGetCursorInfo\(').Count -ne 1 -or
    [regex]::Matches($source, '\bClearCursor\(').Count -ne 1 -or
    $actions -notmatch '(?s)local function selectFood\(button\).*?not CursorHasItem\(\).*?local kind, id = GetCursorInfo\(\).*?kind ~= "item".*?id = foodID\(id\).*?ClearCursor\(\)\s+addon\.db\.reminders\.wellFedFood = id' -or
    -not $actions.Contains('button = actionButton(parent, nil, eat)') -or
    -not $actions.Contains('if b.slot then b:SetAttribute("target-slot", b.slot) end')) {
    throw 'Review food selection data and untargeted use'
}
if (-not $alerts.Contains('local frame = notice(slot, offset, math.abs(slot), function(row)') -or
    -not $actions.Contains('actionButton(notice, notice.slot, reapply)') -or
    -not $actions.Contains('local id = reminderItem(button.notice)') -or
    -not $actions.Contains('weapon ~= notice.weapon') -or
    -not $actions.Contains('addon.activeCoating(hand, rank.stone)') -or
    $alerts -match 'SetAttribute|UseItem|:Click\(') { throw 'Review reminder click targeting' }
if ($actions -notmatch 'SetAttribute\("target-slot", b.slot\)' -or
    $actions -notmatch 'SetAttribute\("item", "item:" \.\. id\)' -or
    $actions -notmatch 'addon.weaponID\(button.slot\) ~= button.weapon' -or
    $actions -notmatch 'InsecureActionButtonTemplate' -or
    $source -match 'macrotext|CancelItemTempEnchantment|ReplaceEnchant|PickupInventoryItem|UseInventoryItem|UseItemByName') {
    throw 'Review direct hand targeting and secure action scope'
}
$ui = Get-Content -LiteralPath (Join-Path $root 'Frames.lua') -Raw
if ($ui -notmatch 'panel.main = row\("Main hand", INVSLOT_MAINHAND, 0\)' -or
    $ui -notmatch 'panel.off = row\("Off hand", INVSLOT_OFFHAND, 56\)' -or
    $ui -match 'weaponIcon|cell\.effect|cell\.icon' -or
    $ui -notmatch 'panel:SetSize\(176, 112\)') { throw 'Review stacked poison rows' }
$layout = Get-Content -LiteralPath (Join-Path $root 'Layout.lua') -Raw
if (-not $money.Contains('strip:SetPoint("RIGHT")') -or -not $ui.Contains('panel:SetPoint("LEFT")') -or
    -not $money.Contains('addon.sharedPanel()') -or -not $ui.Contains('addon.sharedPanel()') -or
    -not $layout.Contains('poisonWidth + moneyWidth') -or $source.Contains('addon.position(')) {
    throw 'Review shared panel layout'
}
if (-not $layout.Contains('local visible = not addon.db.minimap or expanded') -or
    -not $layout.Contains('CreateFrame("Button", nil, Minimap)') -or
    $layout -match 'setLedger|setPoisonDisplay|toggleMoney' -or
    -not $ui.Contains('panel:SetScript("OnShow"')) { throw 'Review minimap visibility and refresh' }
if ([regex]::Matches($source, 'GetCursorPosition').Count -ne 1 -or
    $layout -notmatch '(?s)local function followRim\(self\)\s+if not self.dragging then return end.*?local x, y = GetCursorPosition\(\)' -or
    -not $layout.Contains('self:SetScript("OnUpdate", nil)') -or
    -not $layout.Contains('addon.db.minimapStep = self.step') -or
    $layout -match 'addon\.stage|addon\.diagnostics|self\.(x|y)\s*=') {
    throw 'Review minimap drag scope and retained data'
}
$database = Get-Content -LiteralPath (Join-Path $root 'Database.lua') -Raw
if (-not $database.Contains('visible[family.key] = type(stored) ~= "table" or stored[family.key] ~= false') -or
    -not $ui.Contains('button:SetShown(x ~= false)') -or -not $layout.Contains('addon.toggleOptions()') -or
    -not $source.Contains('input == "options"')) { throw 'Review poison visibility settings and option controls' }
if (-not $database.Contains('stones.enabled == true, strongest = stones.strongest ~= false') -or
    -not $monitor.Contains('for _, family in ipairs(addon.stones)') -or
    -not $actions.Contains('addon.stoneChoices(kind)') -or
    -not $ui.Contains('addon.db.stones.enabled and not cell.stones')) { throw 'Review stone scope' }
Write-Output 'Static checks passed for privacy, event scope, targeting, layout and coating options.'
