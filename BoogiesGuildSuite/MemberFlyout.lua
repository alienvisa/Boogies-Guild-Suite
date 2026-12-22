local _, addon = ...
local profile,craft=addon.Profile,addon.Crafting
local slots={
    {1,"HeadSlot"},{2,"NeckSlot"},{3,"ShoulderSlot"},{15,"BackSlot"},
    {5,"ChestSlot"},{4,"ShirtSlot"},{19,"TabardSlot"},{9,"WristSlot"},
    {10,"HandsSlot"},{6,"WaistSlot"},{7,"LegsSlot"},{8,"FeetSlot"},
    {11,"Finger0Slot"},{12,"Finger1Slot"},{13,"Trinket0Slot"},{14,"Trinket1Slot"},
    {16,"MainHandSlot"},{17,"SecondaryHandSlot"},{18,"RangedSlot"},
}
local card,panel,model,scene,heading,caption,skills,balance,expander
local icons={}
local expanded=true
local modelUnit,modelGuid,modelSnapshot,modelKey,lastWhy
local log=addon.Log or function() end
-- The member key of the player in a unit, as the guild roster names them (with their surname).
local function keyOf(token)
    if not UnitIsPlayer(token) then return end
    local first,surname=UnitFullName(token)
    if craft.Compat.IsSecret(first,surname) or type(first)~="string" then return end
    return addon.Owner(type(surname)=="string" and surname~="" and first.." "..surname or first)
end
local function unitFor(info,key)
    -- The member card may omit isSelf and guid. The current character's
    -- guild name (including their Forever surname) still identifies our row.
    if info.isSelf or key==addon.Owner() then return "player" end
    -- By GUID when the card has one, else by name.
    local function matches(token)
        local guid=UnitGUID(token)
        if info.guid and not craft.Compat.IsSecret(guid) and guid==info.guid then return true end
        return keyOf(token)==key
    end
    for _,unit in ipairs({"player","target","focus","mouseover"}) do
        if matches(unit) then return unit end
    end
    local raid=IsInRaid()
    for i=1,GetNumGroupMembers() do
        local unit=(raid and "raid" or "party")..i
        if matches(unit) then return unit end
    end
    -- Anyone close enough to have a nameplate can be drawn live, exactly as they look.
    local ok,plates=pcall(C_NamePlate and C_NamePlate.GetNamePlates)
    if ok and type(plates)=="table" then
        for _,plate in ipairs(plates) do
            local unit=plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if type(unit)=="string" and matches(unit) then return unit end
        end
    end
end
-- Dress the preview: the outfit as worn (transmog, hidden slots, enchant effects) when the
-- snapshot has one and the client can apply it, else the equipped items. The guild tabard draws
-- the crest of the body's guild, not the wearer's: on a body lent from outside the guild (noCrest)
-- it would be blank or another guild's, so it is left off.
local GUILD_TABARD=5976
local function outfit(actor,p,noCrest)
    actor:Undress()
    local tabard=p.items and p.items[19]
    local skip=noCrest and type(tabard)=="string" and tonumber(tabard:match("item:(%d+)"))==GUILD_TABARD and 19
    local create=ItemUtil and ItemUtil.CreateItemTransmogInfo
    if p.mog and actor.SetItemTransmogInfo and create then
        for slot,t in pairs(p.mog) do
            local ok,info=pcall(create,t[1],t[2],t[3])
            if ok and info and slot~=skip then pcall(actor.SetItemTransmogInfo,actor,info,slot) end
        end
        return
    end
    for _,s in ipairs(slots) do
        local id=s[1]
        local item=p.items[id]
        if item and id~=2 and id~=skip and (id<11 or id>14) then
            actor:TryOn(item,id==16 and "MAINHANDSLOT" or id==17 and "SECONDARYHANDSLOT" or nil)
        end
    end
end
-- A guildmate out of sight, drawn in the game's dressing room scene: a body taken from a unit, as
-- the guildmate's race, in their shared outfit. The client takes no sex, face or hair for it: the sex
-- comes with the body, and the face is never theirs.
local DRESSING_ROOM=596
local function raceFile(race)
    local info=C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(race)
    return info and info.clientFileString
end
local function sexName(sex) return sex==1 and "female" or "male" end
-- The player's own body serves guildmates of the player's sex. For the other sex, a player of that
-- sex in sight lends theirs: the body stays drawn after they leave, so each one is kept for the
-- session, one per race and sex, in a hidden scene that moves into the card when it is needed.
local bodies,holder,worn,waiting,spare,broken={}
local function bodyKey(race,sex) return race..":"..sex end
-- Seconds since players in sight were last looked over for a lender (see lookAround).
local LOOK_EVERY,LOOK_WAITING=10,2
local lookedAgo=0
local refusedLogged={}
-- The races and sexes guildmates are drawn as, gathered again at most every WANTED_EVERY seconds.
local WANTED_EVERY=30
local wanted,wantedAt={},nil
local function missing(sex)
    local now=GetTime()
    if not wantedAt or now>=wantedAt then
        wantedAt,wanted=now+WANTED_EVERY,{}
        if profile.EachPreview then
            profile.EachPreview(function(_,p)
                if p and p.race and (p.sex==0 or p.sex==1) then wanted[bodyKey(p.race,p.sex)]={p.race,p.sex} end
            end)
        end
    end
    if waiting then wanted[bodyKey(waiting[1],waiting[2])]=waiting end
    local races={}
    for k,w in pairs(wanted) do
        if w[2]==sex and not bodies[k] then races[#races+1]=w[1] end
    end
    return races
end
local function build(race,sex,unit,lenderRace,guild)
    local file=raceFile(race)
    if not file then return end
    if not holder then
        -- On screen and transparent: a model placed off screen may never load.
        holder=CreateFrame("Frame",nil,UIParent)
        holder:SetSize(200,260)
        holder:SetPoint("BOTTOMLEFT")
        holder:SetAlpha(0)
    end
    local ok,body=pcall(function()
        -- A scene the client refused a body for is used for the next one.
        local s=spare
        spare=nil
        if s then s:ClearScene() else s=CreateFrame("ModelScene",nil,holder,"PanningModelSceneMixinTemplate") end
        s:SetAllPoints(holder)
        s:Show()
        s:EnableMouse(false)
        s:EnableMouseWheel(false)
        s:TransitionToModelSceneID(DRESSING_ROOM,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_DISCARD,true)
        -- Placed and scaled for that race and sex.
        local actor=s:GetPlayerActor(nil,nil,file,sex+2)
        if not actor then s:Hide() spare=s return end
        local body={scene=s,actor=actor,guild=guild}
        -- Dressed again on each load while it is in the card, else put away once loaded.
        actor:SetOnModelLoadedCallback(function()
            if worn==body then outfit(actor,body.look,not body.guild) else s:Hide() end
        end)
        -- The lender's own race is not passed: that would strip their customizations.
        if not actor:SetModelByUnit(unit,false,false,false,true,false,lenderRace~=race and race or nil) then
            actor:SetOnModelLoadedCallback(nil)
            s:Hide()
            spare=s
            return
        end
        C_Timer.After(10,function() if worn~=body then s:Hide() end end)
        return body
    end)
    if ok and body then
        bodies[bodyKey(race,sex)]=body
        log("Card","Borrowed a %s %s body from a player in sight%s",file,sexName(sex),guild and " in the guild" or "")
    elseif ok then
        -- Players in sight are looked over again and again: say it once.
        if not refusedLogged[bodyKey(race,sex)] then
            refusedLogged[bodyKey(race,sex)]=true
            log("Card","Could not borrow a %s %s body: refused",file,sexName(sex))
        end
    else
        -- Scenes cannot be made or set here: stop trying.
        broken=true
        log("Card","Could not borrow a %s %s body: %s",file,sexName(sex),tostring(body))
    end
end
-- A player in sight of the sex the bodies still missing need lends theirs, outside combat and
-- instances, once the client has their model.
local function lend(unit)
    if broken or type(unit)~="string" or not UnitIsPlayer(unit) or UnitIsUnit(unit,"player") then return end
    local secret=craft.Compat.IsSecret
    local sex,own=UnitSex(unit),UnitSex("player")
    if secret(sex,own) or (sex~=2 and sex~=3) or (own~=2 and own~=3) or sex==own then return end
    sex=sex-2
    local races=missing(sex)
    if #races==0 then return end
    if InCombatLockdown() or IsInInstance() or not UnitIsVisible(unit) then return end
    local ready=not IsUnitModelReadyForUI or IsUnitModelReadyForUI(unit)
    local _,_,race=UnitRace(unit)
    if secret(ready,race) or not ready or type(race)~="number" then return end
    local guild=UnitIsInMyGuild and UnitIsInMyGuild(unit)
    if secret(guild) then guild=false end
    for _,want in ipairs(races) do
        if not broken then build(want,sex,unit,race,guild) end
    end
    -- The card was waiting for this body: draw it.
    if waiting and bodies[bodyKey(waiting[1],waiting[2])] then
        modelKey=nil
        profile.Refresh()
    end
end
local lendFailed
local function tryLend(unit)
    local ok,err=pcall(lend,unit)
    if not ok and not lendFailed then
        lendFailed=true
        if addon.LogError then addon.LogError("Card","Borrowing a body failed",err) end
    end
end
-- Every player who has a unit now, not only one just moused over, targeted or given a nameplate:
-- the targets of the player, focus, mouseover and group, soft targets, the group and every
-- nameplate. Stops once no body of the other sex is missing.
local LOOK_UNITS={"target","focus","mouseover","softfriend","softenemy","softinteract",
    "targettarget","focustarget","mouseovertarget"}
local function lookAround()
    local own=UnitSex("player")
    if broken or craft.Compat.IsSecret(own) or (own~=2 and own~=3) then return end
    local sex=3-own
    local function try(unit)
        if not broken and #missing(sex)>0 then tryLend(unit) end
    end
    if #missing(sex)==0 then return end
    for _,unit in ipairs(LOOK_UNITS) do try(unit) end
    local raid=IsInRaid()
    for i=1,GetNumGroupMembers() do
        local unit=(raid and "raid" or "party")..i
        try(unit)
        try(unit.."target")
    end
    local ok,plates=pcall(C_NamePlate and C_NamePlate.GetNamePlates)
    if ok and type(plates)=="table" then
        for _,plate in ipairs(plates) do
            local unit=plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if type(unit)=="string" then try(unit) end
        end
    end
end
local function wear(body,p)
    local s=body.scene
    worn,body.look=body,p
    s:SetParent(panel)
    s:SetFrameStrata(panel:GetFrameStrata())
    s:SetFrameLevel(model:GetFrameLevel())
    s:ClearAllPoints()
    s:SetAllPoints(model)
    s:EnableMouse(true)
    s:EnableMouseWheel(true)
    -- Framed afresh: the last guildmate drawn on this body left it turned and zoomed.
    s:TransitionToModelSceneID(DRESSING_ROOM,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_DISCARD,true)
    s:Show()
    outfit(body.actor,p,not body.guild)
end
-- Returns whether a preview is drawn. Without a body of the guildmate's sex yet, waiting says which.
local function preview(key,p)
    waiting=nil
    local sex=UnitSex("player")
    if not (scene and p and p.race and (p.sex==0 or p.sex==1) and (sex==2 or sex==3)) then return false end
    local file=raceFile(p.race)
    if not file then return false end
    if p.sex~=sex-2 then
        local body=bodies[bodyKey(p.race,p.sex)]
        if not body then
            waiting={p.race,p.sex}
            -- Look over the players in sight on the next frame.
            lookedAgo=LOOK_EVERY
            log("Card","%s  ·  no %s %s body yet: waiting for a %s player in sight",key,file,sexName(p.sex),sexName(p.sex))
            return false
        end
        local ok,err=pcall(wear,body,p)
        log("Card","%s  ·  preview as %s on a borrowed body: %s",key,file,ok and "built" or tostring(err))
        return ok
    end
    local ok,built=pcall(function()
        scene:ClearScene()
        scene:TransitionToModelSceneID(DRESSING_ROOM,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_DISCARD,true)
        -- Placed and scaled for that race.
        local actor=scene:GetPlayerActor(nil,nil,file,sex)
        if not actor then return false end
        actor:SetOnModelLoadedCallback(function() outfit(actor,p) end)
        if not actor:SetModelByUnit("player",false,false,false,true,false,p.race) then return false end
        outfit(actor,p)
        return true
    end)
    log("Card","%s  ·  preview as %s: %s",key,file,ok and (built and "built" or "refused") or tostring(built))
    if ok and built then scene:Show() end
    return ok and built
end
-- How close the camera is: 0 frames the whole figure, ZOOM_MAX the closest the wheel goes.
local ZOOM_STEP,ZOOM_MAX=0.1,0.9
local zoom,baseDistance,loggedView=0
local function applyZoom()
    if model.SetPortraitZoom then
        pcall(model.SetPortraitZoom,model,zoom)
    elseif baseDistance and model.SetCameraDistance then
        pcall(model.SetCameraDistance,model,baseDistance*(1-zoom*0.6))
    end
end
-- A camera set before a model loads keeps the framing of the model before it: a gnome's framing
-- on a taller guildmate shows only their head. Frame each model as it loads, then zoom.
local function frameModel()
    pcall(model.SetCamera,model,0)
    if model.RefreshCamera then pcall(model.RefreshCamera,model) end
    baseDistance=nil
    if model.GetCameraDistance then
        local ok,d=pcall(model.GetCameraDistance,model)
        if ok and type(d)=="number" and d>0 then baseDistance=d end
    end
    applyZoom()
    if not loggedView then
        loggedView=true
        log("Card","Model framed: camera distance %s, zoom by %s",tostring(baseDistance),
            model.SetPortraitZoom and "portrait zoom" or "camera distance")
    end
end
local function setModel(key,unit,info,p)
    if modelKey==key and modelUnit==unit and modelGuid==info.guid and modelSnapshot==p then return end
    if modelKey~=key then zoom=0 end
    modelSnapshot=nil
    model:ClearModel()
    modelKey,modelUnit,modelGuid,modelSnapshot=key,unit,info.guid,p
    if scene then scene:Hide() end
    if worn then worn.scene:Hide();worn=nil end
    waiting=nil
    if unit then
        model:Show()
        model:SetAutoDress(true)
        model:SetUnit(unit)
        frameModel()
        caption:SetText("Live appearance")
    else
        model:Hide()
        if preview(key,p) then
            caption:SetText("Gear preview, not their face")
        elseif waiting then
            caption:SetText("Loads when any "..sexName(waiting[2]).." player is nearby")
        else
            caption:SetText(p and "Model shows when they are nearby" or "No appearance shared yet")
        end
    end
    model:SetFacing(0.2)
end
-- The stock card can be docked to another window after DisplayMember returns.
-- Resolve its screen edge just before drawing, independently of data refresh.
local anchoredRight
local function positionFlyout()
    local right=card:GetRight()
    if not right then
        panel:SetAlpha(0)
        anchoredRight=nil
        return
    end
    local screenRight=UIParent:GetWidth()*UIParent:GetEffectiveScale()
    local fitsRight=right*card:GetEffectiveScale()+(panel:GetWidth()+4)*panel:GetEffectiveScale()<=screenRight
    if anchoredRight~=fitsRight then
        panel:ClearAllPoints()
        if fitsRight then
            panel:SetPoint("TOPLEFT",card,"TOPRIGHT",4,0)
        else
            panel:SetPoint("TOPRIGHT",card,"TOPLEFT",-4,0)
        end
        anchoredRight=fitsRight
        panel:SetAlpha(1)
    end
end
local function render(ask)
    if not card:IsVisible() or not card:GetClubId() or card:GetClubId()~=C_Club.GetGuildClubId() then panel:Hide();expander:Hide();return end
    local info=card:GetMemberInfo()
    if not info or craft.Compat.IsSecret(info.name,info.guid,info.isSelf) or not info.name then
        panel:Hide();expander:Hide();return
    end
    expander:Show()
    expander:SetText(expanded and "Hide gear & professions" or "Gear & professions")
    panel:SetShown(expanded)
    if not expanded then return end
    craft.BindGuild()
    local key=addon.Owner(info.name)
    local unit=unitFor(info,key)
    -- Forever's CanSetUnit answers nothing for every unit, though SetUnit draws any player in
    -- sight: draw a member only while they are in view.
    local unseen
    if unit and unit~="player" and not UnitIsVisible(unit) then unseen,unit=unit,nil end
    if key~=addon.Owner() then
        local why=unit and ("drawn live from "..unit) or unseen and ("in "..unseen.." but out of sight")
            or "not nearby, no model"
        why=key.."  ·  "..why..(info.guid and "" or "  ·  the card gives no GUID")
        if why~=lastWhy then lastWhy=why log("Card",why) end
    end
    if ask then profile.Request(key) end
    local p=profile.Get(key)
    -- The model and gear icons come from the newest of their snapshot and the last live sighting.
    local look=profile.Preview and profile.Preview(key) or p
    local shown=look and next(look.items or {}) and look or p
    if p and p.copper~=nil then
        local copper=p.copper
        balance:SetFormattedText("Funds   %d |TInterface\\MoneyFrame\\UI-GoldIcon:12|t   %d |TInterface\\MoneyFrame\\UI-SilverIcon:12|t   %d |TInterface\\MoneyFrame\\UI-CopperIcon:12|t",
            math.floor(copper/10000),math.floor(copper/100)%100,copper%100)
    else
        balance:SetText(p and "Funds: not shared" or "Funds: not shared yet")
    end
    heading:SetText(info.name)
    setModel(key,unit,info,look)
    for i,s in ipairs(slots) do
        local icon=icons[i]
        local live=unit and GetInventoryItemLink(unit,s[1])
        if craft.Compat.IsSecret(live) then live=nil end
        local item=live or (shown and shown.items[s[1]])
        icon.item=item
        local texture=icon.empty
        local quality
        if item then
            local _,_,q,_,_,_,_,_,_,t=craft.Compat.GetItemInfo(item)
            texture=t or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item)) or 134400
            quality=q
        end
        icon.picture:SetTexture(texture)
        local color=quality and ITEM_QUALITY_COLORS[quality]
        icon.border:SetColorTexture(color and color.r or 0.32,color and color.g or 0.32,color and color.b or 0.32)
    end
    local lines={}
    local record=craft.Professions:Get(key)
    for line,data in pairs(record and record.profs or {}) do
        lines[#lines+1]=craft.ProfDirectory.DisplayName(line)..(data.rank and (" "..data.rank.."/"..data.max) or "")
    end
    if #lines==0 then
        for _,line in ipairs({info.profession1ID or 0,info.profession2ID or 0}) do
            if not craft.Compat.IsSecret(line) and craft.ProfCatalog.professions[line] then
                lines[#lines+1]=craft.ProfDirectory.DisplayName(line)
            end
        end
    end
    table.sort(lines)
    skills:SetText(#lines>0 and table.concat(lines,"   ·   ") or "No professions recorded")
end
local function label(font,x,y)
    local f=panel:CreateFontString(nil,"OVERLAY",font)
    f:SetPoint("TOPLEFT",x,y)
    f:SetPoint("TOPRIGHT",-x,y)
    return f
end
local function attach()
    if card or not CommunitiesFrame or not CommunitiesFrame.GuildMemberDetailFrame then return end
    card=CommunitiesFrame.GuildMemberDetailFrame
    panel=CreateFrame("Frame",nil,card,"BackdropTemplate")
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(card:GetFrameLevel()+5)
    panel:SetSize(288,380)
    panel:SetClampedToScreen(true)
    panel:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    panel:SetBackdropColor(0.1,0.1,0.1,1)
    panel:EnableMouse(true)
    panel:SetScript("OnShow",function(self)
        anchoredRight=nil
        self:SetAlpha(0)
    end)
    panel:SetScript("OnUpdate",positionFlyout)
    -- A model hidden with the flyout is set anew.
    panel:SetScript("OnHide",function() modelKey=nil end)
    panel:Hide()
    heading=label("GameFontNormalLarge",12,-10)
    model=CreateFrame("DressUpModel",nil,panel)
    model:SetPoint("TOPLEFT",46,-36)
    model:SetPoint("BOTTOMRIGHT",-46,138)
    model:SetScript("OnModelLoaded",function()
        frameModel()
        if modelUnit and profile.Remember then profile.Remember(modelKey,modelUnit,model) end
    end)
    model:EnableMouse(true)
    model:SetScript("OnMouseDown",function(self)
        local last=GetCursorPosition()
        self:SetScript("OnUpdate",function(m)
            local x=GetCursorPosition()
            m:SetFacing(m:GetFacing()+(x-last)*0.012)
            last=x
        end)
    end)
    -- The wheel zooms while the pointer is over the model.
    model:EnableMouseWheel(true)
    model:SetScript("OnMouseWheel",function(_,delta)
        zoom=math.max(0,math.min(ZOOM_MAX,zoom+delta*ZOOM_STEP))
        applyZoom()
    end)
    local function stop(m) m:SetScript("OnUpdate",nil) end
    model:SetScript("OnMouseUp",stop)
    model:SetScript("OnHide",stop)
    -- Not every client has the scene; its own scripts turn, zoom and (right-drag) move the model.
    local ok,made=pcall(CreateFrame,"ModelScene",nil,panel,"PanningModelSceneMixinTemplate")
    if ok and made and made.TransitionToModelSceneID then
        scene=made
        scene:SetAllPoints(model)
        scene:EnableMouse(true)
        scene:EnableMouseWheel(true)
        scene:Hide()
    end
    caption=label("GameFontDisableSmall",40,-249)
    label("GameFontNormal",10,-289):SetText("Professions")
    skills=label("GameFontHighlightSmall",10,-308)
    balance=label("GameFontHighlight",10,-355)
    for i,s in ipairs(slots) do
        local b=CreateFrame("Button",nil,panel)
        b:SetSize(25,25)
        if i<=8 then b:SetPoint("TOPLEFT",10,-34-(i-1)*28)
        elseif i<=16 then b:SetPoint("TOPRIGHT",-10,-34-(i-9)*28)
        else b:SetPoint("TOP", (i-18)*30,-261) end
        local ok,_,empty=pcall(GetInventorySlotInfo,s[2])
        b.empty=ok and empty or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
        b.border=b:CreateTexture(nil,"BACKGROUND");b.border:SetAllPoints()
        b.picture=b:CreateTexture(nil,"ARTWORK")
        b.picture:SetPoint("TOPLEFT",1,-1);b.picture:SetPoint("BOTTOMRIGHT",-1,1)
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            if self.item then GameTooltip:SetHyperlink(self.item)
            else GameTooltip:SetText(_G[s[2]:upper()] or s[2]);GameTooltip:AddLine("No item recorded") end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        icons[i]=b
    end
    expander=CreateFrame("Button",nil,card,"UIPanelButtonTemplate")
    expander:SetSize(158,20)
    -- Under the card's right side: the guild window's side tabs run down beside its left one.
    expander:SetPoint("TOPRIGHT",card,"BOTTOMRIGHT",0,0)
    expander:SetScript("OnClick",function() expanded=not expanded;render(true) end)
    hooksecurefunc(card,"DisplayMember",function() render(true) end)
    card:HookScript("OnHide",function() panel:Hide();modelKey=nil end)
    card:HookScript("OnShow",function() render(true) end)
    render(card:IsVisible())
end
local queued
function profile.Refresh(key)
    if not panel or not panel:IsVisible() or queued or (key and key~=modelKey) then return end
    queued=true
    C_Timer.After(0,function() queued=false;render(false) end)
end
-- Unit events redraw the flyout only when they concern the member it shows, so a busy city
-- full of nameplates does not redraw it every frame.
local UNIT_EVENTS={PLAYER_TARGET_CHANGED="target",PLAYER_FOCUS_CHANGED="focus",UPDATE_MOUSEOVER_UNIT="mouseover"}
local function concernsShown(unit)
    if not unit or not modelKey then return false end
    if unit==modelUnit then return true end
    local guid=UnitGUID(unit)
    if modelGuid~=nil and not craft.Compat.IsSecret(guid) and guid==modelGuid then return true end
    return keyOf(unit)==modelKey
end
-- Players in sight are looked over every LOOK_EVERY seconds while a body is missing, so they are
-- ready before a card needs one, and every LOOK_WAITING seconds while the card waits: a player
-- may be refused for now (combat, an instance, a model not loaded yet) and lend later.
local looker=CreateFrame("Frame")
local lookFailed
looker:SetScript("OnUpdate",function(_,elapsed)
    lookedAgo=lookedAgo+elapsed
    local soon=waiting and panel and panel:IsVisible()
    if lookedAgo<(soon and LOOK_WAITING or LOOK_EVERY) then return end
    lookedAgo=0
    local ok,err=pcall(lookAround)
    if not ok and not lookFailed then
        lookFailed=true
        if addon.LogError then addon.LogError("Card","Looking for a body failed",err) end
    end
end)
local events=CreateFrame("Frame")
for _,event in ipairs({"ADDON_LOADED","PLAYER_TARGET_CHANGED","PLAYER_FOCUS_CHANGED","GROUP_ROSTER_UPDATE","UPDATE_MOUSEOVER_UNIT","GET_ITEM_INFO_RECEIVED","UNIT_MODEL_CHANGED","NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED"}) do
    pcall(events.RegisterEvent,events,event)
end
events:SetScript("OnEvent",function(_,event,unit)
    if event=="ADDON_LOADED" then
        attach()
        return
    end
    -- Any player in sight may lend a body.
    if UNIT_EVENTS[event] then
        tryLend(UNIT_EVENTS[event])
    elseif event=="NAME_PLATE_UNIT_ADDED" then
        tryLend(unit)
    elseif event=="GROUP_ROSTER_UPDATE" then
        local raid=IsInRaid()
        for i=1,GetNumGroupMembers() do tryLend((raid and "raid" or "party")..i) end
    end
    if UNIT_EVENTS[event] then
        -- The member came into this unit, or the unit drawn live now shows someone else.
        if concernsShown(UNIT_EVENTS[event]) or modelUnit==UNIT_EVENTS[event] then profile.Refresh() end
    elseif event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" or event=="UNIT_MODEL_CHANGED" then
        if concernsShown(unit) then profile.Refresh() end
    else
        profile.Refresh()
    end
end)
