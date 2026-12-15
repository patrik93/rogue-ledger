-- Synthetic frames for display state. No live gameplay APIs.
local addon = {db = {positions = {}, minimap = false, minimapStep = 7}}
local launcher, combat, reads = nil, false, 0
local x, y = 340, 200
local function noOp() end
local methods = {
    SetSize=noOp, SetMovable=noOp, SetClampedToScreen=noOp, ClearAllPoints=noOp, SetVertexColor=noOp,
    SetPoint=noOp, SetAllPoints=noOp, SetColorTexture=noOp, SetWidth=noOp,
    SetTexture=noOp, SetFrameStrata=noOp, SetFrameLevel=noOp, RegisterForClicks=noOp,
    SetHighlightTexture=noOp, RegisterForDrag=noOp,
}
function methods:SetPoint(_, _, _, dx, dy) self.dx, self.dy = dx, dy end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:SetScript(name, fn) self[name] = fn end
function methods:CreateTexture() return setmetatable({}, {__index = methods}) end
function methods:SetShown(shown) self.shown = shown end
function methods:Show() self.shown = true end
function methods:Hide()
    self.shown = false
    if self.OnHide then self:OnHide() end
end
function CreateFrame(kind, _, parent)
    local frame = setmetatable({}, {__index = methods})
    if kind == "Button" then
        assert(parent == Minimap and not launcher)
        launcher = frame
    end
    return frame
end
local function size() return 140 end
Minimap = {GetFrameLevel=size, GetWidth=size, GetHeight=size}
function Minimap:GetCenter() return 100, 100 end
function Minimap:GetEffectiveScale() return 2 end
function GetCursorPosition()
    assert(launcher.dragging)
    reads = reads + 1
    return x, y
end
function InCombatLockdown() return combat end
addon.hideTooltip = noOp
local shifted, optionsOpened = false, false
function IsShiftKeyDown() return shifted end
function addon.toggleOptions() optionsOpened = true end
C_Item = {GetItemIconByID=function(id) assert(id == 6947) return 123 end}
GameTooltip = {IsOwned=function() return false end}
assert(loadfile("RogueLedger/Layout.lua"))("RogueLedger", addon)
addon.setMinimapMode(false)
local panel = addon.sharedPanel()
assert(panel.strata == "LOW")
assert(addon.noticeAnchor("restock", 330, 110, 365, 75).strata == "LOW")
addon.sectionWidth("poisons", 176)
assert(panel.shown and not launcher)
addon.db.showOnLogin = true
addon.setMinimapMode(true, addon.db.showOnLogin)
assert(launcher.shown and panel.shown)
assert(launcher.strata == "MEDIUM")
launcher:OnClick("LeftButton")
assert(not panel.shown and addon.db.showOnLogin)
addon.setMinimapMode(true, addon.db.showOnLogin)
assert(panel.shown)
addon.db.showOnLogin = false
addon.setMinimapMode(true, addon.db.showOnLogin)
assert(not panel.shown and launcher.shown)
launcher:OnClick("LeftButton")
assert(panel.shown and not addon.db.showOnLogin)
addon.setMinimapMode(true)
assert(launcher.shown and not panel.shown)
addon.sectionWidth("money", 115)
assert(not panel.shown)
launcher:OnClick("LeftButton")
assert(panel.shown)
launcher:OnClick("LeftButton")
assert(not panel.shown)
launcher:OnMouseDown()
launcher:OnDragStart()
assert(launcher.dx == 70 and launcher.dy == 0)
x, y = 300, 100
launcher:OnUpdate()
assert(math.abs(launcher.dx^2 + launcher.dy^2 - 70^2) < 0.001)
assert(addon.db.minimapStep == 7)
launcher:OnDragStop()
assert(not launcher.OnUpdate and math.abs(addon.db.minimapStep - 10.5) < 0.001)
launcher:OnClick("LeftButton")
assert(not panel.shown)
local before = reads
addon.db.locked = true
launcher:OnDragStart()
addon.db.locked, combat = false, true
launcher:OnDragStart()
assert(not launcher.OnUpdate and reads == before)
combat = false
launcher:OnMouseDown()
launcher:OnClick("RightButton")
assert(optionsOpened and launcher.shown and not panel.shown and addon.db.minimap)
shifted = true
launcher:OnClick("RightButton")
shifted = false
assert(panel.shown and not launcher.shown and not addon.db.minimap)
assert(addon.db.showOnLogin)
addon.setMinimapMode(true)
addon.sectionWidth("poisons", 0)
launcher:OnClick("LeftButton")
assert(panel.shown)
launcher:OnDragStart()
Minimap = nil
addon.setMinimapMode(true)
assert(panel.shown and not addon.db.minimap and not launcher.OnUpdate)
print("Minimap display checks passed")
