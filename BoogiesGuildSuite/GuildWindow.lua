local _, board = ...
local log = board.Log or function() end
local host, tab, page, craftTab, craftPage, bountyPage, bankTab, bankPage, dungeonTab, dungeonPage
local sides = {"ChatTab","RosterTab","GuildBenefitsTab","GuildInfoTab","GuildPreferredPlaySettingsTab"}
-- These are the native children listed by Forever's GUILD_INFO display mode.
-- Crafting Orders and the Guild Bank own the content area beside the communities sidebar; the
-- Dungeons & Raids board and the Bounty Board need the room and cover the sidebar too. The side
-- tabs stay visible to switch back.
local infoChildren = {"GuildDetailsFrame","GuildLogButton","CommunitiesControlFrame"}
local restoreShown = {}
local function hideInfoChild(child)
    if child:IsShown() then
        restoreShown[child] = true
        child:Hide()
    end
end
local function boardShown()
    return craftPage:IsShown() or bountyPage:IsShown() or bankPage:IsShown() or dungeonPage:IsShown()
end
local function hideBoard()
    craftPage:Hide()
    bountyPage:Hide()
    bankPage:Hide()
    dungeonPage:Hide()
    for child in pairs(restoreShown) do
        if host:GetDisplayMode() == COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO then
            child:Show()
        end
        restoreShown[child] = nil
    end
end
local function guildSelected()
    local id = C_Club.GetGuildClubId()
    return id and host:GetSelectedClubId() == id
end
local function updateTabs()
    local last
    if guildSelected() then
        for _, key in ipairs(sides) do
            local side = host[key]
            if side and side:IsShown() then last = side end
        end
    end
    local dungeons = board.Dungeons ~= nil
    dungeonTab:SetShown(last ~= nil and dungeons)
    tab:SetShown(last ~= nil)
    craftTab:SetShown(last ~= nil)
    bankTab:SetShown(last ~= nil and board.GuildBank ~= nil)
    if last then
        -- Dungeons & Raids first, the Bounty Board beneath it.
        local top = dungeons and dungeonTab or tab
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT",last,"BOTTOMLEFT",0,-20)
        if dungeons then
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT",dungeonTab,"BOTTOMLEFT",0,-20)
        end
    else
        hideBoard()
    end
    if boardShown() then host.GuildInfoTab:SetChecked(false) end
    tab:SetChecked(bountyPage:IsShown())
    dungeonTab:SetChecked(dungeonPage:IsShown())
    craftTab:SetChecked(craftPage:IsShown())
    bankTab:SetChecked(bankPage:IsShown())
end
local function close()
    if boardShown() then
        hideBoard()
        host:UpdateCommunitiesTabs()
    end
end
-- Opens Crafting Orders, or the Bounty Board, the Dungeons & Raids board or the Guild Bank when
-- `which` is its page, in the guild window.
local function open(which)
    if not host or not guildSelected() then return end
    which = which or craftPage
    if which == bountyPage and not board.Window then return end
    if which == bankPage and not (board.GuildBank and board.GuildBank.Build) then return end
    if which == dungeonPage and not board.Dungeons then return end
    if host:GetDisplayMode() == COMMUNITIES_FRAME_DISPLAY_MODES.MINIMIZED then
        host.MaximizeMinimizeFrame.MaximizeButton:Click()
    end
    -- Use the guild-info pane as the backing surface so chat input never
    -- captures keys while someone is filling out a posting.
    host:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO)
    page = which
    -- The native content has multiple frame levels, and UI skins can
    -- change them after load. Stack with the visible side tabs on each open.
    page:SetFrameStrata("DIALOG")
    page:SetFrameLevel(math.max(tab:GetFrameLevel(),host.GuildInfoTab:GetFrameLevel(),
        host.GuildDetailsFrame:GetFrameLevel()) + 1)
    if page == craftPage then
        board.Crafting.BindGuild()
        if not page.List then board.Crafting.Build(page) end
    elseif page == bankPage then
        if not page.Refresh then board.GuildBank.Build(page) end
    elseif page == dungeonPage then
        board.Dungeons.Attach(page)
    else
        board.Window.Attach(page)
    end
    page:Show()
    log("Window", page == craftPage and "Opened Crafting Orders" or page == bankPage and "Opened the Guild Bank"
        or page == dungeonPage and "Opened Dungeons & Raids" or "Opened the Bounty Board")
    for _, key in ipairs(infoChildren) do hideInfoChild(host[key]) end
    if page == craftPage then page:List() end
    if page == bankPage then page:Refresh() end
    updateTabs()
end
-- Opens the Bounty Board, composing a bounty on `info` when given.
local function openBounties(info)
    if not board.Window then return end
    board.Update()
    board.Request()
    if board.Ledger then board.Ledger.Request() end
    if info then board.Window.Open("bounties", { compose = info }) else board.Window.Open("bounties") end
end
board.OpenBounties = openBounties
local function makePage()
    local page = CreateFrame("Frame",nil,host)
    page:SetPoint("TOPLEFT",host.CommunitiesList,"TOPRIGHT",5,0)
    page:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-5,4)
    -- Own the background directly so an inset skin cannot add a foreground shade.
    local base = page:CreateTexture(nil,"BACKGROUND",nil,-8)
    base:SetAllPoints()
    base:SetColorTexture(0.10,0.10,0.10,1)
    page:EnableMouse(true)
    page:SetClipsChildren(true)
    page:Hide()
    return page
end
-- The Bounty Board's page: the whole inside of the guild window, sidebar included. It does not
-- clip: its tabs hang below the window.
local function makeBountyPage()
    local page = CreateFrame("Frame",nil,host)
    page:SetPoint("TOPLEFT",host.CommunitiesList,"TOPLEFT",0,0)
    page:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-5,4)
    page:EnableMouse(true)
    page:Hide()
    return page
end
local function attach()
    if host or not CommunitiesFrame then return end
    host = CommunitiesFrame
    craftPage = makePage()
    bountyPage = makeBountyPage()
    bankPage = makePage()
    dungeonPage = makeBountyPage()
    page = craftPage
    tab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    tab.Icon:SetTexture("Interface\\AddOns\\BoogiesGuildSuite\\BountySkull")
    tab.tooltip = "Bounty Board"
    tab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        openBounties()
    end)
    craftTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    craftTab.Icon:SetTexture(132763)
    craftTab.tooltip = "Crafting Orders"
    craftTab:SetPoint("TOPLEFT",tab,"BOTTOMLEFT",0,-20)
    craftTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        open()
    end)
    bankTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    bankTab.Icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10_Blue")
    bankTab.tooltip = "Guild Bank"
    bankTab:SetPoint("TOPLEFT",craftTab,"BOTTOMLEFT",0,-20)
    bankTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        open(bankPage)
    end)
    dungeonTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    dungeonTab.Icon:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
    dungeonTab.tooltip = "Dungeons & Raids"
    dungeonTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        if board.Dungeons then board.Dungeons.Open() end
    end)
    for _, key in ipairs(infoChildren) do
        host[key]:HookScript("OnShow",function(child)
            if page:IsShown() and host:GetDisplayMode() == COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO then
                hideInfoChild(child)
            end
        end)
    end
    hooksecurefunc(host,"UpdateCommunitiesTabs",updateTabs)
    hooksecurefunc(host,"SetDisplayMode",close)
    hooksecurefunc(host,"UpdateSelectedClubInfo",function()
        if not guildSelected() then close() end
        updateTabs()
    end)
    host:HookScript("OnHide",hideBoard)
    host:HookScript("OnShow",updateTabs)
    updateTabs()
end
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent",function(self)
    attach()
    if host then self:UnregisterEvent("ADDON_LOADED") end
end)
-- Shows the Bounty Board's page in the guild window, opening the window when needed. Window.Open
-- calls this; it says whether the page is up.
function board.ShowBountyHost()
    if bountyPage and bountyPage:IsShown() then return true end
    if InCombatLockdown() then
        board.Crafting:Print("The Bounty Board can be opened once you leave combat.")
        return false
    end
    if not IsInGuild() then
        board.Crafting:Print("The Bounty Board opens in the guild window: join a guild to use it.")
        return false
    end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then ToggleGuildFrame() end
    attach()
    local id = C_Club.GetGuildClubId()
    if not (host and host:IsShown() and id) then return false end
    host:SelectClub(id)
    open(bountyPage)
    return bountyPage:IsShown()
end
function board.HideBountyHost()
    if bountyPage and bountyPage:IsShown() then close() end
end
-- The same for the Dungeons & Raids board (Dungeons/Window.lua).
function board.ShowDungeonHost()
    if dungeonPage and dungeonPage:IsShown() then return true end
    if InCombatLockdown() then
        board.Crafting:Print("Dungeons & Raids can be opened once you leave combat.")
        return false
    end
    if not IsInGuild() then
        board.Crafting:Print("Dungeons & Raids opens in the guild window: join a guild to use it.")
        return false
    end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then ToggleGuildFrame() end
    attach()
    local id = C_Club.GetGuildClubId()
    if not (host and host:IsShown() and id) then return false end
    host:SelectClub(id)
    open(dungeonPage)
    return dungeonPage:IsShown()
end
function board.HideDungeonHost()
    if dungeonPage and dungeonPage:IsShown() then close() end
end
-- Opens the Bounty Board (composing for `info` when given), or with `recipe` or `order` that recipe
-- or craft order on the Crafting Orders page.
local function showBoard(info, recipe, order, crafting)
    if not crafting and recipe == nil and order == nil then return openBounties(info) end
    if InCombatLockdown() or not IsInGuild() then return end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then ToggleGuildFrame() end
    attach()
    local id = C_Club.GetGuildClubId()
    if host and host:IsShown() and id then
        host:SelectClub(id)
        open()
        if order and craftPage:IsShown() then
            if craftPage:ShowOrder(order) then
                log("Window", "Opened order %s", order)
            else
                board.Crafting:Print("That order is no longer listed.")
            end
        end
        if recipe and craftPage:IsShown() and craftPage.ShowRecipe and craftPage:ShowRecipe(recipe) then
            log("Window", "Opened recipe %d from a chat link", recipe)
        end
    end
end
-- Opens the Guild Bank page in the guild window.
function board.ShowGuildBank()
    if InCombatLockdown() or not IsInGuild() then return end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then ToggleGuildFrame() end
    attach()
    local id = C_Club.GetGuildClubId()
    if host and host:IsShown() and id then
        host:SelectClub(id)
        open(bankPage)
    end
end
-- Opens one craft order, from its banner or its chat link.
function board.ShowOrder(id)
    if InCombatLockdown() then
        board.Crafting:Print("The order can be opened once you leave combat.")
        return
    end
    showBoard(nil, nil, id)
end
-- A recipe link clicked in chat opens that recipe, ready to order, and an order link opens the
-- order. A modified click (shift to
-- link it on, ctrl to preview) stays the client's.
if SetItemRef and hooksecurefunc then
    hooksecurefunc("SetItemRef", function(link, _, button)
        if button == "RightButton" or (IsModifierKeyDown and IsModifierKeyDown()) then return end
        local craft = board.Crafting
        if not (craft and craft.Compat) then return end
        local bounty = type(link) == "string" and link:match("^addon:BoogiesGuildSuite:bounty:(.+)$")
        if bounty and board.Window then board.Window.Open("bounties", bounty) return end
        local order = craft.Compat.OrderFromLink(link)
        if order then board.ShowOrder(order) return end
        local recipe = craft.Compat.RecipeFromLink(link)
        if recipe and craft.ProfCatalog and craft.ProfCatalog.recipes[recipe] then showBoard(nil, recipe) end
    end)
end
SLASH_BOOGIESGUILDSUITE1 = "/bgs"
SLASH_BOOGIESGUILDSUITE2 = "/boogie"
-- From when this was EVIL Rises.
SLASH_BOOGIESGUILDSUITE3 = "/evil"
SlashCmdList.BOOGIESGUILDSUITE = function(command)
    local word = command:lower():match("^%s*(%S*)%s*$")
    if word == "version" then
        print("Boogie's Guild Suite " .. C_AddOns.GetAddOnMetadata("BoogiesGuildSuite","Version"))
    elseif word == "debug" then
        board.DebugLog.Toggle()
    elseif word == "banner" then
        board.Crafting.PreviewBanners()
        if board.BountyBanner then board.BountyBanner.Preview() end
    elseif word == "crafting" or word == "orders" then
        showBoard(nil, nil, nil, true)
    elseif word == "bank" or word == "gbank" then
        board.ShowGuildBank()
    elseif (word == "dungeons" or word == "raids" or word == "progress") and board.Dungeons then
        board.Dungeons.Open(word == "raids" and "raids" or nil)
    elseif word == "options" then
        board.Options.Open()
    else
        showBoard()
    end
end
if Menu and Menu.ModifyMenu then
    for _, tag in ipairs({"TARGET","PLAYER","ENEMY_PLAYER","PARTY","RAID_PLAYER","FOCUS"}) do
        Menu.ModifyMenu("MENU_UNIT_"..tag,function(_,root,context)
            if not IsInGuild() then return end
            local unit = context and context.unit
            local info = board.ReadUnit(unit)
            if not info then return end
            root:CreateButton("Create bounty",function() showBoard(info) end)
            local enemy = UnitIsEnemy and UnitIsEnemy("player", unit)
            if board.Window and not enemy and not UnitIsUnit(unit, "player") then
                root:CreateButton("Add to shame list",function() board.Window.Open("shame", { compose = info }) end)
                root:CreateButton("Give kudos",function() board.Window.Open("kudos", { compose = info }) end)
            end
        end)
    end
end
