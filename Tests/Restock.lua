-- Synthetic map, stock, server time and UI. Run from the repository root.
local now, map, combat, resting = 2000000, 1453, false, false
local addon, clock, popup, border, clicks = {}, nil, nil, nil, {}
local inventory = {[6947]=1,[6949]=1}
local unavailableItem, usable = nil, true
local learned = {}
C_SpellBook = {IsSpellKnown=function(id)
    assert(id==1856 or id==1857 or id==2094)
    return learned[id] == true
end}
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16,17
function GetServerTime() return now end
function GetRealZoneText() return "Test" end
function IsResting() return resting end
function UnitIsDeadOrGhost() return false end
function InCombatLockdown() return combat end
C_Map = {GetBestMapForUnit=function(unit) assert(unit=="player") return map end}
C_Item = {GetItemCount=function(id, bank, charges, reagentBank, accountBank)
        assert(bank==false and charges==false and reagentBank==false and accountBank==false)
        if id==5140 then assert(learned[1856] or learned[1857]) end
        if id==5530 then assert(learned[2094]) end
        if id==unavailableItem then return nil end
        return inventory[id] or 0
    end,
    IsUsableItem=function(id) assert(id~=5140 and id~=5530) return usable end,
    GetItemIconByID=function(id) return id end}
local function noop() end
local boxes = {}
local methods = {SetSize=noop,SetColorTexture=noop,SetPoint=noop,SetHeight=noop,SetAllPoints=noop,
    SetFrameLevel=noop,EnableMouse=noop,SetHitRectInsets=noop,SetEnabled=noop,SetChecked=noop}
function methods:GetFrameLevel() return 1 end
function methods:Show()
    self.shown=true
    if self.OnShow then self:OnShow() end
end
function methods:SetDisabledCheckedTexture(path)
    assert(path:find("Check-Disabled",1,true))
    boxes[#boxes+1]=self
end
function methods:SetEnabled(v) self.enabled=v end
function methods:SetChecked(v) self.checked=v end
function methods:GetChecked() return self.checked end
function methods:Hide()
    self.shown=false
    if self.OnHide then self:OnHide() end
end
function methods:RegisterForDrag(button) self.dragButton=button end
function methods:StartMoving() self.moving=true end
function methods:StopMovingOrSizing() self.moving=false end
function methods:IsShown() return self.shown end
function methods:SetShown(v) self.shown=v end
function methods:SetText(v) self.text=v clicks[v]=self end
function methods:SetScript(k,v) self[k]=v end
function CreateFrame()
    local f = setmetatable({},{__index=methods})
    clock = clock or f
    return f
end
methods.CreateTexture, methods.CreateFontString = CreateFrame, CreateFrame
function addon.noticeAnchor() popup=CreateFrame() return popup end
function addon.setSupplyBorder(v) border=v end
addon.moveNotice=noop
for _,name in ipairs({"Database","Poisons","RestockOptions"}) do
    assert(loadfile("RogueLedger/"..name..".lua"))("RogueLedger",addon)
end
function addon.readHand() return {state="bare"} end
local function reload(saved)
    popup,clock=nil,nil
    addon.db=addon.prepareDatabase(saved)
    assert(loadfile("RogueLedger/Restock.lua"))("RogueLedger",addon)
    addon.startRestock()
    return addon.db.restock
end
local function wait(n)
    for i=1,n do now=now+1 clock:OnUpdate(1) end
end
local old=addon.prepareDatabase(nil)
old.restock=nil
old.reminders.mainCoatings={weapon=101,poison=6947}
local r=reload(old)
wait(16)
assert(not popup and border==2)
wait(1)
assert(popup.shown and popup.lines[1].text:find("2 / 20",1,true))
popup.snooze:OnClick()
assert(not popup.shown)
r=reload(addon.db)
wait(299)
assert(not popup)
wait(1)
assert(popup.shown)
wait(35)
assert(not popup.shown)
inventory[6949]=8
wait(1)
assert(border==0)
inventory[6949]=0
wait(1)
assert(popup.shown)
combat=true
wait(1)
assert(not popup.shown)
combat=false
map=1429
wait(2)
assert(popup.shown and not popup.snooze.shown and popup.lines[1].text:find("1 / 20",1,true))
wait(9)
assert(not popup.shown)
map=1455
wait(12)
popup.dismiss:OnClick()
r=reload(addon.db)
wait(20)
assert(not popup and r.dismissed)
map=1429
wait(3)
assert(not popup and not r.dismissed)
r.cities=false
resting=true
r.highest=true
inventory[6949]=3
wait(12)
assert(popup.shown and border==1 and popup.lines[1].text:find("3 / 20",1,true))
inventory[6949]=8
wait(1)
assert(not popup.shown)
local window=CreateFrame()
addon.openRestockOptions(window)
local page=window.restock
assert(page.dragButton=="LeftButton")
page:OnDragStart()
assert(window.moving and not page.moving)
page:OnDragStop()
assert(not window.moving)
page:OnDragStart()
window:Hide()
assert(not window.moving)
window:Show()
addon.openRestockOptions(window)
assert(window.restock==page and page.shown)
local instant,deadly=boxes[1],boxes[2]
assert(#boxes==5 and instant.checked and not instant.enabled and not deadly.checked)
assert(not clicks.Recent.enabled and clicks.Manual.enabled)
r.used.Instant=now-604801
page:OnUpdate(1)
assert(not instant.checked)
clicks.Manual:OnClick()
assert(r.mode=="Manual" and deadly.enabled)
deadly:SetChecked(true)
deadly:OnClick()
assert(r.selected.Deadly)
addon.db.poisons.visible.Deadly=false
clicks.Visible:OnClick()
assert(instant.checked and not deadly.checked and not deadly.enabled)
page:Hide()
addon.db.poisons.visible.Instant=false
addon.openRestockOptions(window)
assert(not instant.checked and r.selected.Deadly)
clicks.Manual:OnClick()
assert(deadly.checked and deadly.enabled and not instant.checked)
r.sharp=true
wait(18)
assert(popup.shown and popup.lines[2].text:find("Sharpening stones",1,true))
r.extra,r.used.secret,r.selected.secret,r.quiet.secret,r.limits.secret=true,now,true,true,15
r.snooze=now+3601
addon.db.positions.alerts={x=12,y=20,secret=true}
addon.db.reminders.mainDismissed={poison=-1,stone=101,secret=true}
r=reload(addon.db)
assert(not r.extra and not r.used.secret and not r.selected.secret and not r.quiet.secret)
assert(not r.limits.secret and not r.snooze and not addon.db.positions.alerts.secret)
local d=addon.db.reminders.mainDismissed
assert(not d.poison and d.stone==101 and not d.secret)
assert(r.flash and r.blinding)
r.mode,r.sharp,r.blunt="Manual",false,false
r.selected.Deadly=false
addon.resetRestock()
wait(18)
assert(not popup and border==0)
learned[1857]=true
wait(1)
assert(popup.shown and popup.lines[1].text:find("Flash Powder",1,true))
assert(popup.lines[2].text=="" and border==2)
learned[1857],learned[2094]=nil,true
inventory[5530]=4
wait(1)
assert(popup.lines[1].text:find("Blinding Powder",1,true) and border==1)
assert(popup.lines[2].text=="")
learned[1856]=true
wait(1)
assert(popup.lines[2].text:find("Blinding Powder",1,true))
inventory[5140],inventory[5530]=10,10
wait(1)
assert(not popup.shown and border==0)
r.mode,r.sharp,r.blunt="Visible",true,true
for _,family in ipairs(addon.families) do addon.db.poisons.visible[family.key]=true end
inventory={}
wait(1)
assert(popup.lines[9].text:find("Blinding Powder",1,true))
r.flash,r.blinding=false,false
wait(1)
assert(popup.lines[8].text=="" and popup.lines[9].text=="")
r=reload(addon.db)
assert(not r.flash and not r.blinding)

-- Bag quantities still count when the use action is unavailable during restocking.
map, resting = 1453, false
r.mode, r.highest, r.flash = "Manual", false, true
r.selected.Instant, r.selected.Crippling = true, true
inventory = {}
wait(17)
assert(popup.shown and border==2)
usable = false
inventory = {[6947]=3,[6949]=4,[3775]=16,[2871]=14,[3241]=12,[5140]=20}
wait(1)
assert(not popup.shown and border==0)
map = 1429
wait(2)
assert(not popup.shown and border==0)

-- An unavailable count during departure hides the old town popup.
map = 1453
inventory[5140] = 0
wait(12)
assert(popup.shown and popup.lines[1].text:find("Flash Powder",1,true))
map, unavailableItem = 1429, 5140
wait(1)
assert(not popup.shown and border==0)
unavailableItem = nil
wait(1)
assert(not popup.shown)
wait(1)
assert(popup.shown and not popup.snooze.shown and border==2)

-- A loading transition cannot leave a previous shortage visible.
map = nil
inventory[5140] = 20
wait(1)
assert(not popup.shown and border==0)
print("Restock checks passed")
