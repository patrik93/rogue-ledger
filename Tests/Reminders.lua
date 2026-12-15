-- Synthetic player flags, inventory slots and frames only.
local addon, clock, border, shown = {}, nil, 0, 0
GameTooltip = {IsOwned=function() return false end}
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
local flags, weapons, hands = {}, {[16]=101, [17]=102}, {}
function UnitIsDeadOrGhost(unit) assert(unit == "player") return flags.dead end
function IsMounted() return flags.mounted end
function IsResting() return flags.resting end
function InCombatLockdown() return flags.combat end
function IsShiftKeyDown() return flags.shift end
function IsAltKeyDown() return false end
function IsControlKeyDown() return false end
function SpellIsTargeting() return flags.targeting end
local banners = {}
local function noop() end
local methods = {SetSize=noop, SetHeight=noop, SetPoint=noop, SetFrameStrata=noop, SetColorTexture=noop,
    SetAllPoints=noop, SetWidth=noop, SetJustifyH=noop, SetTexture=noop, SetDesaturated=noop, Hide=noop,
    RegisterForClicks=noop, SetHighlightTexture=noop, RegisterForDrag=noop,
    SetMovable=noop, SetClampedToScreen=noop, ClearAllPoints=noop,
    StartMoving=noop, StopMovingOrSizing=noop, SetTextColor=noop}
UIParent = {GetCenter=function() return 100,100 end}
function methods:GetCenter() return 120,140 end
function methods:SetPoint(_, relative) self.relative = relative end
function methods:SetText(text) self.text = text end
function methods:SetAttribute(key, value) self.attrs[key] = value end
function methods:SetShown(value) self.visible = value end
function methods:IsVisible() return self.visible and self.notice.visible end
function methods:SetScript(key, fn) self[key] = fn end
function methods:Show() self.visible = true shown = shown + 1 end
function methods:Hide() self.visible = false end
function methods:SetFrameStrata(strata)
    assert(strata == "LOW")
    if self.slot then banners[#banners+1] = self end
end
function CreateFrame(kind, _, parent, template)
    if kind == "Button" and template == "InsecureActionButtonTemplate" then
        assert(not flags.combat and template == "InsecureActionButtonTemplate")
        assert(parent.slot == 16 or parent.slot == 17 or parent.slot == nil)
    end
    local frame = setmetatable({attrs={}}, {__index=methods})
    if template == "UIPanelCloseButton" then parent.close = frame end
    if kind == "Frame" then frame.parent = parent end
    clock = clock or frame
    return frame
end
methods.CreateTexture, methods.CreateFontString = CreateFrame, CreateFrame
C_Item = {GetItemIconByID=function(id) return id end, GetItemNameByID=function() return "Test" end}
local stock = {[6947]=2, [6949]=5, [12404]=4, [2862]=1}
C_Item.GetItemCount = function(id) return stock[id] or 0 end
C_Item.IsUsableItem = function() return true end
for _, file in ipairs({"Database", "Poisons", "Layout", "Actions", "Reminders"}) do
    assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
end
addon.db = addon.prepareDatabase(nil)
addon.weaponID = function(slot) return weapons[slot], flags.kind or "sharp" end
addon.readHand = function(slot) return hands[slot] end
addon.setReminderBorder = function(level) border = level end
local function tick() clock:OnUpdate(0.5) end
local function click(index, slot, expected)
    local b = banners[index].action
    assert(b.attrs["target-slot"] == slot)
    b:PreClick()
    if expected then
        assert(b.attrs.type == "item" and b.attrs.item == "item:" .. expected)
    else
        assert(not b.attrs.type and not b.attrs.item)
    end
    b:PostClick()
    assert(not b.attrs.type and not b.attrs.item)
end
local bare = {state="bare"}
local poison = {state="poison", item=6947, seconds=400, charges=3}
local stone = {state="stone", item=12404, seconds=250}
for seconds, expected in pairs({[301]=0,[300]=1,[61]=1,[60]=2,[59]=2,[1]=2}) do
    local level, alert = addon.reminderDisplay(16, 101, {state="poison",seconds=seconds})
    assert(level == expected and alert == expected)
end
local originalResting = IsResting
IsResting = nil
assert(addon.remindersAllowed(16, 101))
IsResting = function() error("synthetic restriction") end
local level, alert, reason = addon.reminderDisplay(16, 101, poison)
assert(level == 2 and alert == 0 and reason == "player state unavailable")
IsResting = originalResting
hands[16], hands[17] = bare, bare
stock[6947], stock[6949] = nil, nil
addon.setReminders(true)
tick()
assert(shown == 0 and border == 2)
stock[6947], stock[6949] = 2, 5
assert(select(4, addon.reminderDisplay(16, 101, bare)) == "Missing")
assert(addon.reminderDisplay(16, 102, bare) == 0)
assert(addon.reminderDisplay(16, 101, {state="unknown"}) == 0)
hands[16] = {state="bare"}
addon.db.reminders.missing = false
hands[17] = stone
tick()
assert(border == 1)
hands[16] = poison
tick()
assert(border == 2)
hands[16] = bare
tick()
hands[16] = stone
tick()
assert(shown == 0)
hands[16] = poison
tick()
hands[16], hands[17] = bare, bare
tick()
assert(shown == 0)
addon.db.reminders.missing = true
tick()
assert(shown == 2 and border == 2)
click(1, 16, 6947)
click(2, 17, 12404)
for _, flag in ipairs({"combat", "shift", "targeting", "mounted"}) do
    flags[flag] = true
    click(1, 16, nil)
    flags[flag] = false
end
weapons[16] = 999
click(1, 16, nil)
weapons[16] = 101
hands[16] = poison
click(1, 16, nil)
hands[16] = bare
flags.kind = "blunt"
click(2, 17, nil)
flags.kind = nil
stock[6947] = 0
click(1, 16, nil)
addon.updateReminderAction(banners[1])
assert(banners[1].hint.text == "Out of stock" and not banners[1].action.visible)
stock[6947] = 2
addon.updateReminderAction(banners[1])
click(1, 16, 6947)
for i=1,15 do tick() end
assert(shown == 2 and border == 2)
assert(banners[1].visible and banners[2].visible)
clock:OnUpdate(112)
assert(banners[1].visible and banners[2].visible)
tick()
assert(not banners[1].visible and not banners[2].visible)
assert(select(4, addon.reminderDisplay(17, 102, bare)) == "Expired")
assert(addon.reminderDisplay(17, 102, stone) == 1)
addon.db.reminders.missing = false
tick()
assert(border == 0)
addon.db.reminders.combat = true
for _, key in ipairs({"combat", "dead", "mounted", "resting"}) do
    hands[16] = poison
    tick()
    flags[key] = true
    tick()
    local color, highlight, muted = addon.reminderDisplay(16, 101, poison)
    assert(color == 2 and highlight == 0 and muted)
    assert(border == 0)
    hands[16], flags[key] = bare, false
    tick()
    tick()
    assert(shown == 2)
end
for _, replacement in ipairs({false, 103}) do
    weapons[16], hands[16] = 101, poison
    tick()
    weapons[16], hands[16] = replacement, bare
    tick()
    tick()
    assert(shown == 2)
end
addon.db.reminders.main = false
hands[16] = poison
tick()
assert(border == 0)
addon.db.reminders.main = true
for _, seconds in ipairs({30,60,300,0}) do
    addon.db.reminders.bannerSeconds = seconds
    hands[16], hands[17] = poison, stone
    tick()
    hands[16], hands[17] = bare, bare
    tick()
    tick()
    assert(banners[1].visible and banners[2].visible)
    hands[16] = stone
    tick()
    assert(not banners[1].visible and banners[2].visible)
    flags.mounted = true
    tick()
    assert(not banners[2].visible)
    clock:OnUpdate(600)
    flags.mounted = false
    tick()
    assert(banners[2].visible)
    if seconds > 0 then
        clock:OnUpdate(seconds - 1)
        assert(banners[2].visible)
        tick()
    else
        clock:OnUpdate(3600)
        assert(banners[2].visible)
        hands[17] = poison
        tick()
    end
    assert(not banners[2].visible)
end
addon.resetReminder(16)
local fresh = {state="poison", item=6947, seconds=800}
local stacked = {state="poison", item=6947, seconds=800, stone={state="stone", item=2862, seconds=45}}
hands[16], hands[17] = stacked, fresh
tick()
assert(border == 2)
hands[16] = fresh
tick()
tick()
assert(border == 0 and banners[3].visible)
click(3, 16, 2862)
hands[16] = stacked
click(3, 16, nil)
tick()
assert(not banners[3].visible)
addon.db.reminders.wellFed = false
addon.setReminders(false)
assert(not clock.OnUpdate and border == 0)

-- Simulate loading the addon again with no volatile frames or per-hand state.
local function reload(saved)
    banners, clock, shown = {}, nil, 0
    addon.db = addon.prepareDatabase(saved)
    assert(loadfile("RogueLedger/Reminders.lua"))("RogueLedger", addon)
    addon.setReminders(true)
    tick()
    tick()
end
weapons[16], weapons[17] = 101, 102
hands[16], hands[17] = stacked, stacked
reload(nil)
assert(shown == 0)
local saved = addon.db
assert(saved.reminders.mainCoatings.poison == 6947 and saved.reminders.offCoatings.stone == 2862)
hands[16], hands[17] = bare, bare
reload(saved)
assert(shown == 4)
click(1, 16, 6947)
click(2, 16, 2862)
click(3, 17, 6947)
click(4, 17, 2862)
local grip = banners[1].parent.grip
assert(grip.visible and grip.relative == banners[2])
grip:OnDragStart()
grip:OnDragStop()
stock[6947] = 0
tick()
banners[1].close:OnClick()
tick()
assert(not banners[1].visible and banners[2].visible and banners[3].visible)
assert(grip.relative == banners[2])
flags.mounted = true
tick()
assert(not grip.visible)
flags.mounted = false
tick()
assert(grip.visible and grip.relative == banners[2])
reload(addon.db)
assert(shown == 3 and addon.db.positions.alerts.x == 20 and addon.db.positions.alerts.y == 40)
assert(addon.db.reminders.mainDismissed.poison == 101)
stock[6947] = 2
hands[16] = stacked
tick()
assert(not addon.db.reminders.mainDismissed.poison)
hands[16] = bare
reload(addon.db)
assert(shown == 4)
hands[16] = poison
tick()
assert(not banners[1].visible and banners[2].visible)
flags.mounted = true
reload(addon.db)
assert(shown == 0)
flags.mounted = false
tick()
tick()
assert(shown == 3)
click(1, 16, 2862)
-- The first upgrade has no remembered items. Offer available choices only.
hands[16], hands[17] = bare, bare
local legacy = addon.prepareDatabase(nil)
legacy.stones.enabled = true
reload(legacy)
assert(shown == 4 and banners[1].suggested and banners[2].suggested)
click(1, 16, 6949)
click(2, 16, 12404)
assert(not addon.db.reminders.mainCoatings)
grip = banners[1].parent.grip
for _, index in ipairs({2,4,1,3}) do
    assert(grip.visible and grip.relative == banners[index])
    banners[index].close:OnClick()
end
assert(not grip.visible)

-- Food tracking runs even with the poison module off. Only the player's
-- localized Well Fed aura is requested.
local now, city, aura = 100, true, nil
local foodText, foodLevel, foodBanner
function GetTime() return now end
C_Map = {GetBestMapForUnit=function(unit) assert(unit == "player") return city and 1453 or 1436 end}
function GetRealZoneText() return city and "Stormwind City" or "Westfall" end
C_Spell = {GetSpellName=function(id) assert(id == 19709) return "Test Well Fed" end}
C_UnitAuras = {GetAuraDataBySpellName=function(unit, name, filter)
    assert(unit == "player" and name == "Test Well Fed" and filter == "HELPFUL")
    return aura
end}
local setFoodStatus = addon.setFoodStatus
function addon.setFoodStatus(icon, text, level)
    foodText, foodLevel = text, level
    setFoodStatus(icon, text, level)
end
assert(loadfile("RogueLedger/Restock.lua"))("RogueLedger", addon)
local create = CreateFrame
function CreateFrame(kind, name, parent, template)
    local frame = create(kind, name, parent, template)
    if kind == "Frame" and parent and parent.grip and not frame.slot then foodBanner = frame end
    return frame
end
addon.db = addon.prepareDatabase(nil)
addon.db.poisons.enabled = false
addon.setReminders(false)
tick()
tick()
assert(not foodText and not foodBanner and border == 0)
city = false
tick()
assert(not foodBanner)
tick()
assert(foodBanner.visible and foodText == "Missing" and border == 2 and foodBanner.food)
assert(not foodBanner.food.attrs["target-slot"])
city = true
tick()
assert(not foodText and not foodBanner.visible and border == 0)
city = false
tick()
tick()
assert(foodBanner.visible)
foodBanner.close:OnClick()
tick()
assert(not foodBanner.visible and addon.prepareDatabase(addon.db).reminders.wellFedDismissed)
aura = {expirationTime=now + 90, unused="SYNTHETIC"}
tick()
assert(foodText == "01:30" and foodLevel == 1 and not addon.db.reminders.wellFedDismissed)
now = now + 31
tick()
assert(foodText == "00:59" and foodLevel == 2)
city = true
tick()
assert(foodLevel == 0 and border == 0)
aura = nil
tick()
tick()
assert(not foodBanner.visible and not foodText)
city = false
tick()
tick()
assert(foodBanner.visible and foodText == "Expired")
addon.db.reminders.bannerSeconds = 30
clock:OnUpdate(31)
tick()
assert(not foodBanner.visible and foodText == "Expired")
addon.db.reminders.bannerSeconds = 0
city = true
tick()
city = false
tick()
tick()
clock:OnUpdate(301)
tick()
assert(foodBanner.visible)
aura = {expirationTime = now + 900}
tick()
assert(not foodBanner.visible and foodText == "15:00")
addon.db.reminders.wellFed = false
addon.setReminders(false)
assert(not foodText and not foodBanner.visible and not clock.OnUpdate)
print("Reminder checks passed")
