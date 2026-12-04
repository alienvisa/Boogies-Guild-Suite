-- A solo install, no self flag, no GUID, no cached appearance, and a
-- DressUpModel whose CanSetUnit declines every unit (Forever's answers nothing).
local noop=function() end
local card,listener,model,panel,scene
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
    if template=="BackdropTemplate" then panel=f end
    if not parent then listener=f end
    if kind=="DressUpModel" then model=f end
    if kind=="ModelScene" then
        assert(template=="PanningModelSceneMixinTemplate")
        scene=f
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
UnitGUID=function() return nil end
IsInRaid=function() return false end
GetNumGroupMembers=function() return 0 end
assert(loadfile("BoogiesGuildSuite/MemberFlyout.lua"))("BoogiesGuildSuite",addon)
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

