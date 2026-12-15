-- Synthetic UI controls. Verify all 32 combinations against both hands.
local addon = {}
local checks, rows, all = {}, {}
local durations = {}
local optionsStrata, optionsLevel
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
UIParent = {}
GameTooltip = {IsOwned = function() return false end}
C_Item = {GetItemIconByID = function(id) return id end}
local function noop() end
local methods = {}
for _, key in ipairs({"SetSize", "SetWidth", "SetFrameStrata", "SetClampedToScreen",
    "SetMovable", "EnableMouse", "RegisterForDrag", "SetColorTexture", "SetTexture",
    "SetAllPoints", "SetHitRectInsets", "SetTextColor", "ClearAllPoints", "RegisterEvent", "SetJustifyH",
    "RegisterForClicks", "SetHighlightTexture"}) do
    methods[key] = noop
end
function methods:SetScript(key, fn) self[key] = fn end
function methods:SetFrameStrata(strata) optionsStrata = strata end
function methods:GetFrameLevel() return 1 end
function methods:SetFrameLevel(level) optionsLevel = level end
function methods:SetPoint(_, x) self.x = x end
function methods:SetShown(value) self.shown = value end
function methods:Show() self.shown = true end
function methods:IsShown() return self.shown end
function methods:SetText(text)
    self.text = text
    if text == "All poisons" then all = self end
    if text == "Until reapply" or text:match("^%d+s$") then durations[text] = self end
end
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:SetTextColor(r,g,b) self.green = g end
function methods:SetChecked(value) self.checked = value end
function methods:GetChecked() return self.checked end
function CreateFrame(kind)
    local frame = setmetatable({shown=true}, {__index = methods})
    if kind == "CheckButton" then checks[#checks+1] = frame end
    return frame
end
function methods:CreateTexture() return CreateFrame("Texture") end
function methods:CreateFontString() return CreateFrame("Font") end
function InCombatLockdown() return false end
for _, file in ipairs({"Database", "Poisons", "Actions", "Reminders", "Frames"}) do
    assert(loadfile("RogueLedger/" .. file .. ".lua"))("RogueLedger", addon)
end
addon.db = addon.prepareDatabase(nil)
addon.sharedPanel, addon.drag = noop, noop
addon.setReminderBorder, addon.setFoodStatus = noop, noop
UnitIsDeadOrGhost, IsMounted, IsResting = noop, noop, noop
addon.sectionWidth = function(_, width) addon.width = width end
addon.readHand = function() return {state="bare"} end
addon.weaponID = function(slot) return slot end
addon.bestRank = function(family) return family[1], 1, true end
function addon.createPoisonButton(parent, family, i)
    rows[parent.slot] = parent
    local b = CreateFrame("Button")
    b.family, b.slot = family, parent.slot
    return b
end
function addon.paintPoison(button, _, slot, rank)
    assert(button.shown and button.slot == slot and button.family[1] == rank.id)
end
addon.setPoisonDisplay(true)
addon.toggleOptions()
assert(optionsStrata == "LOW" and optionsLevel == 11)
assert(#checks == 18 and checks[15].checked and checks[18].checked and addon.width == 176)
assert(checks[1].x < 324 and checks[6].x < 324 and checks[8].x > 324 and checks[17].x > 324)
local icon, startup = checks[16], checks[17]
assert(not icon.checked and startup.checked)
checks[18]:SetChecked(false)
checks[18]:OnClick()
assert(not addon.prepareDatabase(addon.db).reminders.wellFed)
function addon.setMinimapMode(enabled, open)
    assert(open)
    addon.db.minimap = enabled
    if not enabled then addon.db.showOnLogin = true end
    addon.syncDisplayOptions()
end
startup:SetChecked(false)
startup:OnClick()
assert(icon.checked and not addon.prepareDatabase(addon.db).showOnLogin)
startup:SetChecked(true)
startup:OnClick()
assert(icon.checked and addon.prepareDatabase(addon.db).showOnLogin)
startup:SetChecked(false)
startup:OnClick()
icon:SetChecked(false)
icon:OnClick()
assert(startup.checked and not addon.db.minimap)
assert(durations["120s"].enabled == false)
for _, seconds in ipairs({30,60,120,300,0}) do
    local button = durations[seconds == 0 and "Until reapply" or seconds .. "s"]
    button:OnClick()
    assert(addon.db.reminders.bannerSeconds == seconds and button.enabled == false)
    assert(addon.prepareDatabase(addon.db).reminders.bannerSeconds == seconds)
end
assert(checks[8].checked and checks[13].checked and not checks[14].checked)
checks[14]:SetChecked(true)
checks[14]:OnClick()
assert(addon.db.reminders.combat)
assert(not checks[6].checked and checks[7].checked)
for mask = 0, 31 do
    for i = 1, 5 do
        local check = checks[i]
        check:SetChecked(math.floor(mask / 2^(i-1)) % 2 == 1)
        check:OnClick()
    end
    for slot = 16, 17 do
        local previous
        for i, b in ipairs(rows[slot].buttons) do
            assert(b.shown == checks[i].checked and b.family == addon.families[i])
            if b.shown then
                assert(b.x >= 0 and b.x + 30 <= addon.width)
                assert(not previous or b.x == previous + 34)
                previous = b.x
            end
        end
    end
end
checks[1]:SetChecked(false)
checks[1]:OnClick()
all:OnClick()
for i = 1, 5 do assert(checks[i].checked) end
assert(not checks[6].checked)
assert(addon.width == 176)
addon.weaponID = function(slot) return slot, slot == 16 and "sharp" or "blunt" end
checks[6]:SetChecked(true)
checks[6]:OnClick()
assert(addon.width == 218)
assert(rows[16].stones[addon.stones[1]].shown and not rows[17].stones[addon.stones[1]].shown)
assert(rows[17].stones[addon.stones[6]].shown and not rows[16].stones[addon.stones[6]].shown)
checks[7]:SetChecked(false)
checks[7]:OnClick()
assert(addon.width == 388 and rows[16].stones[addon.stones[11]].shown)
checks[6]:SetChecked(false)
checks[6]:OnClick()
assert(addon.width == 176 and not rows[16].stones[addon.stones[1]].shown)
addon.readHand = function(slot)
    if slot == 16 then return {state="poison", item=6947, seconds=59} end
    return {state="stone", item=12404, seconds=60}
end
IsResting = function() return true end
checks[13]:OnClick()
for slot=16,17 do
    assert(rows[slot].timer.green == 0.26 and not rows[slot].highlight.shown)
    assert(rows[slot].handle.muted == "resting")
end
checks[13]:SetChecked(false)
checks[13]:OnClick()
assert(rows[16].timer.text == "! 00:59" and rows[17].timer.text:find("! 01:00", 1, true))
addon.readHand = function(slot)
    if slot == 16 then return {state="poison", item=6947, seconds=59} end
    return {state="poison", item=6947, seconds=720, stone={state="stone", item=12404, seconds=58}}
end
checks[13]:OnClick()
assert(rows[17].stoneTimer.shown and rows[17].stoneTimer.text:find("! 00:58", 1, true))
assert(rows[17].timer.text:find("12:00", 1, true) and rows[17].timer.green == 0.83)
assert(rows[17].stoneTimer.green == 0.26 and not rows[16].stoneTimer.shown)
assert(rows[16].highlight.shown and rows[17].highlight.shown)
checks[9]:SetChecked(false)
checks[9]:OnClick()
assert(not rows[16].highlight.shown and rows[16].timer.green == 0.83)
assert(rows[17].highlight.shown)
print("Poison display options passed")
