-- Synthetic WoW event adapter. No game client, saved files or chat history.
local addon = {db = {ledger = {visible = true, enabled = true, lifetimeCopper = 0, recentCopper = {},
    lifetimeVendorCopper = 0, recentVendorCopper = {}}}}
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
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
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
function IsStealthed() return false end
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 548)
event("LOOT_SLOT_CLEARED", 1)
assert(ledger.lifetimeCopper == 557)
function IsStealthed() return true end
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
function IsStealthed() return false end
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

-- A party receipt cannot validate a coincidentally matching wallet change.
now = now + 2
pocket()
balance = balance + 9
event("CHAT_MSG_MONEY", "Your share of the loot is 9 Copper.")
open = false
event("LOOT_CLOSED")
now = now + 0.5
scripts.OnUpdate()
assert(not review.shown and ledger.lifetimeCopper == 821)

-- Forever can keep loot sources readable while hiding unit identity in an instance.
local secret = setmetatable({}, {__index = function() error("synthetic restricted GUID") end})
function issecretvalue(value) return value == secret end
function UnitGUID() return secret end
function UnitTokenFromGUID() return nil end
now = now + 2
pocket()
event("CHAT_MSG_MONEY", secret)
event("CHAT_MSG_MONEY", "Your share of the loot is 9 Copper.")
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
event("LOOT_CLOSED")
assert(review.shown and ledger.lifetimeCopper == 821 and not subscriptions.CHAT_MSG_MONEY)
review.scripts.OnClick(review, "LeftButton")
review.scripts.OnClick(review, "LeftButton")
assert(not review.shown and ledger.lifetimeCopper == 830 and ledger.recentCopper[1] == 9)
assert(widget.rows[1].value == "+0g 0s 9c")

-- A close without a receipt or slot clear can reach review if the balance
-- changes by exactly the amount offered by a readable creature source.
function UnitGUID() error("synthetic instance restriction") end
now = now + 2
pocket()
event("UNIT_SPELLCAST_SENT", "player", nil, nil, 921)
event(success, "player", "Cast-review-overlap", 921)
balance = balance + 9
open = false
event("LOOT_CLOSED")
assert(review.shown and ledger.lifetimeCopper == 830 and not subscriptions.LOOT_CLOSED)
review.scripts.OnClick(review, "RightButton")

-- A hidden source, wrong delta, or group receipt cannot use this fallback.
for _, scenario in ipairs({"hidden", "mismatch", "share"}) do
    source = scenario == "hidden" and secret or "Creature-1"
    now = now + 2
    pocket()
    balance = balance + (scenario == "mismatch" and 8 or 9)
    if scenario == "share" then event("CHAT_MSG_MONEY", "Your share of the loot is 9 Copper.") end
    open = false
    event("LOOT_CLOSED")
    now = now + 0.5
    if scripts.OnUpdate then scripts.OnUpdate() end
    assert(not review.shown and ledger.lifetimeCopper == 830)
end
source = "Creature-1"

-- A readable personal receipt without a slot still requires confirmation.
now, open = now + 2, false
event(sent, "player", nil, nil, 921)
event(success, "player", nil, 921)
event("CHAT_MSG_MONEY", "You loot 11 Copper.")
now = now + 0.4
scripts.OnUpdate()
assert(review.shown and ledger.lifetimeCopper == 830)
review.scripts.OnClick(review, "RightButton")
assert(not review.shown and ledger.lifetimeCopper == 830)

-- A restricted unit classification cannot cancel an otherwise valid attempt
-- or permit reading the unit's GUID. A collected slot goes to manual review.
function UnitIsPlayer() error("synthetic classification restriction") end
local guidReads = 0
function UnitGUID() guidReads = guidReads + 1 return "Creature-1" end
now = now + 2
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(guidReads == 0 and review.shown and ledger.lifetimeCopper == 830)
review.scripts.OnClick(review, "RightButton")
function UnitIsPlayer() return false end
current, source = "Creature-1", "Creature-1"

-- The group window closes while the client still exposes its slot count.
-- Its receipts and clears are ignored, and the next open can be matched.
now, open = now + 2, true
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-overlap", 921)
event("LOOT_READY")
event("LOOT_SLOT_CLEARED", 1)
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
event("LOOT_CLOSED")
scripts.OnUpdate()
assert(not review.shown and ledger.lifetimeCopper == 830 and subscriptions.LOOT_OPENED)
event("LOOT_OPENED")
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 839 and not subscriptions.LOOT_OPENED)

-- A later success cannot confirm a slot from an older provisional attempt.
now, open = now + 2, false
event(sent, "player", nil, nil, 921)
open = true
event("LOOT_READY")
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-second-send", 921)
event("LOOT_SLOT_CLEARED", 1)
open = false
event("LOOT_CLOSED")
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
now = now + 0.4
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 839 and not review.shown)

-- An unavailable read can recover when the loot snapshot becomes readable.
now, open = now + 2, false
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-recovery", 921)
function GetNumLootItems() return secret end
function GetLootSlotType() error("synthetic slot restriction") end
event("LOOT_READY")
assert(subscriptions.LOOT_OPENED)
function GetNumLootItems() return open and 1 or 0 end
open = true
event("LOOT_READY")
assert(subscriptions.LOOT_OPENED)
function GetLootSlotType() return 2 end
event("LOOT_SLOT_CHANGED", 1)
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 848 and not subscriptions.LOOT_OPENED)

-- A restricted source can offer a collected amount for manual review.
function GetLootSourceInfo() return secret end
now = now + 2
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 848 and review.shown)
review.scripts.OnClick(review, "RightButton")

-- A restricted count at send is not proof of an old window. Keep this
-- attempt review-only, even if a personal receipt arrives after close.
function GetNumLootItems() return secret end
now = now + 2
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-secret-count", 921)
event("LOOT_READY")
event("LOOT_CLOSED")
event("CHAT_MSG_MONEY", "You loot 12 Copper.")
now = now + 0.4
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 848 and review.shown)
review.scripts.OnClick(review, "RightButton")

-- Group shares require a loot event with an unavailable snapshot and never
-- credit automatically. Ignore a lookalike or a second split.
now = now + 2
event(sent, "player", nil, nil, 921)
event(success, "player", "Cast-share", 921)
event("CHAT_MSG_MONEY", "Your share of the loot is 99 Copper.")
event("LOOT_READY")
event("CHAT_MSG_MONEY", "Your share of the loot is 14 Copper. (guild bank)")
event("CHAT_MSG_MONEY", "Your share of the loot is 13 Copper.")
event("CHAT_MSG_MONEY", "Your share of the loot is 17 Copper.")
now = now + 0.4
scripts.OnUpdate()
assert(ledger.lifetimeCopper == 848 and review.shown)
review.scripts.OnClick(review, "LeftButton")
assert(ledger.lifetimeCopper == 861 and ledger.recentCopper[1] == 13)

assert(not addon.recordPickup(0) and not addon.recordPickup(1.5))
assert(not addon.recordPickup(9007199254740991))
assert(addon.recordPickup(125) and ledger.lifetimeCopper == 986)
assert(ledger.recentCopper[1] == 125 and not subscriptions.LOOT_SLOT_CHANGED)

-- A public mapping for the exact loot source can verify a living target
-- even when reading that target's GUID directly is restricted.
function GetNumLootItems() return open and 1 or 0 end
function GetLootSourceInfo() return source, 0 end
function UnitGUID() return secret end
local mappedUnit = "target"
function UnitTokenFromGUID(id) assert(id == source) return mappedUnit end
now = now + 2
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 995 and not review.shown)

-- Retry the source at close. An exact balance change can count automatically
-- once the mapping becomes available, even without a slot clear or receipt.
now, mappedUnit = now + 2, nil
pocket()
open, mappedUnit = false, "target"
balance = balance + 9
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1004 and not review.shown)

-- A mapping cannot promote a corpse to a verified living source.
now, dead = now + 2, true
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1004 and not review.shown)

-- A fresh Pick Pocket coin slot can count immediately if the player is still
-- stealthed at collection, even when the exact creature's live token is hidden.
function IsStealthed() return true end
now, dead, mappedUnit = now + 2, false, nil
pocket()
event("LOOT_SLOT_CLEARED", 1)
assert(ledger.lifetimeCopper == 1013 and not review.shown)
event("LOOT_CLOSED")
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 1013)

-- An exact receipt or exact balance change can supply the collection proof.
now = now + 2
pocket()
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 1022 and not review.shown)
now = now + 2
pocket()
open = false
balance = balance + 9
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1031 and not review.shown)

-- Stealth alone does not count unrelated loot or coins from a known corpse.
now, dead, mappedUnit = now + 2, true, "target"
event("LOOT_READY")
event("CHAT_MSG_MONEY", "You loot 9 Copper.")
assert(ledger.lifetimeCopper == 1031)
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1031 and not review.shown)

-- Collection can arrive before success. Keep the amount provisional until
-- that same attempt is confirmed and ignore later duplicate notifications.
now, open, dead, mappedUnit = now + 2, false, false, nil
event(sent, "player", nil, nil, 921)
open = true
event("LOOT_READY")
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1031)
event(success, "player", "Cast-stealth-before-success", 921)
assert(ledger.lifetimeCopper == 1040 and not subscriptions.LOOT_CLOSED)

-- Pick Pocket loot can pay coins immediately, then clear the item slots.
-- Use each item's stack size, skip uncollected/different-source slots, and
-- attach delayed prices to the correct row even after another pickup.
local loot
Enum.LootSlotType.Item = 1
function GetNumLootItems() return open and #loot or 0 end
function GetLootSlotType(index) return loot[index].id and 1 or 2 end
function GetLootSlotInfo(index)
    local slot = loot[index]
    return nil, slot.label, slot.quantity
end
function GetLootSourceInfo(index) return loot[index].source or source, 0 end
function GetLootSlotLink(index) return ("|Hitem:%d|h[synthetic item]|h"):format(loot[index].id) end
local vendorPrices, priceReads, callbacks = {[701]=12, [705]=5}, {}, {}
C_Item = {GetItemInfo = function(id)
    priceReads[id] = (priceReads[id] or 0) + 1
    return unpack({[11]=vendorPrices[id]}, 1, 11)
end}
Item = {CreateFromItemID = function(_, id)
    return {ContinueOnItemLoad = function(_, callback) callbacks[id] = callback end}
end}
mappedUnit = "target"
loot = {{label="1 Copper"}, {id=701, quantity=4}, {id=702, quantity=3},
    {id=703, quantity=1, source="Creature-89"}, {id=704, quantity=1}}
now = now + 2
pocket()
event("LOOT_SLOT_CLEARED", 1)
assert(ledger.lifetimeCopper == 1041 and ledger.recentVendorCopper[1] == 0)
loot[2].quantity = 2
event("LOOT_SLOT_CHANGED", 2)
event("LOOT_SLOT_CLEARED", 2)
event("LOOT_SLOT_CLEARED", 2)
event("LOOT_SLOT_CLEARED", 3)
event("LOOT_SLOT_CLEARED", 4)
event("LOOT_CLOSED")
assert(ledger.lifetimeVendorCopper == 24 and ledger.recentVendorCopper[1] == 24)
assert(priceReads[701] == 1 and not priceReads[703] and not priceReads[704])
assert(widget.rows[1].value == "+0g 0s 1c (+0g 0s 24c)")

-- An item-only pickup still gets a row. A late price for the previous pickup
-- changes that older row and the vendor total, leaving the coin total intact.
loot = {{id=705, quantity=2}}
now = now + 2
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeCopper == 1041 and ledger.recentCopper[1] == 0)
assert(ledger.recentVendorCopper[1] == 10 and ledger.lifetimeVendorCopper == 34)
assert(widget.rows[1].value == "(+0g 0s 10c)")
vendorPrices[702] = 7
callbacks[702]()
assert(ledger.lifetimeCopper == 1041 and ledger.lifetimeVendorCopper == 55)
assert(ledger.recentVendorCopper[1] == 10 and ledger.recentVendorCopper[2] == 45)

-- A failed cast and a normal corpse cannot record an item value.
now, open = now + 2, false
event(sent, "player", nil, nil, 921)
open = true
event("LOOT_READY")
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
now = now + 0.6
scripts.OnUpdate()
assert(ledger.lifetimeVendorCopper == 55)
now, dead = now + 2, true
pocket()
event("LOOT_SLOT_CLEARED", 1)
event("LOOT_CLOSED")
assert(ledger.lifetimeVendorCopper == 55)
print("Ledger synthetic event tests passed")
