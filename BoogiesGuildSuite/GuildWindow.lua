local _, board = ...
local log = board.Log or function() end
local host, tab, page, craftTab, craftPage, bountyPage, bankTab, bankPage, dungeonTab, dungeonPage, gamesTab, gamesPage
-- The grip in the window's corner that sizes it (below).
local grip
local sides = {"ChatTab","RosterTab","GuildBenefitsTab","GuildInfoTab","GuildPreferredPlaySettingsTab"}
-- The native side tab of each display mode.
local sideOf = {CHAT = "ChatTab", ROSTER = "RosterTab", GUILD_BENEFITS = "GuildBenefitsTab",
    GUILD_INFO = "GuildInfoTab", GUILD_PREFERRED_PLAY_SETTINGS = "GuildPreferredPlaySettingsTab"}
-- The boards (Orders, the Leaderboard and the Bounty Board) and the Guild Bank cover the
-- whole inside of the window, the communities sidebar too, over whatever page the window shows:
-- the side tabs stay visible to switch back.
--
-- Nothing here calls the window's own methods (SetDisplayMode, SelectClub,
-- UpdateCommunitiesTabs, its maximize button) or shows or hides its frames. Called from an
-- addon, they run tainted and write the window's fields tainted: Blizzard's next change of page
-- reads them, rebuilds the member list tainted, and the member card it opens can no longer edit
-- another member's note (C_GuildInfo.SetNote: "blocked by an action only available to the
-- Blizzard UI").
-- The window's own corner, the guild's emblem in its metal ring, the metal edge it belongs to and
-- the close button draw over the window's content. The pages go above the window, so these are raised above the page
-- while one shows, and put back when it hides. They go well above the page, clear of everything the
-- page holds. The guild window is a toplevel frame: the client restacks it when it comes to the
-- front, which can bring the page back over them, so the page checks every frame while it shows.
local CORNER = {"PortraitOverlay","PortraitContainer","NineSlice","CloseButton"}
-- The board tabs hang over the bottom edge and go higher still (Bounty/Theme.lua).
local ABOVE = board.Theme and board.Theme.EDGE_OVER or 100
local raised = {}
local function cornerFrames()
    local list = {}
    for _, key in ipairs(CORNER) do
        local f = host[key]
        if type(f) == "table" and f.SetFrameStrata then list[#list + 1] = f end
    end
    return list
end
-- The size grip goes over the page too, a stratum above it: the page's level comes from the window's
-- own frames when it opens, and in the game it can stand so high that a level above it is past the
-- client's limit. A level under the page left only the grip's outer edge to point at: its tooltip
-- showed, and the page drew over its icon.
local GRIP_OVER = "FULLSCREEN"
local gripRest
local function raiseCorner()
    local level = page:GetFrameLevel() + ABOVE
    for i, f in ipairs(cornerFrames()) do
        if not raised[f] then raised[f] = { f:GetFrameStrata(), f:GetFrameLevel() } end
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(level + i)
    end
    if grip then grip:SetFrameStrata(GRIP_OVER) end
end
local slipped
local function keepCorner(self)
    if self ~= page then return end
    if grip and grip:GetFrameStrata() ~= GRIP_OVER then return raiseCorner() end
    for _, f in ipairs(cornerFrames()) do
        if f:GetFrameStrata() ~= "DIALOG" or f:GetFrameLevel() <= self:GetFrameLevel() then
            if not slipped then
                slipped = true
                log("Window", "The guild emblem slipped under the page (%s %d, page %s %d): raised it again",
                    f:GetFrameStrata(), f:GetFrameLevel(), self:GetFrameStrata(), self:GetFrameLevel())
            end
            raiseCorner()
            return
        end
    end
end
local function lowerCorner()
    for f, was in pairs(raised) do
        f:SetFrameStrata(was[1])
        f:SetFrameLevel(was[2])
        raised[f] = nil
    end
    if grip and gripRest then
        grip:SetFrameStrata(gripRest[1])
        grip:SetFrameLevel(gripRest[2])
    end
end
-- A guild window shown by hand in combat is one Escape closes (see openWindow), until it hides.
local byHand = false
local function release()
    if not byHand then return end
    byHand = false
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == "CommunitiesFrame" then table.remove(UISpecialFrames, i) end
    end
end
local function boardShown()
    return craftPage:IsShown() or bountyPage:IsShown() or bankPage:IsShown() or dungeonPage:IsShown()
        or gamesPage:IsShown()
end
local function hideBoard()
    craftPage:Hide()
    bountyPage:Hide()
    bankPage:Hide()
    dungeonPage:Hide()
    gamesPage:Hide()
    lowerCorner()
end
-- The native side tab of the page the window shows, as UpdateCommunitiesTabs checks it.
local function nativeSide()
    if host:IsShowingApplicantList() then return host.RosterTab end
    local mode = host:GetDisplayMode()
    for name, key in pairs(sideOf) do
        if mode == COMMUNITIES_FRAME_DISPLAY_MODES[name] then return host[key] end
    end
end
local function guildSelected()
    local id = C_Club.GetGuildClubId()
    return id and host:GetSelectedClubId() == id
end
----------------------------------------------------------------------
-- The side tabs, in the player's order
--
-- Every side tab, the window's own and the boards', may be dragged up or down the column. The
-- order is kept in the "tabOrder" setting, by key: the window's tabs by their names in it, the
-- boards' by a word. A tab the window hides is skipped; one the setting lacks goes last.
-- Each tab hangs from the window's corner at its place in the column, never from another tab: the
-- window itself anchors its Guild Info tab under its Roster tab, and a Roster tab hung below the
-- Guild Info tab would make a loop the client refuses.
----------------------------------------------------------------------
local DEFAULT_ORDER = {"ChatTab","RosterTab","GuildBenefitsTab","GuildInfoTab","GuildPreferredPlaySettingsTab",
    "dungeons","bounty","crafting","bank","games"}
local KNOWN = {}
for _, key in ipairs(DEFAULT_ORDER) do KNOWN[key] = true end
local TAB_TOP, TAB_GAP, TAB_SIZE = -36, 20, 32
local function options() return board.Options end
local function tabFrame(key)
    if key == "dungeons" then return dungeonTab elseif key == "bounty" then return tab
    elseif key == "crafting" then return craftTab elseif key == "bank" then return bankTab
    elseif key == "games" then return gamesTab end
    return host[key]
end
-- Every tab's key, in the player's order.
local function tabOrder()
    local saved = options() and options().Get("tabOrder")
    local order, seen = {}, {}
    local function add(key)
        if KNOWN[key] and not seen[key] then
            seen[key] = true
            order[#order + 1] = key
        end
    end
    if type(saved) == "table" then for _, key in ipairs(saved) do add(key) end end
    for _, key in ipairs(DEFAULT_ORDER) do add(key) end
    return order
end
-- The keys of the tabs that show, top to bottom.
local function shownTabs()
    local list = {}
    for _, key in ipairs(tabOrder()) do
        local f = tabFrame(key)
        if type(f) == "table" and f.IsShown and f:IsShown() then list[#list + 1] = key end
    end
    return list
end
local function layoutTabs()
    local y = TAB_TOP
    for _, key in ipairs(shownTabs()) do
        local f = tabFrame(key)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, y)
        local height = f.GetHeight and f:GetHeight() or 0
        y = y - (height > 0 and height or TAB_SIZE) - TAB_GAP
    end
end

-- Dragging a tab: a gold line shows where it will go, and it goes there when let go.
local keyOf = {}
local dragging, holder, marker, follow
-- Where the pointer is in the column: the place, among the tabs that show, of the first tab whose
-- middle is below it, or one past the last.
local function dropPlace(list)
    local _, y = GetCursorPosition()
    y = y / host:GetEffectiveScale()
    for i, key in ipairs(list) do
        local f = tabFrame(key)
        local top, bottom = f:GetTop(), f:GetBottom()
        if top and bottom and y > (top + bottom) / 2 then return i end
    end
    return #list + 1
end
local function showMarker()
    local list = shownTabs()
    if #list == 0 then return end
    local i = dropPlace(list)
    marker:ClearAllPoints()
    if list[i] then
        marker:SetPoint("BOTTOMLEFT", tabFrame(list[i]), "TOPLEFT", -2, TAB_GAP / 2 - 1)
    else
        marker:SetPoint("TOPLEFT", tabFrame(list[#list]), "BOTTOMLEFT", -2, -(TAB_GAP / 2 - 1))
    end
    marker:Show()
end
-- Moves tab `key` to place `i` among those shown: before the tab there, or after the last.
local function moveTab(key, i)
    local list = shownTabs()
    local before = list[i]
    if before == key then return false end
    local order = tabOrder()
    local from
    for n, k in ipairs(order) do if k == key then from = n end end
    if not from then return false end
    table.remove(order, from)
    local at
    if before then
        for n, k in ipairs(order) do if k == before then at = n end end
    else
        local last = list[#list] == key and list[#list - 1] or list[#list]
        for n, k in ipairs(order) do if k == last then at = n + 1 end end
    end
    if not at then return false end
    table.insert(order, at, key)
    local same = true
    for n, k in ipairs(tabOrder()) do if order[n] ~= k then same = false end end
    if same then return false end
    options().Set("tabOrder", order)
    layoutTabs()
    log("Window", "Moved the %s tab", key)
    return true
end
local function startDrag(self)
    if not keyOf[self] then return end
    dragging = self
    self:SetAlpha(0.5)
    holder:Show()
    follow:Show()
end
local function stopDrag(self)
    if dragging ~= self then return end
    dragging = nil
    follow:Hide()
    marker:Hide()
    holder:Hide()
    self:SetAlpha(1)
    moveTab(keyOf[self], dropPlace(shownTabs()))
end
local function draggable(f, key)
    if type(f) ~= "table" or not f.RegisterForDrag then return end
    keyOf[f] = key
    f:RegisterForDrag("LeftButton")
    f:HookScript("OnDragStart", startDrag)
    f:HookScript("OnDragStop", stopDrag)
end
local function makeDragging()
    holder = CreateFrame("Frame", nil, host)
    holder:SetAllPoints(host)
    holder:Hide()
    -- Over a board too, a stratum above it, as the size grip goes.
    holder:SetFrameStrata("FULLSCREEN")
    holder:SetFrameLevel(math.min((tab:GetFrameLevel() or 0) + ABOVE + 20, 9000))
    marker = holder:CreateTexture(nil, "OVERLAY")
    marker:SetColorTexture(1, 0.82, 0.2, 0.95)
    marker:SetSize(TAB_SIZE + 4, 3)
    marker:Hide()
    follow = CreateFrame("Frame", nil, host)
    follow:Hide()
    follow:SetScript("OnUpdate", showMarker)
    for _, key in ipairs(DEFAULT_ORDER) do draggable(tabFrame(key), key) end
end

----------------------------------------------------------------------
-- Where the window stands and how big it is
--
-- Dragged by its frame, the window stays where it was put ("windowPlace": its top left corner
-- from the screen's bottom left), and the grip in its corner sizes it ("windowSize"), no smaller
-- than the client makes it. The client's panel manager puts the window back in its place each
-- time it lays out its panels: the window's own SetPoint and SetSize are followed, and the
-- player's place and size put back after them. Minimized, the window keeps the client's size.
----------------------------------------------------------------------
local MIN_WIDTH, MIN_HEIGHT = 814, 426
local MAX_WIDTH, MAX_HEIGHT = 1800, 1100
local placing = false
local function saved(key)
    local v = options() and options().Get(key)
    if type(v) == "table" and tonumber(v[1]) and tonumber(v[2]) then return tonumber(v[1]), tonumber(v[2]) end
end
local function minimized()
    return host:GetDisplayMode() == COMMUNITIES_FRAME_DISPLAY_MODES.MINIMIZED
end
local function applyPlace()
    local x, y = saved("windowPlace")
    if placing or not x then return end
    placing = true
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    placing = false
end
local function applySize()
    local w, h = saved("windowSize")
    if placing or not w or minimized() then return end
    placing = true
    host:SetSize(math.max(w, MIN_WIDTH), math.max(h, MIN_HEIGHT))
    placing = false
end
-- The board in sight lays itself out again for the window's new size.
local function refreshBoard()
    if not boardShown() then return end
    if page == bankPage then
        if page.Refresh then page:Refresh() end
        return
    end
    local owner = page == craftPage and board.Crafting.Board or page == dungeonPage and board.Dungeons
        or page == gamesPage and board.GamesBoard or board.Window
    if owner and owner.Refresh then owner:Refresh() end
end
local function savePlace()
    local x, y = host:GetLeft(), host:GetTop()
    if not (x and y) then return end
    options().Set("windowPlace", { math.floor(x + 0.5), math.floor(y + 0.5) })
    applyPlace()
end
local function showGrip()
    if grip then grip:SetShown(not minimized()) end
end
local function makeMovable()
    host:SetMovable(true)
    if host.SetClampedToScreen then host:SetClampedToScreen(true) end
    host:RegisterForDrag("LeftButton")
    host:HookScript("OnDragStart", function()
        host:StartMoving()
    end)
    host:HookScript("OnDragStop", function()
        host:StopMovingOrSizing()
        if host.SetUserPlaced then host:SetUserPlaced(false) end
        savePlace()
        log("Window", "Moved the guild window")
    end)
    hooksecurefunc(host, "SetPoint", function() if not placing then applyPlace() end end)
    hooksecurefunc(host, "SetSize", function(_, w, h)
        if not placing and w == MIN_WIDTH and h == MIN_HEIGHT then applySize() end
    end)

    grip = CreateFrame("Button", nil, host)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -3, 3)
    grip:SetFrameStrata("DIALOG")
    grip:SetFrameLevel(math.min((tab:GetFrameLevel() or 0) + ABOVE + 30, 9000))
    gripRest = { grip:GetFrameStrata(), grip:GetFrameLevel() }
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    -- The window is sized here, not by the client's StartSizing: that sizes it from its anchors, and
    -- the panel manager or another addon moving them mid-drag made the size jump. The top left
    -- corner stays put, the bottom right follows the pointer from where it was pressed, and sizing
    -- ends when the button is let go, over the grip or not.
    local sizing
    local function stopSizing()
        if not sizing then return end
        sizing = nil
        local w, h = host:GetSize()
        if w and h then options().Set("windowSize", { math.floor(w + 0.5), math.floor(h + 0.5) }) end
        refreshBoard()
        log("Window", "Sized the guild window to %dx%d", w or 0, h or 0)
    end
    local function follow()
        if not sizing then return end
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return stopSizing() end
        local x, y = GetCursorPosition()
        local scale = host:GetEffectiveScale()
        local w = math.min(math.max(sizing.w + (x - sizing.x) / scale, MIN_WIDTH), sizing.maxW)
        local h = math.min(math.max(sizing.h + (sizing.y - y) / scale, MIN_HEIGHT), sizing.maxH)
        placing = true
        host:SetSize(math.floor(w + 0.5), math.floor(h + 0.5))
        placing = false
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or minimized() then return end
        -- From here on the window stays where it is: its top left corner, pinned.
        savePlace()
        local x, y = GetCursorPosition()
        local w, h = host:GetSize()
        local scale = host:GetEffectiveScale()
        local ui = UIParent:GetEffectiveScale()
        -- No bigger than the room between the corner and the screen's bottom right.
        local left, top = host:GetLeft() or 0, host:GetTop() or 0
        local roomW = (UIParent:GetWidth() * ui) / scale - left
        local roomH = top - 0
        sizing = { x = x, y = y, w = w, h = h,
            maxW = math.max(MIN_WIDTH, math.min(MAX_WIDTH, roomW)),
            maxH = math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, roomH)) }
    end)
    grip:SetScript("OnMouseUp", function()
        follow()
        stopSizing()
    end)
    grip:SetScript("OnUpdate", follow)
    grip:SetScript("OnHide", stopSizing)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to resize the guild window")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    showGrip()
end

-- For the options: puts the tabs, and the window's place and size, back as the client has them.
board.GuildFrame = {}
function board.GuildFrame.ResetTabs()
    if options() then options().Set("tabOrder", nil) end
    if host then layoutTabs() end
end
function board.GuildFrame.TabsChanged() return options() and options().Get("tabOrder") ~= nil end
function board.GuildFrame.ResetWindow()
    if options() then
        options().Set("windowPlace", nil)
        options().Set("windowSize", nil)
    end
    if not host then return end
    placing = true
    if not minimized() then host:SetSize(MIN_WIDTH, MIN_HEIGHT) end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    placing = false
    refreshBoard()
end
function board.GuildFrame.WindowChanged()
    return options() ~= nil and (options().Get("windowPlace") ~= nil or options().Get("windowSize") ~= nil)
end

local function updateTabs()
    local last
    if guildSelected() then
        for _, key in ipairs(sides) do
            local side = host[key]
            if side and side:IsShown() then last = side end
        end
    end
    dungeonTab:SetShown(last ~= nil and board.Dungeons ~= nil)
    tab:SetShown(last ~= nil)
    craftTab:SetShown(last ~= nil)
    bankTab:SetShown(last ~= nil and board.GuildBank ~= nil)
    gamesTab:SetShown(last ~= nil and board.GamesBoard ~= nil)
    if not last then hideBoard() end
    layoutTabs()
    showGrip()
    -- While a board shows, its tab is the checked one.
    if boardShown() then
        for _, key in ipairs(sides) do
            if host[key] then host[key]:SetChecked(false) end
        end
    end
    tab:SetChecked(bountyPage:IsShown())
    dungeonTab:SetChecked(dungeonPage:IsShown())
    craftTab:SetChecked(craftPage:IsShown())
    bankTab:SetChecked(bankPage:IsShown())
    gamesTab:SetChecked(gamesPage:IsShown())
end
local function close()
    if boardShown() then
        hideBoard()
        updateTabs()
        local native = nativeSide()
        if native then native:SetChecked(true) end
    end
end
-- Opens the Orders board, or the Bounty Board, the Leaderboard or the Guild Bank when
-- `which` is its page, in the guild window.
local function open(which)
    if not host or not guildSelected() then return end
    which = which or craftPage
    if which == bountyPage and not board.Window then return end
    if which == bankPage and not (board.GuildBank and board.GuildBank.Build) then return end
    if which == dungeonPage and not board.Dungeons then return end
    if which == gamesPage and not board.GamesBoard then return end
    -- The minimized window has no room for a board, and maximizing it here would taint it.
    if host:GetDisplayMode() == COMMUNITIES_FRAME_DISPLAY_MODES.MINIMIZED then
        board.Crafting:Print("Maximize the guild window to open its boards.")
        return
    end
    -- One board at a time.
    for _, other in ipairs({craftPage, bountyPage, bankPage, dungeonPage, gamesPage}) do
        if other ~= which then other:Hide() end
    end
    page = which
    -- The native content has multiple frame levels, and UI skins can
    -- change them after load. Stack with the visible side tabs on each open.
    page:SetFrameStrata("DIALOG")
    page:SetFrameLevel(math.max(tab:GetFrameLevel(),host.GuildInfoTab:GetFrameLevel(),
        host.GuildDetailsFrame:GetFrameLevel()) + 1)
    raiseCorner()
    if page == craftPage then
        board.Crafting.BindGuild()
        board.Crafting.Board.Attach(page)
    elseif page == bankPage then
        if not page.Refresh then board.GuildBank.Build(page) end
    elseif page == dungeonPage then
        board.Dungeons.Attach(page)
    elseif page == gamesPage then
        board.GamesBoard.Attach(page)
    else
        board.Window.Attach(page)
    end
    page:Show()
    log("Window", page == craftPage and "Opened the Orders board" or page == bankPage and "Opened the Guild Bank"
        or page == dungeonPage and "Opened the Leaderboard" or page == gamesPage and "Opened the Games board"
        or "Opened the Bounty Board")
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
-- A board's page: the whole inside of the guild window, sidebar included. It does not clip: its
-- tabs hang below the window.
local function makeBoardPage()
    local page = CreateFrame("Frame",nil,host)
    page:SetPoint("TOPLEFT",host.CommunitiesList,"TOPLEFT",0,0)
    page:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-5,4)
    page:EnableMouse(true)
    page:HookScript("OnUpdate",keepCorner)
    page:Hide()
    return page
end
local function attach()
    if host or not CommunitiesFrame then return end
    host = CommunitiesFrame
    craftPage = makeBoardPage()
    bountyPage = makeBoardPage()
    bankPage = makeBoardPage()
    dungeonPage = makeBoardPage()
    gamesPage = makeBoardPage()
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
    craftTab.tooltip = "Orders"
    craftTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        if board.Crafting.Board then board.Crafting.Board.Open() end
    end)
    bankTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    bankTab.Icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10_Blue")
    bankTab.tooltip = "Guild Bank"
    bankTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        open(bankPage)
    end)
    dungeonTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    dungeonTab.Icon:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
    dungeonTab.tooltip = "Leaderboard"
    dungeonTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        if board.Dungeons then board.Dungeons.Open() end
    end)
    gamesTab = CreateFrame("CheckButton",nil,host,"CommunitiesFrameTabTemplate")
    gamesTab.Icon:SetTexture("Interface\\Icons\\INV_Misc_Dice_01")
    gamesTab.tooltip = "Games"
    gamesTab:SetScript("OnClick",function(self)
        RightSideTabMixin.OnClick(self)
        if board.GamesBoard then board.GamesBoard.Open() end
    end)
    hooksecurefunc(host,"UpdateCommunitiesTabs",updateTabs)
    hooksecurefunc(host,"SetDisplayMode",close)
    hooksecurefunc(host,"UpdateSelectedClubInfo",function()
        if not guildSelected() then close() end
        updateTabs()
    end)
    host:HookScript("OnHide",function()
        hideBoard()
        release()
    end)
    host:HookScript("OnShow",updateTabs)
    makeDragging()
    makeMovable()
    updateTabs()
end
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent",function(self)
    attach()
    if host then self:UnregisterEvent("ADDON_LOADED") end
end)
-- Opens the guild window. In combat the client's panel manager refuses an addon ("Interface action
-- failed because of an AddOn"), but the window itself is not protected: there it is shown by hand,
-- where it was last, or where the manager puts its first panel when it never showed. Escape
-- closes it meanwhile, as it closes the client's own panels, and once combat ends the manager
-- takes it over, on the page it shows.
local function openWindow()
    if not InCombatLockdown() then
        ToggleGuildFrame()
        return
    end
    if not CommunitiesFrame and C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_Communities") end
    local f = CommunitiesFrame
    if not f then return end
    if not f:GetPoint(1) then f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
    if not byHand then
        byHand = true
        table.insert(UISpecialFrames, "CommunitiesFrame")
    end
    f:Show()
    log("Window", "Opened the guild window in combat")
end
local function handOver()
    if not byHand then return end
    release()
    local f = CommunitiesFrame
    if not (f and f:IsShown()) then return end
    local shown = host and boardShown() and page
    f:Hide()
    ShowUIPanel(f)
    if shown and f:IsShown() then open(shown) end
    log("Window", "Combat over: the guild window is the client's again")
end
local regen = CreateFrame("Frame")
regen:RegisterEvent("PLAYER_REGEN_ENABLED")
regen:SetScript("OnEvent", handOver)
-- Shows a board's page in the guild window, opening the window when needed: get() returns the page,
-- which exists once the window does; `label` names the board for the messages. Says whether the
-- page is up. In combat too.
local function showHost(get, label)
    if get() and get():IsShown() then return true end
    if not IsInGuild() then
        board.Crafting:Print(label .. " opens in the guild window: join a guild to use it.")
        return false
    end
    if not CommunitiesFrame or not CommunitiesFrame:IsShown() then openWindow() end
    attach()
    local id, which = C_Club.GetGuildClubId(), get()
    if not (host and host:IsShown() and id and which) then return false end
    -- Selecting the guild here would taint the window (see the top of this file).
    if not guildSelected() then
        board.Crafting:Print(label .. " opens over your guild: select it in the guild window.")
        return false
    end
    open(which)
    return which:IsShown()
end
local function hideHost(which)
    if which and which:IsShown() then close() end
end
-- The boards call these through board.NewBoard's host and unhost (Bounty/Window.lua, and the
-- Leaderboard and Orders boards).
function board.ShowBountyHost() return showHost(function() return bountyPage end, "The Bounty Board") end
function board.HideBountyHost() hideHost(bountyPage) end
function board.ShowDungeonHost() return showHost(function() return dungeonPage end, "The Leaderboard") end
function board.HideDungeonHost() hideHost(dungeonPage) end
function board.ShowCraftHost() return showHost(function() return craftPage end, "The Orders board") end
function board.HideCraftHost() hideHost(craftPage) end
function board.ShowGamesHost() return showHost(function() return gamesPage end, "The Games board") end
function board.HideGamesHost() hideHost(gamesPage) end
-- Opens the Bounty Board (composing for `info` when given), or the Orders board: on
-- `recipe` or `order` when given.
local function showBoard(info, recipe, order, crafting)
    if not crafting and recipe == nil and order == nil then return openBounties(info) end
    local orders = board.Crafting.Board
    if not orders then return end
    if order then
        orders.Open("orders", order)
        log("Window", "Opened order %s", order)
    elseif recipe then
        orders.Open("recipes", recipe)
        log("Window", "Opened recipe %d from a chat link", recipe)
    else
        orders.Open()
    end
end
-- Opens the Guild Bank page in the guild window.
function board.ShowGuildBank() showHost(function() return bankPage end, "The Guild Bank") end
-- Opens one craft order, from its banner or its chat link.
function board.ShowOrder(id)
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
        if board.Employee and board.Employee.FromLink(link) and board.ShowEmployee then board.ShowEmployee() return end
        local game = board.Games and board.Games.FromLink(link)
        if game and board.ShowGame then board.ShowGame(game) return end
        local job = board.OddJobs and board.OddJobs.FromLink(link)
        if job and board.ShowJob then board.ShowJob(job) return end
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
    elseif (word == "jobs" or word == "oddjobs") and board.Crafting.Board then
        board.Crafting.Board.Open("jobs")
    elseif word == "bank" or word == "gbank" then
        board.ShowGuildBank()
    elseif (word == "leaderboard" or word == "dungeons" or word == "raids" or word == "progress") and board.Dungeons then
        board.Dungeons.Open(word == "raids" and "raids" or nil)
    elseif (word == "pvp" or word == "battlegrounds") and board.Dungeons then
        board.Dungeons.Open("pvp")
    elseif (word == "employee" or word == "eotm" or word == "vote") and board.ShowEmployee then
        board.ShowEmployee()
    elseif (word == "games" or word == "game" or word == "play") and board.GamesBoard then
        board.GamesBoard.Open()
    elseif word == "options" then
        board.Options.Open()
    elseif word == "dark" or word == "light" then
        board.Options.SetLook(word)
    elseif (word == "news" or word == "whatsnew" or word == "changes") and board.WhatsNew then
        board.WhatsNew.Open()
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
