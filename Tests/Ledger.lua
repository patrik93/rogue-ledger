-- Synthetic WoW event adapter. No game client, saved files or chat history.
local addon = {db = {ledger = {visible = true, enabled = true, lifetimeCopper = 0, recentCopper = {}}}}
local ledger = addon.db.ledger
local now, open, dead, player, split, source = 0, false, false, false, false, "Creature-1"
local subscriptions, scripts, visible = {}, {}, false
local function noOp() end
local widget = {
    SetSize = noOp, SetPoint = noOp, SetColorTexture = noOp, SetTexture = noOp,
    SetText = noOp, SetAllPoints = noOp, EnableMouse = noOp, SetWidth = noOp,
    SetShown = function(_, value) visible = value end,
    GetStringWidth = function() return 55 end,
}
function widget:CreateTexture() return self end
function widget:CreateFontString()
    local font = setmetatable({}, {__index = widget})
    function font:SetText(value) self.value = value end
    function font:SetTextColor(r,g,b) self.red, self.green = r, g end
    function font:SetPoint(_, _, _, _, y) self.y = y end
    return font
end
function widget:SetScript() end
local listener = {}
function listener:RegisterUnitEvent(event, unit) assert(unit == "player") subscriptions[event] = true end
function listener:RegisterEvent(event) subscriptions[event] = true end
function listener:UnregisterEvent(event) subscriptions[event] = nil end
function listener:SetScript(event, fn) scripts[event] = fn end
UIParent = {}
local review = { scripts = {} }
setmetatable(review, {__index = widget})
function review:SetScript(key, fn) self.scripts[key] = fn end
function review:Show() self.shown = true end
function review:Hide() self.shown = false end
review.RegisterForClicks = noOp
function CreateFrame(kind, _, parent)
    if kind == "Button" then return review end
    return parent and widget or listener
end
addon.sharedPanel = function() return UIParent end
addon.sectionWidth, addon.drag, addon.stage = noOp, noOp, noOp
Enum = {LootSlotType = {Money = 2}}
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
YOU_LOOT_MONEY = "You loot %s."
function GetTime() return now end
function GetNumLootItems() return open and 1 or 0 end
function GetLootSlotType() return 2 end
function GetLootSlotInfo() return 123, "1 Silver 5 Copper", 0 end
function GetLootSourceInfo()
    if split then return source, 0, "Creature-2", 0 end
    return source, 0
end
function UnitIsPlayer() return player end
function UnitPlayerControlled() return false end
function UnitExists() return true end
function UnitIsDeadOrGhost() return dead end
function UnitGUID() assert(not player) return "Creature-1" end
for _, file in ipairs({"Database", "Receipts", "Ledger", "Money"}) do
    assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
end
assert(addon.ledgerCheck())
local parse = addon.coinParser("%d Gold", "%d Silber", "%d Kupfer", "Ihr erbeutet %s.")
assert(parse("Ihr erbeutet 4 Silber, 2 Kupfer.", true) == 402)
assert(not parse("4 Silber", true) and not parse("1 Kupfer 2 Kupfer", false))
local function event(key, ...)
    if subscriptions[key] then scripts.OnEvent(listener, key, ...) end
end
local function cast()
    open = false
    now = now + 2
    event("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 921)
    open = true
    event("LOOT_READY")
    event("LOOT_OPENED")
end
local function take()
    event("LOOT_SLOT_CLEARED", 1)
    event("CHAT_MSG_MONEY", "You loot 1 Silver 5 Copper.")
    event("LOOT_CLOSED")
    open = false
end
addon.setLedger(true)
assert(visible and not subscriptions.CHAT_MSG_MONEY)
assert(#widget.rows == 4)
for i, row in ipairs(widget.rows) do
    assert(row.value == "" and row.y == -49 - (i-1)*15)
end
cast()
assert(subscriptions.CHAT_MSG_MONEY)
now = 25
take()
take()
assert(ledger.lifetimeCopper == 105 and not subscriptions.CHAT_MSG_MONEY)
assert(#ledger.recentCopper == 1 and ledger.recentCopper[1] == 105)
for i = 2, 4 do assert(widget.rows[i].value == "") end
addon.toggleMoney()
assert(not visible)
cast()
event("CHAT_MSG_MONEY", "You loot 1 Silver 5 Copper.")
take()
assert(ledger.lifetimeCopper == 210)
cast()
event("LOOT_CLOSED")
take()
split = true
cast()
take()
split = false
player = true
cast()
take()
player = false
dead = true
cast()
take()
dead = false
source = "Creature-2"
cast()
take()
source = "Creature-1"
cast()
event("CHAT_MSG_MONEY", "You loot 1 Copper.")
take()
cast()
addon.setLedger(false)
take()
assert(not next(subscriptions) and ledger.lifetimeCopper == 210)
addon.setLedger(true)
-- Auto-loot can complete before spell success. No credit until success.
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
event("LOOT_READY")
open = true
event("LOOT_OPENED")
take()
assert(ledger.lifetimeCopper == 210)
event("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 921)
assert(ledger.lifetimeCopper == 315)
-- Missing success never commits, even if a receipt was observed.
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
open = true
event("LOOT_READY")
take()
now = now + 3
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 315 and not subscriptions.CHAT_MSG_MONEY)
-- An unavailable label can use a personal receipt after NPC and slot match.
function GetLootSlotInfo() return 123, nil, 0 end
cast()
take()
assert(ledger.lifetimeCopper == 420)
-- Repeated successes, with loot visible only at the third notification.
function GetLootSlotInfo() return 123, "22 Copper", 0 end
local success = "UNIT_SPELLCAST_SUCCEEDED"
now = now + 1
event(success, "player", nil, 921)
event(success, "player", nil, 921)
open = true
event(success, "player", nil, 921)
assert(subscriptions.CHAT_MSG_MONEY)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
event(success, "player", nil, 921)
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 442)
-- Already readable on first success. A matching receipt survives until close.
now = now + 2
event(success, "player", nil, 921)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
assert(ledger.lifetimeCopper == 442)
event("LOOT_CLOSED")
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 464)
source = "Creature-2"
now = now + 2
event(success, "player", nil, 921)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 464)
local punctuation = addon.coinParser("%d Gold", "%d Silver", "%d Copper", "You loot %s")
assert(punctuation("You loot 2 Copper.", true) == 2)
open, source = false, "Creature-1"
addon.toggleMoney()
function UnitExists() return false end
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
assert(subscriptions.CHAT_MSG_MONEY)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
event(success, "player", nil, 921)
now = now + 0.5
scripts.OnUpdate()
assert(review.shown and ledger.lifetimeCopper == 464)
review.scripts.OnClick(review, "LeftButton")
review.scripts.OnClick(review, "LeftButton")
assert(not review.shown and ledger.lifetimeCopper == 486)
now = now + 1
event(success, "player", nil, 921)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
now = now + 0.5
scripts.OnUpdate()
review.scripts.OnClick(review, "RightButton")
assert(not review.shown and ledger.lifetimeCopper == 486)
function UnitExists(unit) return unit == "mouseover" end
cast()
event("LOOT_SLOT_CLEARED", 1)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
assert(ledger.lifetimeCopper == 508 and not review.shown)
-- /cleartarget and /targetenemy can change selection before loot arrives.
now = now + 2
open = false
local current, plate = "Creature-1", "Creature-1"
function UnitExists(unit) return unit == "target" or unit == "nameplate3" end
function UnitGUID(unit) return unit == "target" and current or plate end
function UnitTokenFromGUID(id) assert(id == source) return "nameplate3" end
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
current = "Creature-2"
event(success, "player", nil, 921)
open = true
event("LOOT_READY")
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
event("LOOT_SLOT_CLEARED", 1)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
assert(ledger.lifetimeCopper == 530)
-- A recycled nameplate cannot establish that the victim is still alive.
now = now + 2
open, current, plate = false, "Creature-1", "Creature-3"
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
event(success, "player", nil, 921)
current, open = "Creature-2", true
event("LOOT_READY")
event("LOOT_SLOT_CLEARED", 1)
event("CHAT_MSG_MONEY", "You loot 22 Copper.")
event("LOOT_CLOSED")
now = now + 0.4
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 530 and review.shown)
review.scripts.OnClick(review, "RightButton")
open, current, plate = false, "Creature-1", "Creature-1"
function GetLootSlotInfo() return 123, "9 Copper", 0 end
local function pocket()
    open = false
    event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
    event(success, "player", nil, 921)
    open = true
    event("LOOT_READY")
end
-- No CHAT_MSG_MONEY event. A duplicate close and late receipt must be inert.
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 539 and not subscriptions.CHAT_MSG_MONEY)
event("LOOT_CLOSED")
event("CHAT_MSG_MONEY", "You loot 9 Copper")
assert(ledger.lifetimeCopper == 539)
-- Uncollected coin, wrong slot, and normal corpse remain excluded.
pocket()
event("LOOT_CLOSED")
pocket()
event("LOOT_SLOT_CLEARED", 2)
event("LOOT_CLOSED")
dead = true
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 539)
-- Stealth belongs to the send event. Attacking before success or payment is OK.
local stealth, reads = true, 0
function IsStealthed() reads = reads + 1 return stealth end
local sent = "UNIT_SPELLCAST_SENT"
dead, open = false, false
event(sent, "player", nil, nil, 921)
stealth = false
now = now + 1
event(success, "player", nil, 921)
event("LOOT_CLOSED")
now = now + 1.5
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(reads == 1 and ledger.lifetimeCopper == 548 and not review.shown)
-- Gaining stealth after sending cannot qualify. Nor can an unavailable read.
now = now + 2
for i=1,3 do
    stealth = i == 2
    if i == 3 then IsStealthed = function() error("synthetic restriction") end end
    event(sent, "player", nil, nil, 921)
    stealth = true
    event(success, "player", nil, 921)
    if i == 2 then now = now + 1.51 end
    event("CHAT_MSG_MONEY", "You loot 9 Copper.")
    now = now + 0.4
    scripts.OnUpdate()
    assert(review.shown and ledger.lifetimeCopper == 548)
    review.scripts.OnClick(review, "RightButton")
end
function IsStealthed() return true end
-- No success, no automatic credit.
event(sent, "player", nil, nil, 921)
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
now = now + 3
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 548 and not review.shown)
-- Receipt can arrive before LOOT_READY. Inspect the snapshot for conflicts.
for _, conflict in ipairs({"other", "multiple", "amount"}) do
    open = false
    event(sent, "player", nil, nil, 921)
    event(success, "player", nil, 921)
    open = true
    source = conflict == "other" and "Creature-2" or nil
    GetNumLootItems = function() return open and (conflict == "multiple" and 2 or 1) or 0 end
    event("CHAT_MSG_MONEY", "You loot 10 Copper.")
    assert(ledger.lifetimeCopper == 548 and not subscriptions.CHAT_MSG_MONEY)
end
source = "Creature-1"
pocket()
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 548)
event("LOOT_SLOT_CLEARED", 1)
assert(ledger.lifetimeCopper == 557)
-- Exercise the normal credit path with distinct amounts, including a repeat.
open = false
for _, amount in ipairs({12, 31, 31, 88, 14}) do
    now = now + 2
    event(sent, "player", nil, nil, 921)
    event(success, "player", nil, 921)
    event("CHAT_MSG_MONEY", "You loot " .. amount .. " Copper.")
    assert(ledger.recentCopper[1] == amount and #ledger.recentCopper == 4)
end
assert(ledger.lifetimeCopper == 733)
assert(widget.text.value == "0g 7s 33c")
for i, amount in ipairs({14,88,31,31}) do
    assert(ledger.recentCopper[i] == amount)
    assert(widget.rows[i].value == "+0g 0s " .. amount .. "c")
end
event("CHAT_MSG_MONEY", "You loot 20 Copper.")
assert(ledger.recentCopper[1] == 14 and ledger.lifetimeCopper == 733)
-- The same pickup can be followed by another success and a complete
-- loot snapshot. Neither the total nor the displayed history should move.
function GetNumLootItems() return open and 1 or 0 end
local function replayLoot(castKey)
    open = true
    event(success, "player", castKey, 921)
    event("LOOT_READY")
    event("LOOT_SLOT_CLEARED", 1)
    event("CHAT_MSG_MONEY", "You loot 9 Copper.")
    event("LOOT_CLOSED")
    open = false
end
event(sent, "player", nil, nil, 921)
replayLoot("Cast-test-1")
assert(ledger.lifetimeCopper == 742)
replayLoot(nil)
now = now + 1
replayLoot("Cast-test-1")
assert(ledger.lifetimeCopper == 742 and not subscriptions.CHAT_MSG_MONEY)
assert(widget.rows[1].value == "+0g 0s 9c" and widget.rows[1].green > widget.rows[1].red)
assert(widget.rows[2].value == "+0g 0s 14c" and widget.rows[2].green == widget.rows[2].red)
-- Another macro press with a different cast marker repeats the same loot.
event(sent, "player", nil, nil, 921)
replayLoot("Cast-test-repeat")
assert(ledger.lifetimeCopper == 742 and ledger.recentCopper[2] == 14)
-- Distinct verified NPCs paying the same amount are legitimate, even when rapid.
current, source = "Creature-2", "Creature-2"
event(sent, "player", nil, nil, 921)
replayLoot("Cast-test-2")
assert(ledger.lifetimeCopper == 751 and ledger.recentCopper[3] == 14)
assert(ledger.recentCopper[1] == 9 and ledger.recentCopper[2] == 9)
-- The first pickup settles on slot clear/close alone. Its delayed receipt
-- arrives after the macro has already selected another NPC.
current, source = "Creature-3", "Creature-3"
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
open = false
now = now + 0.08
current = "Creature-4"
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-test-4", 921)
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 760 and ledger.recentCopper[4] == 14)
event("CHAT_MSG_MONEY", "You loot 17 Copper.")
assert(ledger.lifetimeCopper == 777 and ledger.recentCopper[1] == 17)
assert(widget.rows[2].value == "+0g 0s 9c")
-- Two rapid presses with no loot window and just one personal payment.
now = now + 0.12
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-test-5", 921)
event("CHAT_MSG_MONEY", "You loot 17 Copper.")
assert(ledger.lifetimeCopper == 777 and ledger.recentCopper[2] == 9)
now = now + 2.1
scripts.OnUpdate()
assert(not review.shown and not subscriptions.CHAT_MSG_MONEY)
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-test-6", 921)
event("CHAT_MSG_MONEY", "You loot 17 Copper.")
assert(ledger.lifetimeCopper == 794)
-- The verified window can close before the coin message, without a slot clear.
now = now + 2
source = current
pocket()
open = false
event("LOOT_CLOSED")
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 794 and subscriptions.CHAT_MSG_MONEY)
now = now + 0.2
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 803 and not subscriptions.CHAT_MSG_MONEY)
-- A new loot window invalidates the old match, including before LOOT_READY.
for _, lootEvent in ipairs({"LOOT_READY", "CHAT_MSG_MONEY"}) do
    now = now + 2
    pocket()
    open = false
    event("LOOT_CLOSED")
    open = true
    event(lootEvent, "You loot 9 Copper.")
    event("CHAT_MSG_MONEY", "You loot 9 Copper.")
    assert(ledger.lifetimeCopper == 803 and not subscriptions.CHAT_MSG_MONEY)
end
-- No coin receipt or slot clear. Compare only a verified offer against a
-- short-lived synthetic wallet change.
local balance, balanceReads = 10000, 0
function GetMoney() balanceReads = balanceReads + 1 return balance end
now = now + 2
pocket()
assert(balanceReads == 1)
open = false
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 803 and balanceReads == 2)
balance = balance + 9
now = now + 0.1
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 812 and not subscriptions.CHAT_MSG_MONEY)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 812 and balanceReads == 3)
-- The balance can increase before auto-loot exposes its first slot snapshot.
now = now + 2
open = false
event(sent, "player", nil, nil, 921)
event(success, "player", nil, 921)
balance = balance + 9
open = true
event("LOOT_READY")
-- The old slot is still exposed when the client dispatches the close.
event("LOOT_CLOSED")
open = false
assert(ledger.lifetimeCopper == 821 and not subscriptions.CHAT_MSG_MONEY)
-- An unchanged, mismatched, or stale balance never credits the offer.
for _, scenario in ipairs({"unchanged", "wrong", "stale", "newWindow"}) do
    now = now + 2
    pocket()
    if scenario == "stale" then now = now + 1.6 end
    if scenario == "wrong" then balance = balance + 8 end
    if scenario == "stale" then balance = balance + 9 end
    open = false
    event("LOOT_CLOSED")
    if scenario == "newWindow" then
        open = true
        event("LOOT_READY")
        balance = balance + 9
    end
    now = now + 0.5
    if scripts.OnUpdate then scripts.OnUpdate() end
    assert(ledger.lifetimeCopper == 821)
end
assert(not ledger.walletBefore and not ledger.walletUntil and not ledger.walletVerified)
print("Ledger synthetic event tests passed")
