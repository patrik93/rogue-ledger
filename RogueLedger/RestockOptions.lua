local _, addon = ...

-- Built on first use so the regular options stay compact.
function addon.openRestockOptions(window)
    if window.restock then window.restock:Show() return end
    local page = CreateFrame("Frame", nil, window)
    window.restock = page
    page:SetAllPoints()
    page:SetFrameLevel(window:GetFrameLevel()+10)
    page:EnableMouse(true)
    -- This page covers the options window and receives its mouse events.
    page:RegisterForDrag("LeftButton")
    page:SetScript("OnDragStart", function()
        window:StartMoving()
        page.dragging = true
    end)
    local function stopMoving()
        if not page.dragging then return end
        page.dragging = nil
        window:StopMovingOrSizing()
    end
    page:SetScript("OnDragStop", stopMoving)
    page:SetScript("OnHide", stopMoving)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.035, 0.035, 0.05, 0.95)
    local r, values = addon.db.restock, {}
    local function label(text,x,y,font)
        local l = page:CreateFontString(nil,"OVERLAY",font or "GameFontNormal")
        l:SetPoint("TOPLEFT",x,-y)
        l:SetText(text)
        return l
    end
    local function button(text,x,y,w,click)
        local b = CreateFrame("Button",nil,page,"UIPanelButtonTemplate")
        b:SetSize(w,24)
        b:SetPoint("TOPLEFT",x,-y)
        b:SetText(text)
        b:SetScript("OnClick",click)
        return b
    end
    local function sync()
        for _, fn in ipairs(values) do fn() end
    end
    local function changed()
        sync()
        addon.resetRestock()
    end
    local function check(t,k,text,x,y,width)
        local b = CreateFrame("CheckButton",nil,page,"UICheckButtonTemplate")
        b:SetSize(26,26)
        b:SetPoint("TOPLEFT",x,-y)
        b:SetHitRectInsets(0,-width,0,0)
        local l = b:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        l:SetPoint("LEFT",b,"RIGHT",4,0)
        l:SetText(text)
        if t ~= r.selected then
            values[#values+1] = function() b:SetChecked(t[k]) end
        end
        b:SetScript("OnClick",function(self)
            if t == r.selected and r.mode ~= "Manual" then return end
            t[k] = not not self:GetChecked()
            changed()
        end)
        return b
    end
    local function step(t,key,x,y,min,max)
        local function adjust(d)
            local n = math.max(min(),math.min(max(),(t[key] or 0)+d))
            if n == 0 and t == r.limits then t[key] = nil else t[key] = n end
            changed()
        end
        button("-",x,y,26,function() adjust(-1) end)
        local v = label("",x+32,y+6,"GameFontHighlightSmall")
        button("+",x+72,y,26,function() adjust(1) end)
        values[#values+1] = function() v:SetText(t[key] or "Auto") end
    end
    label("RogueLedger   /   Restock reminders",18,16,"GameFontNormalLarge")
    check(r,"enabled","Enable restock reminders",14,48,264)
    check(r,"cities","Capital cities only",14,78,264)
    check(r,"departure","Warn on departure if critical",14,108,264)
    check(r,"sound","Play a sound when shown",14,138,264)
    check(r,"highest","Count highest usable rank only",14,168,264)
    check(r,"sharp","Include sharpening stones",14,198,264)
    check(r,"blunt","Include weightstones",14,228,264)
    local function one() return 1 end
    local function zero() return 0 end
    local function target() return r.target end
    label("Low at or below",18,278)
    step(r,"low",206,272,function() return math.max(1,r.critical) end,function() return math.min(100,r.target) end)
    label("Critical at or below",18,309)
    step(r,"critical",206,303,zero,function() return r.low end)
    label("Desired stock",18,340)
    step(r,"target",206,334,function()
        local n = r.low
        for _, limit in pairs(r.limits) do n = math.max(n,limit) end
        return n
    end,function() return 200 end)
    label("Snooze minutes",18,371)
    step(r,"minutes",206,365,one,function() return 60 end)
    label("Track poisons",340,48)
    for i,mode in ipairs({"Recent","Manual","Visible"}) do
        local b = button(mode,340+(i-1)*97,68,92,function()
            r.mode = mode
            changed()
        end)
        values[#values+1] = function() b:SetEnabled(r.mode ~= mode) end
    end
    local hint = label("",340,102,"GameFontHighlightSmall")
    local heading = label("",340,152)
    values[#values+1] = function()
        local manual = r.mode == "Manual"
        heading:SetText(manual and "Choose poisons" or "Auto-tracked")
        if manual then
            hint:SetText("Check the poisons you want to restock.")
        else
            local source = r.mode == "Recent" and "used in the last 7 days" or "shown on the panel"
            hint:SetText("Gray checks show poisons "..source..".\nChoose Manual to edit the list.")
        end
    end
    label("Low stock",535,152)
    local boxes = {}
    local function refreshTracking()
        local now = GetServerTime()
        for key,b in pairs(boxes) do
            b:SetEnabled(r.mode == "Manual")
            b:SetChecked(addon.tracksPoison(key,now))
        end
    end
    values[#values+1] = refreshTracking
    for i,family in ipairs(addon.families) do
        local y = 178+(i-1)*35
        local b = check(r.selected,family.key,"|T"..(C_Item.GetItemIconByID(family[#family]) or 134400)
            ..":19|t "..family.key,336,y,150)
        b:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
        boxes[family.key] = b
        step(r.limits,family.key,528,y,zero,target)
    end
    label("Auto uses the shared low threshold.\nTurn off cities only to include resting areas.",340,362,"GameFontNormalSmall")
    local flash = check(r,"flash","Flash Powder (Vanish)",132,412,158)
    local blinding = check(r,"blinding","Blinding Powder (Blind)",328,412,164)
    local function refreshPowders()
        flash:SetShown(addon.knowsVanish())
        blinding:SetShown(addon.knowsBlind())
    end
    values[#values+1] = refreshPowders
    button("Back",16,414,100,function() page:Hide() end)
    button("Done",532,414,100,function() window:Hide() end)
    window:SetScript("OnHide",function() page:Hide() end)
    page:SetScript("OnShow",sync)
    local elapsed = 0
    page:SetScript("OnUpdate",function(_,dt)
        elapsed = elapsed + dt
        if elapsed >= 1 then
            elapsed = 0
            refreshPowders()
            if r.mode == "Recent" then refreshTracking() end
        end
    end)
    sync()
end
