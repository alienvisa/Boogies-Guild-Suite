local noop=function() end
local function frame(parent)
    local f={parent=parent,shown=true}
    function f:IsShown() return self.shown end
    function f:Show() self.shown=true; if self.OnShow then self:OnShow() end end
    function f:Hide() self.shown=false end
    function f:SetShown(v) self.shown=v end
    function f:SetChecked(v) self.checked=v end
    function f:SetScript(k,fn) self[k]=fn end
    f.HookScript=f.SetScript
    -- Each side tab hangs from the window's corner, `y` down it.
    function f:SetPoint(_,other,_,_,y) self.anchor,self.y=other,y end
    function f:GetPoint() if self.anchor then return "TOPLEFT",self.anchor end end
    function f:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel()+1) or 1 end
    function f:SetFrameLevel(value) self.level=value end
    function f:SetFrameStrata(value) self.strata=value end
    function f:GetFrameStrata() return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
    function f:CreateTexture()
        return {SetAllPoints=noop,SetColorTexture=noop,SetSize=noop,Show=noop,Hide=noop,ClearAllPoints=noop,SetPoint=noop}
    end
    f.SetClipsChildren,f.EnableMouse=noop,noop
    f.SetMovable,f.SetClampedToScreen,f.RegisterForDrag,f.SetSize,f.SetAlpha,f.SetAllPoints=noop,noop,noop,noop,noop,noop
    f.SetNormalTexture,f.SetHighlightTexture,f.SetPushedTexture=noop,noop,noop
    f.RegisterEvent,f.UnregisterEvent,f.ClearAllPoints=noop,noop,noop
    return f
end
local event,regen,tab,craftTab,bankTab,dungeonTab,gamesTab
function CreateFrame(_,_,parent,template)
    local f=frame(parent)
    -- GuildWindow.lua's own two: the one that waits for the guild window, and the one that hears
    -- combat end.
    if not parent then if event then regen=f else event=f end end
    if template=="CommunitiesFrameTabTemplate" then
        if dungeonTab then gamesTab=f elseif bankTab then dungeonTab=f elseif craftTab then bankTab=f elseif tab then craftTab=f else tab=f end
        f.Icon={SetTexture=function(self,id) self.id=id end}
    end
    return f
end
function hooksecurefunc(obj,key,callback)
    if type(obj)=="string" then obj,key,callback=_G,obj,key end
    local fn=assert(obj[key])
    obj[key]=function(...) fn(...); callback(...) end
end
local logged={}
local b={Update=noop,Request=noop,Log=function(_,msg) logged[#logged+1]=msg end}
local opened={}
b.Window={Open=function(key,arg) opened[#opened+1]={key=key,arg=arg}; b.ShowBountyHost() end,
    Attach=function(page) b.attached=(b.attached or 0)+1; b.bounty=page end}
-- The Crafting Orders board, as Crafting/Window.lua makes it: Open brings its page up through
-- ShowCraftHost, then shows the recipe or order asked for.
local board={Attach=function(p) b.crafts=p end,Open=function(key,arg)
    if not b.ShowCraftHost() then return end
    if key=="recipes" then b.recipe=arg
    elseif key=="orders" then
        b.order=arg
        if arg=="gone" then b.Crafting:Print("That order is no longer listed.") end
    end
end}
b.Crafting={BindGuild=noop,Board=board,Print=function(_,msg) b.printed=msg end,PreviewBanners=function() b.previewed=true end,
Compat={RecipeFromLink=function(l) return tonumber(l:match("^spell:(%d+)")) end,
    OrderFromLink=function(l) return l:match("^addon:BoogiesGuildSuite:order:(.+)$") end},
ProfCatalog={recipes={[2329]={}}}}
b.Dungeons={Attach=function(p) b.dungeons=p end,Open=function(key) b.dungeonKey=key; b.ShowDungeonHost() end}
b.GuildBank={Build=function(p)
    p.Refresh=function() b.bankRefreshed=(b.bankRefreshed or 0)+1 end
    b.bank=p
end}
SetItemRef=noop
UISpecialFrames={}
local managed
ShowUIPanel=function(f) managed=f; f:Show() end
local combat=false
InCombatLockdown=function() return combat end
IsInGuild=function() return true end
local modifier=false
IsModifierKeyDown=function() return modifier end
C_Club={GetGuildClubId=function() return 5 end}
SlashCmdList={}
COMMUNITIES_FRAME_DISPLAY_MODES={CHAT="chat",ROSTER="roster",GUILD_INFO="info",MINIMIZED="min"}
RightSideTabMixin={OnClick=noop}
assert(loadfile("BoogiesGuildSuite/GuildWindow.lua"))("BoogiesGuildSuite",b)
local h=frame()
CommunitiesFrame=h
for _,key in ipairs({"PortraitOverlay","NineSlice","GuildDetailsFrame","GuildLogButton","CommunitiesControlFrame","CommunitiesList","ChatTab","RosterTab","GuildBenefitsTab","GuildInfoTab","GuildPreferredPlaySettingsTab"}) do h[key]=frame(h) end
h.GuildPreferredPlaySettingsTab:Hide()
function h:GetDisplayMode() return self.mode end
function h:IsShowingApplicantList() return false end
function h:UpdateCommunitiesTabs() self.GuildInfoTab:SetChecked(self.mode=="info") end
function h:SetDisplayMode(mode)
    if self.mode==mode then return end
    self.mode=mode
    self.GuildDetailsFrame:SetShown(mode=="info")
    self.GuildLogButton:SetShown(mode=="info")
    self.CommunitiesControlFrame:SetShown(mode=="info" or mode=="roster")
    self:UpdateCommunitiesTabs()
end
function h:UpdateSelectedClubInfo(id) self.id=id end
function h:GetSelectedClubId() return self.id end
function h:SelectClub(id) self:UpdateSelectedClubInfo(id) end
-- The addon never calls the window's own methods: run from an addon they would taint its fields,
-- and with them the member card's note editing. Only the player (asUser) does.
local byUser=false
for _,key in ipairs({"SetDisplayMode","UpdateCommunitiesTabs","SelectClub","UpdateSelectedClubInfo"}) do
    local fn=h[key]
    h[key]=function(...) assert(byUser,"the addon called the guild window's "..key); return fn(...) end
end
local function asUser(fn,...) byUser=true; fn(...); byUser=false end
asUser(h.SetDisplayMode,h,"info")
asUser(h.UpdateSelectedClubInfo,h,5)
event:OnEvent()
-- `b` is the tab right below `a` in the column: a tab's height and the gap between them further down.
local function below(a,b) return a.y and b.y and a.y-b.y==52 end
assert(tab:IsShown() and dungeonTab:IsShown() and below(h.GuildInfoTab,dungeonTab) and below(dungeonTab,tab) and not b.crafts)
assert(dungeonTab.tooltip=="Leaderboard")
-- No Games board here: its tab stays hidden.
assert(gamesTab and gamesTab.tooltip=="Games" and not gamesTab:IsShown())
-- The Leaderboard, above the Bounty Board, takes over the guild window too.
h.NineSlice:SetFrameLevel(500)
dungeonTab:OnClick()
assert(b.dungeons:IsShown() and b.dungeons.parent==h and b.dungeons:GetFrameStrata()=="DIALOG")
assert(dungeonTab.checked and not tab.checked and not craftTab.checked and not h.GuildInfoTab.checked)
-- The board covers the window's page, which is left as it was.
assert(h.mode=="info" and h.GuildDetailsFrame:IsShown())
-- The guild's emblem and the window's metal ring stay over the board, and go back when it hides.
for _,key in ipairs({"PortraitOverlay","NineSlice"}) do
    assert(h[key]:GetFrameStrata()=="DIALOG" and h[key]:GetFrameLevel()>b.dungeons:GetFrameLevel(), key)
end
-- The client restacks the guild window when it comes to the front: the page checks each frame and
-- puts the emblem back over itself, logging the first time.
b.dungeons:OnUpdate()
assert(#logged==1)
b.dungeons:SetFrameLevel(h.PortraitOverlay:GetFrameLevel()+5)
b.dungeons:OnUpdate()
assert(#logged==2 and logged[2]:find("slipped"))
for _,key in ipairs({"PortraitOverlay","NineSlice"}) do
    assert(h[key]:GetFrameLevel()>b.dungeons:GetFrameLevel()+50, key)
end
h.PortraitOverlay:SetFrameStrata("MEDIUM")
b.dungeons:OnUpdate()
assert(h.PortraitOverlay:GetFrameStrata()=="DIALOG" and #logged==2)
SlashCmdList.BOOGIESGUILDSUITE("raids")
assert(b.dungeonKey=="raids" and b.dungeons:IsShown())
b.HideDungeonHost()
assert(not b.dungeons:IsShown() and not dungeonTab.checked and h.GuildDetailsFrame:IsShown() and h.GuildInfoTab.checked)
assert(h.NineSlice:GetFrameStrata()=="MEDIUM" and h.NineSlice:GetFrameLevel()==500)
-- The Bounty Board tab takes over the guild window, the communities list included.
tab:SetFrameLevel(510)
h.GuildDetailsFrame:SetFrameLevel(700)
tab:OnClick()
assert(opened[1].key=="bounties" and opened[1].arg==nil and b.attached==1)
assert(b.bounty:IsShown() and b.bounty.parent==h and b.bounty:GetFrameStrata()=="DIALOG" and b.bounty:GetFrameLevel()>700)
assert(tab.checked and not craftTab.checked and not h.GuildInfoTab.checked)
assert(h.GuildDetailsFrame:IsShown() and h.GuildLogButton:IsShown() and h.CommunitiesControlFrame:IsShown())
tab:OnClick()
assert(b.bounty:IsShown() and b.attached==1 and #opened==2)
-- Crafting Orders takes its place.
assert(below(tab,craftTab) and craftTab.Icon.id==132763)
craftTab:OnClick()
assert(b.crafts:GetFrameStrata()=="DIALOG" and b.crafts:GetFrameLevel()>700)
assert(craftTab.checked and not tab.checked and b.crafts:IsShown() and not b.bounty:IsShown() and not h.GuildInfoTab.checked)
-- The Guild Bank, under Crafting Orders, takes its place beside the sidebar.
assert(b.crafts.parent==h)
assert(bankTab:IsShown() and below(craftTab,bankTab) and bankTab.tooltip=="Guild Bank")
bankTab:OnClick()
assert(b.bank:IsShown() and b.bankRefreshed==1 and b.bank:GetFrameStrata()=="DIALOG" and b.bank:GetFrameLevel()>700)
assert(bankTab.checked and not craftTab.checked and not tab.checked and not b.crafts:IsShown() and not h.GuildInfoTab.checked)
bankTab:OnClick()
assert(b.bankRefreshed==2)
craftTab:OnClick()
assert(b.crafts:IsShown() and not b.bank:IsShown() and not bankTab.checked)
SlashCmdList.BOOGIESGUILDSUITE("bank")
assert(b.bank:IsShown() and bankTab.checked and b.bankRefreshed==3)
craftTab:OnClick()
asUser(h.SetDisplayMode,h,"roster")
assert(h.CommunitiesControlFrame:IsShown() and not h.GuildLogButton:IsShown())
assert(not b.crafts:IsShown() and not craftTab.checked)
craftTab:OnClick()
asUser(h.SetDisplayMode,h,"info")
assert(not b.crafts:IsShown() and h.GuildInfoTab.checked and h.GuildDetailsFrame:IsShown() and h.GuildLogButton:IsShown())
h.GuildPreferredPlaySettingsTab:Show()
asUser(h.UpdateCommunitiesTabs,h)
assert(below(h.GuildPreferredPlaySettingsTab,dungeonTab) and below(dungeonTab,tab))
craftTab:OnClick()
asUser(h.UpdateSelectedClubInfo,h,9)
assert(not b.crafts:IsShown() and not tab:IsShown() and not bankTab:IsShown() and not dungeonTab:IsShown())
-- With another club selected, /bgs asks for the guild rather than selecting it itself.
SlashCmdList.BOOGIESGUILDSUITE("")
assert(not b.bounty:IsShown() and b.printed:find("select it in the guild window") and h:GetSelectedClubId()==9)
b.printed=nil
-- /bgs, a bounty's chat link and Create bounty open the board.
asUser(h.SelectClub,h,5)
SlashCmdList.BOOGIESGUILDSUITE("")
assert(opened[4].key=="bounties" and b.bounty:IsShown() and tab.checked and h:GetSelectedClubId()==5)
SetItemRef("addon:BoogiesGuildSuite:bounty:anna lemon~5~mordrek","[Open]","LeftButton")
assert(opened[5].key=="bounties" and opened[5].arg=="anna lemon~5~mordrek" and b.bounty:IsShown())
-- Window.Close puts it away and gives the guild info back.
b.HideBountyHost()
assert(not b.bounty:IsShown() and not tab.checked and h.GuildDetailsFrame:IsShown())
-- A recipe link clicked in chat opens the Crafting Orders page on that recipe; a modified click,
-- another link, or a recipe outside the catalog does not.
SetItemRef("spell:2329:0","[Elixir]","LeftButton")
assert(b.recipe==2329 and b.crafts:IsShown() and craftTab.checked)
b.recipe=nil
modifier=true
SetItemRef("spell:2329:0","[Elixir]","LeftButton")
modifier=false
SetItemRef("spell:2329:0","[Elixir]","RightButton")
SetItemRef("item:2329:0","[Elixir]","LeftButton")
SetItemRef("spell:999:0","[Other]","LeftButton")
assert(b.recipe==nil)
-- An order link, or a click on its banner, opens that order, in combat too.
asUser(h.UpdateSelectedClubInfo,h,5)
SetItemRef("addon:BoogiesGuildSuite:order:6B10C0A8B5A01","[View order]","LeftButton")
assert(b.order=="6B10C0A8B5A01" and b.crafts:IsShown() and craftTab.checked and b.recipe==nil and not b.printed)
b.order=nil
SetItemRef("addon:OtherAddon:order:1","[x]","LeftButton")
SetItemRef("addon:BoogiesGuildSuite:order:1","[x]","RightButton")
assert(b.order==nil)
b.ShowOrder("gone")
assert(b.order=="gone" and b.printed:find("no longer"))
combat,b.order=true,nil
b.ShowOrder("later")
assert(b.order=="later")
-- The Bounty Board and the Guild Bank open in combat too.
asUser(h.SetDisplayMode,h,"roster")
b.printed=nil
SlashCmdList.BOOGIESGUILDSUITE("")
assert(b.bounty:IsShown() and not b.printed)
SlashCmdList.BOOGIESGUILDSUITE("bank")
assert(b.bank:IsShown() and not b.bounty:IsShown())
SlashCmdList.BOOGIESGUILDSUITE("")
assert(b.bounty:IsShown() and not b.printed)
-- A closed window opens too, by hand (the client's panel manager refuses an addon in combat),
-- and Escape closes it meanwhile.
h:Hide()
b.bounty:Hide()
b.printed=nil
SlashCmdList.BOOGIESGUILDSUITE("")
assert(h:IsShown() and b.bounty:IsShown() and not b.printed and managed==nil)
assert(#UISpecialFrames==1 and UISpecialFrames[1]=="CommunitiesFrame")
-- Once combat ends the manager takes it over, on the same page, and Escape is the manager's again.
combat=false
regen.OnEvent(regen,"PLAYER_REGEN_ENABLED")
assert(managed==h and h:IsShown() and b.bounty:IsShown() and #UISpecialFrames==0)
SlashCmdList.BOOGIESGUILDSUITE("banner")
assert(b.previewed)
b.Options={Open=function() b.optionsOpened=true end}
SlashCmdList.BOOGIESGUILDSUITE("options")
assert(b.optionsOpened)
print("Passed chat recipe and order links, native side-tab placement, guild-only visibility, selection and return navigation.")
