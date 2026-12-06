-- A solo install, no self flag, no GUID, no cached appearance, and a
-- DressUpModel whose CanSetUnit declines every unit (Forever's answers nothing).
local noop=function() end
local card,listener,model,panel,scene,newScene,looker
local loose={}
local scenes={}
local methods,missing,said={},{},{}
local function widget()
    return setmetatable({scripts={}}, {__index=function(_,k) if missing[k] then return nil end return methods[k] or noop end})
end
function methods:SetScript(k,fn) self.scripts[k]=fn end
methods.HookScript=methods.SetScript
methods.CreateTexture=widget
methods.CreateFontString=widget
function methods:GetFrameLevel() return 1 end
function methods:GetEffectiveScale() return 1 end
function methods:GetWidth() return 300 end
function methods:GetRight() return rawget(self,"right") end
function methods:SetPoint(point) self.anchor=point end
function methods:SetAlpha(a) self.alpha=a end
function methods:SetParent(p) self.parent=p end
function methods:IsVisible() return true end
function methods:GetClubId() return 7 end
function methods:GetMemberInfo() return self.info end
function methods:CanSetUnit() return false end
function methods:SetAutoDress(value) self.dressed=value end
function methods:SetUnit(unit) self.unit=unit end
function methods:SetCamera(n) self.camera=n end
function methods:ClearModel() self.unit=nil end
function methods:Show() self.visible=true end
function methods:Hide() self.visible=false end
function methods:SetText(t) self.text=t; said[t]=true end
function methods:SetDisplayInfo(id) self.display=id end
function methods:Undress() self.worn={} end
function methods:TryOn(item) self.worn[#self.worn+1]=item end
function CreateFrame(kind,_,parent,template)
    local f=widget()
    f.parent=parent
    if template=="BackdropTemplate" then panel=f end
    if not parent then listener=f; loose[#loose+1]=f end
    if kind=="DressUpModel" then model=f end
    if kind=="ModelScene" then
        assert(template=="PanningModelSceneMixinTemplate")
        scenes[#scenes+1]=f
        scene=scene or f
        if newScene then newScene(f) end
    end
    return f
end
UIParent=widget()
UIParent.GetWidth=function() return 1400 end
card=widget()
card.info={name="Sticky-Tickle"}
CommunitiesFrame={GuildMemberDetailFrame=card}
C_Club={GetGuildClubId=function() return 7 end}
UnitSex=function() return 3 end
GetInventoryItemLink=noop
GetInventorySlotInfo=noop
function hooksecurefunc(obj,k,fn) obj[k]=fn end
local logged={}
local addon={Crafting={Compat={IsSecret=function() return false end},BindGuild=noop,
    Professions={Get=noop},ProfCatalog={professions={}}},Profile={Get=noop,Request=noop},
    Log=function(cat,fmt,...) logged[#logged+1]="["..cat.."]  "..string.format(fmt,...) end}
local function wasLogged(pattern) for _,l in ipairs(logged) do if l:find(pattern) then return true end end end
assert(loadfile("BoogiesGuildSuite/Bounty.lua"))("BoogiesGuildSuite",addon)
local units={player={"Sticky","Tickle"}}
function UnitFullName(unit) local u=units[unit] if u then return u[1],u[2] end end
function UnitIsPlayer(unit) return units[unit]~=nil end
local hidden={}
function UnitIsVisible(unit) return not hidden[unit] end
function UnitIsUnit(a,b) return a==b end
local clock=0
function GetTime() return clock end
UnitGUID=function() return nil end
IsInRaid=function() return false end
GetNumGroupMembers=function() return 0 end
assert(loadfile("BoogiesGuildSuite/MemberFlyout.lua"))("BoogiesGuildSuite",addon)
looker=loose[#loose-1]
listener.scripts.OnEvent(nil,"ADDON_LOADED")
assert(model.visible and model.unit=="player" and model.dressed and model.camera==0)
card.info={name="Sticky Lemon"}
card:DisplayMember()
assert(model.visible==false)
card.info={name="Sticky Tickle",isSelf=true}
card:DisplayMember()
assert(model.visible and model.unit=="player")
-- A guildmate out of range: the dressing room scene draws the player's character as the guildmate's
-- race, undressed and put in their shared gear.
local actor,refuse,sceneID,asked
C_CreatureInfo={GetRaceInfo=function(id) if id==4 then return {clientFileString="NightElf"} end end}
function scene:ClearScene() actor=nil end
function scene:TransitionToModelSceneID(id) sceneID=id end
function scene:GetPlayerActor(_,_,race,sex)
    asked={race,sex}
    actor=widget()
    function actor:SetModelByUnit(unit,_,dressed,_,_,_,race) self.unit,self.dressed,self.race=unit,dressed,race; return not refuse end
    function actor:SetOnModelLoadedCallback(fn) self.loaded=fn end
    return actor
end
UnitGUID=function() return nil end
IsInRaid=function() return false end
GetNumGroupMembers=function() return 0 end
ITEM_QUALITY_COLORS={}
addon.Crafting.ProfDirectory={DisplayName=tostring}
addon.Crafting.Compat.GetItemInfo=noop
local shared={time=1,race=4,sex=1,items={[5]="item:42:0",[16]="item:123:9"}}
addon.Profile.Get=function(key) if key=="Far Lemon" then return shared end end
card.info={name="Far Lemon",guid="Player-1"}
card:DisplayMember()
assert(scene.visible and not model.visible and sceneID==596 and asked[1]=="NightElf" and asked[2]==3)
assert(actor.unit=="player" and actor.race==4 and actor.dressed==false and #actor.worn==2)
assert(said["Gear preview, not their face"] and wasLogged("Far Lemon  ·  preview as NightElf: built"))
actor.worn=nil
actor.loaded()                                -- dressed again once the model is there
assert(#actor.worn==2)
-- Not for the other sex, a race the client does not know, or a model it refuses.
local function unbuilt()
    shared.time=shared.time+1
    card.info={name="Far Lemon",guid="Player-"..shared.time}
    scene.visible=nil
    card:DisplayMember()
    return scene.visible==false and model.visible==false
end
shared.sex=0
assert(unbuilt())
shared.sex=nil
assert(unbuilt())
shared.sex,shared.race=1,99
assert(unbuilt())
shared.race,refuse=4,true
assert(unbuilt() and wasLogged("preview as NightElf: refused"))
refuse=nil
-- A snapshot from an older version has only a model ID, which draws a bare mesh: no model.
shared={time=2,display=81,items={[5]="item:42:0"}}
card.info={name="Far Lemon",guid="Player-2"}
card:DisplayMember()
assert(model.visible==false and scene.visible==false and rawget(model,"display")==nil and said["Model shows when they are nearby"])
-- A snapshot with the outfit as worn: each slot's appearance goes onto the preview.
local applied={}
ItemUtil={CreateItemTransmogInfo=function(a,b,c) return {a,b,c} end}
methods.SetItemTransmogInfo=function(self,info,slot) applied[slot]=info end
shared={time=3,race=4,sex=1,mog={[1]={500,0,0},[16]={900,0,77}},items={[16]="item:123:9"}}
card.info={name="Far Lemon",guid="Player-3"}
card:DisplayMember()
assert(applied[1][1]==500 and applied[16][3]==77 and #actor.worn==0)
-- A scene that errors leaves the card without a model.
shared={time=4,race=4,sex=1,items={[5]="item:42:0",[16]="item:123:9"}}
local clear=scene.ClearScene
scene.ClearScene=function() error("no scene") end
said["Model shows when they are nearby"]=nil
assert(unbuilt() and said["Model shows when they are nearby"])
scene.ClearScene=clear
-- Drawn live again, the scene makes way; the flyout hidden and shown sets the model anew.
card.info={name="Sticky Tickle",isSelf=true}
shared={time=5,race=4,sex=1,items={}}
card:DisplayMember()
assert(scene.visible==false and model.visible and model.unit=="player")
model.unit=nil
card:DisplayMember()
assert(rawget(model,"unit")==nil)
panel.scripts.OnHide(panel)
card:DisplayMember()
assert(model.unit=="player")
-- The card gives no GUID: a guildmate in the target is found by name and drawn live. Targeting
-- them with the card open redraws it.
local timers=0
C_Timer={After=function(_,fn) timers=timers+1 fn() end}
units.target={"Near","Lemon"}
hidden.target=true
card.info={name="Near Lemon"}
card:DisplayMember()
assert(model.visible==false and wasLogged("%[Card%]  Near Lemon  ·  in target but out of sight  ·  the card gives no GUID"))
hidden.target=nil
units.target=nil
card:DisplayMember()
assert(model.visible==false and wasLogged("%[Card%]  Near Lemon  ·  not nearby, no model"))
units.target={"Near","Lemon"}
listener.scripts.OnEvent(nil,"PLAYER_TARGET_CHANGED")
assert(timers==1)
assert(model.visible and model.unit=="target" and wasLogged("%[Card%]  Near Lemon  ·  drawn live from target"))
units.target=nil
-- Close enough for a nameplate: drawn live, and remembered once the model loads.
local remembered={}
addon.Profile.Remember=function(key,unit) remembered[#remembered+1]={key,unit} end
C_NamePlate={GetNamePlates=function() return {{namePlateUnitToken="nameplate3"}} end}
UnitGUID=function(unit) if unit=="nameplate3" then return "Player-4" end end
card.info={name="Far Lemon",guid="Player-4"}
card:DisplayMember()
assert(model.unit=="nameplate3")
model.scripts.OnModelLoaded(model)
assert(#remembered==1 and remembered[1][1]=="Far Lemon" and remembered[1][2]=="nameplate3")
-- Each model is framed as it loads (the camera kept the last model's framing), and the wheel
-- zooms between the whole figure and close up; another member starts from the whole figure.
local refreshed=0
methods.RefreshCamera=function() refreshed=refreshed+1 end
methods.SetPortraitZoom=function(self,z) self.zoom=z end
model.scripts.OnModelLoaded(model)
assert(refreshed==1 and model.zoom==0 and model.camera==0)
local function wheel(delta,times) for _=1,times do model.scripts.OnMouseWheel(model,delta) end end
wheel(1,3)
assert(math.abs(model.zoom-0.3)<1e-9)
wheel(1,20)
assert(math.abs(model.zoom-0.9)<1e-9)
model.scripts.OnModelLoaded(model)            -- a reload keeps the zoom
assert(math.abs(model.zoom-0.9)<1e-9)
wheel(-1,20)
assert(model.zoom==0)
wheel(1,2)
card.info={name="Sticky Tickle",isSelf=true}
card:DisplayMember()
assert(model.zoom==0)
-- Without portrait zoom, the wheel moves the camera from where the load framed it.
missing.SetPortraitZoom=true
methods.GetCameraDistance=function() return 5 end
methods.SetCameraDistance=function(self,d) self.distance=d end
model.scripts.OnModelLoaded(model)
wheel(1,1)
assert(math.abs(model.distance-4.7)<1e-9)
missing.SetPortraitZoom=nil
methods.RefreshCamera,methods.SetPortraitZoom,methods.GetCameraDistance,methods.SetCameraDistance=nil,nil,nil,nil
card.info={name="Far Lemon",guid="Player-4"}
card:DisplayMember()
-- Nameplates for other players do not redraw the flyout; the shown member's do.
timers=0
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_ADDED","nameplate9")
listener.scripts.OnEvent(nil,"UPDATE_MOUSEOVER_UNIT")
assert(timers==0)
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_REMOVED","nameplate3")
assert(timers==1)
print("Solo player model, missing roster identifiers, full surname match, member switching and shared race models, worn outfits, nameplate live models and event filtering passed.")

-- A guildmate of the other sex cannot be drawn on the player's body. A player of that sex in sight
-- lends theirs, built as each race guildmates of that sex are drawn as, and kept for the session.
local SECRET={}
addon.Crafting.Compat.IsSecret=function(...)
    for i=1,select("#",...) do if select(i,...)==SECRET then return true end end
    return false
end
local files={[2]="Orc",[4]="NightElf",[6]="Tauren",[7]="Gnome"}
C_CreatureInfo.GetRaceInfo=function(id) return files[id] and {clientFileString=files[id]} end
local looks={
    ["Tall Lemon"]={time=1,race=6,sex=0,items={[5]="item:42:0",[19]="item:5976:0"}},
    ["Green Lemon"]={time=1,race=2,sex=0,items={[7]="item:77:0"}},
    ["Far Lemon"]={time=1,race=4,sex=1,items={[5]="item:42:0"}},
}
addon.Profile.Get=function(key) return looks[key] end
addon.Profile.EachPreview=function(fn) for key,p in pairs(looks) do fn(key,p) end end
local sexes,races,guildies,ready,refuseBody={},{},{},true
UnitSex=function(unit) if sexes[unit]~=nil then return sexes[unit] end return 3 end
UnitRace=function(unit) return "Race","Race",races[unit] end
UnitIsInMyGuild=function(unit) return guildies[unit] end
IsUnitModelReadyForUI=function() return ready end
InCombatLockdown=function() return false end
IsInInstance=function() return false end
newScene=function(f)
    function f:TransitionToModelSceneID(id) self.sceneID=id; self.transitions=(rawget(self,"transitions") or 0)+1 end
    function f:ClearScene() self.cleared,self.actor=true,nil end
    function f:GetPlayerActor(_,_,file,sex)
        local a=widget()
        a.file,a.sex=file,sex
        function a:SetModelByUnit(unit,_,dressed,_,_,_,race) self.unit,self.dressed,self.race=unit,dressed,race; return not refuseBody end
        function a:SetOnModelLoadedCallback(fn) self.loaded=fn end
        self.actor=a
        return a
    end
end
local function mouseover() listener.scripts.OnEvent(nil,"UPDATE_MOUSEOVER_UNIT") end
card.info={name="Tall Lemon"}
card:DisplayMember()
assert(model.visible==false and scene.visible==false and said["Loads when any male player is nearby"])
assert(wasLogged("Tall Lemon  ·  no Tauren male body yet"))
-- A player of the player's own sex lends nothing; nor one in combat, in an instance, out of sight,
-- whose model the client does not have yet, or whose sex is secret.
units.mouseover={"Pass","By"}
sexes.mouseover,races.mouseover=3,2
mouseover()
sexes.mouseover=2
InCombatLockdown=function() return true end
mouseover()
InCombatLockdown=function() return false end
IsInInstance=function() return true end
mouseover()
IsInInstance=function() return false end
hidden.mouseover=true
mouseover()
hidden.mouseover=nil
ready=false
mouseover()
ready=SECRET
mouseover()
ready=true
sexes.mouseover=SECRET
mouseover()
sexes.mouseover=2
assert(#scenes==1)
-- A male player in sight lends a body for each race male guildmates are drawn as; the card
-- waiting for one draws it. The guild tabard is left off a body from outside the guild.
mouseover()
assert(#scenes==3)
local tauren,orc
for _,s in ipairs(scenes) do
    local a=rawget(s,"actor")
    if a and a.file=="Tauren" then tauren=s elseif a and a.file=="Orc" then orc=s end
end
assert(tauren.actor.sex==2 and tauren.actor.unit=="mouseover" and tauren.actor.race==6 and tauren.actor.dressed==false)
assert(orc.actor.sex==2 and rawget(orc.actor,"race")==nil, "the lender's own race keeps their customizations")
assert(tauren.parent==panel and tauren.visible and orc.visible==false and orc.parent~=panel)
assert(#tauren.actor.worn==1 and tauren.actor.worn[1]=="item:42:0")
assert(said["Gear preview, not their face"] and wasLogged("Borrowed a Tauren male body from a player in sight$"))
assert(wasLogged("Tall Lemon  ·  preview as Tauren on a borrowed body: built"))
-- The lender gone, the body stays: dressed again on each load in the card, put away out of it.
units.mouseover=nil
tauren.actor.worn=nil
tauren.actor.loaded()
assert(#tauren.actor.worn==1)
orc.visible=true
orc.actor.loaded()
assert(orc.visible==false)
-- Each body serves every guildmate of its race and sex, framed afresh each time.
card.info={name="Green Lemon"}
card:DisplayMember()
assert(orc.visible and orc.parent==panel and tauren.visible==false and orc.actor.worn[1]=="item:77:0")
local framed=tauren.transitions
card.info={name="Tall Lemon"}
card:DisplayMember()
assert(tauren.visible and orc.visible==false and tauren.transitions==framed+1 and #scenes==3)
-- A guildmate of the player's sex is still drawn on the player's own body.
card.info={name="Far Lemon"}
card:DisplayMember()
assert(scene.visible and tauren.visible==false and actor.unit=="player")
-- A body lent from inside the guild keeps the guild tabard. The races are gathered again only
-- every half minute.
looks["Small Lemon"]={time=1,race=7,sex=0,mog={[5]={500,0,0},[19]={600,0,0}},items={[19]="item:5976:0"}}
units.mouseover={"Guild","Mate"}
races.mouseover,guildies.mouseover=7,true
mouseover()
assert(#scenes==3)
clock=clock+30
mouseover()
assert(#scenes==4 and rawget(scenes[4],"actor").file=="Gnome" and rawget(rawget(scenes[4],"actor"),"race")==nil)
assert(wasLogged("Borrowed a Gnome male body from a player in sight in the guild"))
for k in pairs(applied) do applied[k]=nil end
card.info={name="Small Lemon"}
card:DisplayMember()
assert(applied[5] and applied[19])
looks["Tall Lemon"]={time=2,race=6,sex=0,mog={[5]={500,0,0},[19]={600,0,0}},items={[19]="item:5976:0"}}
for k in pairs(applied) do applied[k]=nil end
card.info={name="Tall Lemon"}
card:DisplayMember()
assert(applied[5] and not applied[19])
-- A body the client refuses is tried again on the next player in sight, in the same scene.
looks["Elf Lemon"]={time=1,race=4,sex=0,items={}}
clock=clock+30
units.nameplate5={"Near","By"}
sexes.nameplate5,races.nameplate5=2,4
refuseBody=true
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_ADDED","nameplate5")
assert(#scenes==5 and scenes[5].visible==false and wasLogged("Could not borrow a NightElf male body: refused"))
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_ADDED","nameplate5")
assert(#scenes==5 and rawget(scenes[5],"cleared"))
refuseBody=nil
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_ADDED","nameplate5")
assert(#scenes==5 and wasLogged("Borrowed a NightElf male body from a player in sight$"))
listener.scripts.OnEvent(nil,"NAME_PLATE_UNIT_ADDED","nameplate5")
assert(#scenes==5)
assert(not wasLogged("Borrowing a body failed"))
-- No mouseover needed: players already in sight are looked over, on the next frame for a card
-- waiting for a body, then every couple of seconds, so one whose model is not loaded yet lends later.
local function frames(...) for _,elapsed in ipairs({...}) do looker.scripts.OnUpdate(looker,elapsed) end end
local function count(pattern) local n=0 for _,l in ipairs(logged) do if l:find(pattern) then n=n+1 end end return n end
assert(count("Could not borrow a NightElf male body: refused")==1, "a refusal is logged once")
files[8]="Troll"
looks["Troll Lemon"]={time=1,race=8,sex=0,items={[5]="item:42:0"}}
clock=clock+30
units.mouseover=nil
units.nameplate7={"Stand","Still"}
sexes.nameplate7,races.nameplate7=2,2
C_NamePlate.GetNamePlates=function() return {{namePlateUnitToken="nameplate7"}} end
ready=false
said["Loads when any male player is nearby"]=nil
card.info={name="Troll Lemon"}
card:DisplayMember()
assert(#scenes==5 and said["Loads when any male player is nearby"])
frames(0.01)
assert(#scenes==5, "not until the client has their model")
ready=true
frames(1)
assert(#scenes==5)
frames(1)
local troll=scenes[6]
assert(troll and rawget(troll,"actor").file=="Troll" and rawget(troll,"actor").unit=="nameplate7")
assert(troll.parent==panel and troll.visible and said["Gear preview, not their face"])
assert(wasLogged("Troll Lemon  ·  preview as Troll on a borrowed body: built"))
-- Nothing missing: nobody is looked over.
frames(30,30)
assert(#scenes==6)
-- A body missing with no card waiting is looked for every ten seconds, from the group's targets too.
looks["Big Lemon"]={time=1,race=6,sex=1,items={}}
looks["Huge Lemon"]={time=1,race=8,sex=1,items={}}
clock=clock+30
UnitSex=function(unit) if unit=="player" then return 2 end if sexes[unit]~=nil then return sexes[unit] end return 3 end
GetNumGroupMembers=function() return 2 end
units.party1target={"Her","There"}
sexes.party1target,races.party1target=3,6
frames(5)
assert(#scenes==6)
frames(5)
-- Far Lemon is a female night elf too: one female player lends all three.
assert(#scenes==9 and rawget(scenes[7],"actor").unit=="party1target")
assert(wasLogged("Borrowed a Tauren female body") and wasLogged("Borrowed a Troll female body")
    and wasLogged("Borrowed a NightElf female body"))
assert(not wasLogged("Looking for a body failed"))
print("Other-sex guildmates drawn on bodies lent by players in sight, kept, reused, refused and without a stranger's guild crest passed.")

panel.scripts.OnShow(panel)
panel.scripts.OnUpdate(panel)
assert(panel.alpha==0)
card.right=1250
panel.scripts.OnUpdate(panel)
assert(panel.anchor=="TOPRIGHT" and panel.alpha==1)
-- ClassicUI docks the visible card after our DisplayMember hook.
card.right=620
panel.scripts.OnUpdate(panel)
assert(panel.anchor=="TOPLEFT" and panel.alpha==1)
card.right=1350
panel.scripts.OnUpdate(panel)
assert(panel.anchor=="TOPRIGHT")
print("Flyout tracks delayed docking and screen edges without another roster click.")

