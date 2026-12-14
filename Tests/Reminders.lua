-- Synthetic player flags, inventory slots and frames only.
local addon, clock, border, shown = {}, nil, 0, 0
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
local flags, weapons, hands = {}, {[16]=101, [17]=102}, {}
function UnitIsDeadOrGhost(unit) assert(unit == "player") return flags.dead end
function IsMounted() return flags.mounted end
function IsResting() return flags.resting end
function InCombatLockdown() return flags.combat end
local banners = {}
local function noop() end
local methods = {SetSize=noop, SetPoint=noop, SetFrameStrata=noop, SetColorTexture=noop,
    SetAllPoints=noop, SetText=noop, SetTexture=noop, Hide=noop}
function methods:SetScript(key, fn) self[key] = fn end
function methods:Show() self.visible = true shown = shown + 1 end
function methods:Hide() self.visible = false end
function methods:SetFrameStrata() banners[#banners+1] = self end
function CreateFrame()
    local frame = setmetatable({}, {__index=methods})
    clock = clock or frame
    return frame
end
methods.CreateTexture, methods.CreateFontString = CreateFrame, CreateFrame
C_Item = {GetItemIconByID=function(id) return id end, GetItemNameByID=function() return "Test" end}
for _, file in ipairs({"Database", "Poisons", "Reminders"}) do
    assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
end
addon.db = addon.prepareDatabase(nil)
addon.weaponID = function(slot) return weapons[slot] end
addon.readHand = function(slot) return hands[slot] end
addon.setReminderBorder = function(level) border = level end
local function tick() clock:OnUpdate(0.5) end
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
addon.setReminders(true)
tick()
assert(shown == 0 and border == 2)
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
hands[16] = stacked
tick()
assert(not banners[3].visible)
addon.setReminders(false)
assert(not clock.OnUpdate and border == 0)
print("Reminder checks passed")
