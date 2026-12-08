local _, board = ...
local Bank = board.GuildBank
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Guild Bank page
--
-- In the guild window under the Orders board: the guild bank's tabs as they were last seen at a
-- guild vault (GuildBank.lua), the bank's gold, who saw each tab and when. A search marks the items
-- whose name matches, on the tab shown, and counts them on the other tabs.
--
-- It looks like the boards (Bounty/Theme.lua): dark wood in a brass rim around one parchment
-- panel, with the bank's tabs hanging below as the boards' tabs do. The slots are laid out as the
-- vault lays them out, seven columns of two by seven, scaled to fill the room there is.
----------------------------------------------------------------------
local COLUMNS, ROWS, SIZE = 14, 7, 37
local PAIR_GAP, ROW_GAP, COLUMN_GAP = 4, 4, 14
local GRID_W = 7 * (2 * SIZE + PAIR_GAP) + 6 * COLUMN_GAP
local GRID_H = ROWS * SIZE + (ROWS - 1) * ROW_GAP
local EDGE, TOP, BOTTOM = 8, 76, 28       -- the panel's inset; the room above and below the slots
local TAB_GAP, TAB_PAD, TAB_MIN, TAB_MAX = 4, 28, 72, 140
local BORDER = "Interface\\Common\\WhiteIconFrame"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local FOUND = "ff8fe070"                  -- a search's count on a tab, light on the dark wood

local function ago(t)
    local T = board.Theme
    if T and T.Ago then return T.Ago(t) end
    local s = GetServerTime() - (t or 0)
    if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min ago" end
    if s < 86400 then return math.floor(s / 3600) .. " h ago" end
    return math.floor(s / 86400) .. " days ago"
end
local function coins(copper)
    local c = board.Crafting and board.Crafting.Compat
    if c and c.Coins then return c.Coins(copper) end
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
local function itemID(i) return tonumber((i or ""):match("^(%d+)")) end
local function icon(i)
    local id = itemID(i)
    if not id then return QUESTION end
    local tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if not tex and GetItemIcon then tex = GetItemIcon(id) end
    return tex or QUESTION
end
local function itemName(i)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not info then return end
    local ok, name, link = pcall(info, "item:" .. i)
    if ok then return name, link end
end
local function qualityColor(q)
    local colors = ITEM_QUALITY_COLORS
    local c = q and colors and colors[q]
    if c and q >= 2 then return c.r, c.g, c.b end
end

function Bank.Build(page)
    local T = board.Theme
    local selected
    T.Wood(page, 0)
    T.Brass(page, 14)
    local panel = T.Panel(page)
    panel:SetPoint("TOPLEFT", EDGE, -EDGE)
    panel:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)

    local title = T.Text(panel, 22, T.RED, true)
    title:SetPoint("TOPLEFT", T.HEADING_X, -14)
    title:SetText("Guild Bank")
    local search, native = T.Make("EditBox", panel, "SearchBoxTemplate")
    if native then
        search:SetSize(170, 20)
        search:SetAutoFocus(false)
        search:SetMaxLetters(40)
        search:SetTextInsets(16, 20, 0, 0)      -- clear of the magnifier, as the template means
    else
        search = T.Edit(panel, 170, 40)
    end
    search:SetPoint("TOPRIGHT", -16, -16)

    -- The tab shown and who saw it last; the bank's gold across from them.
    local tabName = T.Text(panel, 14, T.RED, true)
    tabName:SetPoint("TOPLEFT", 18, -48)
    local seen = T.Text(panel, 11, T.FADED)
    seen:SetPoint("LEFT", tabName, "RIGHT", 10, -1)
    local money = T.Text(panel, 12, T.INK)
    money:SetPoint("TOPRIGHT", -18, -50)
    money:SetJustifyH("RIGHT")
    local moneyLabel = T.Text(panel, 10, T.FADED)
    moneyLabel:SetPoint("RIGHT", money, "LEFT", -8, 0)
    moneyLabel:SetText("BANK GOLD")
    local rule = T.Rule(panel, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)

    -- The slots: seven columns of two by seven, filled column by column as the vault fills them.
    local area = CreateFrame("Frame", nil, panel)
    area:SetPoint("TOPLEFT", 12, -TOP)
    area:SetPoint("BOTTOMRIGHT", -12, BOTTOM)
    local grid = CreateFrame("Frame", nil, area)
    grid:SetPoint("CENTER")
    grid:SetSize(GRID_W, GRID_H)
    local slots = {}
    for s = 1, COLUMNS * ROWS do
        local column, row = math.floor((s - 1) / ROWS), (s - 1) % ROWS
        local pair, side = math.floor(column / 2), column % 2
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(SIZE, SIZE)
        b:SetPoint("TOPLEFT", pair * (2 * SIZE + PAIR_GAP + COLUMN_GAP) + side * (SIZE + PAIR_GAP),
            -row * (SIZE + ROW_GAP))
        local well = T.Fill(b, "BACKGROUND", 0, { 0.13, 0.09, 0.05 }, 0.85)
        well:SetAllPoints()
        T.Rim(b, T.INK, 0.7)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.border = b:CreateTexture(nil, "OVERLAY")
        b.border:SetTexture(BORDER)
        b.border:SetAllPoints()
        b.dim = b:CreateTexture(nil, "OVERLAY", nil, 1)
        b.dim:SetAllPoints()
        b.dim:SetColorTexture(0.10, 0.07, 0.04, 0.8)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -3, 3)
        b.count:SetJustifyH("RIGHT")
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.item.i)
            if not ok then GameTooltip:SetText("Item " .. tostring(itemID(self.item.i))) end
            if self.item.n > 1 then GameTooltip:AddLine("Stack of " .. self.item.n, 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- Shift-click links the item in chat; ctrl-click tries it on.
        b:SetScript("OnClick", function(self)
            if not self.item then return end
            local _, link = itemName(self.item.i)
            if not link then return end
            if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
                ChatEdit_InsertLink(link)
            elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
                DressUpItemLink(link)
            end
        end)
        slots[s] = b
    end

    local empty = T.Para(panel, 13, T.FADED, 460)
    empty:SetPoint("CENTER", 0, 0)
    empty:SetJustifyH("CENTER")
    local note = T.Text(panel, 10, T.FADED)
    note:SetPoint("BOTTOMLEFT", 18, 10)
    note:SetText("As last seen at a guild vault. Only the tabs you may open there show.")

    -- The bank's tabs, hanging below the page as the boards' tabs do. The chosen one is lit; on a
    -- search, the others count what they hold that matches, or go dark if nothing does.
    local tabs = {}
    for i = 1, Bank.MAX_TABS do
        local b = T.Tab(page, "")
        b.dim = T.Fill(b, "OVERLAY", 2, { 0, 0, 0 }, 0.5)
        b.dim:SetPoint("TOPLEFT", 3, -3)
        b.dim:SetPoint("BOTTOMRIGHT", -3, 3)
        b.dim:Hide()
        b:SetScript("OnClick", function(self)
            selected = self.index
            page:Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            if not self.tab then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tab.name or ("Tab " .. self.index))
            GameTooltip:AddLine("Seen by " .. self.tab.by .. ", " .. ago(self.tab.at), 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tabs[i] = b
    end
    -- Sizes the tabs to their names, narrower if they would run past the page, left to right.
    local function sizeTabs(count)
        local room = (page:GetWidth() or 0) - 28
        local most = count > 0 and room > 0 and (room - (count - 1) * TAB_GAP) / count or TAB_MAX
        local x = 14
        for n, b in ipairs(tabs) do
            local width = b.label:GetStringWidth()
            width = math.min(math.max(TAB_MIN, (width or 0) + TAB_PAD), TAB_MAX, most)
            b:SetWidth(width)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", page, "BOTTOMLEFT", x, 4)
            if n <= count then x = x + width + TAB_GAP end
        end
    end

    -- Scales the slots to fill the panel between the header and the note.
    local function fit()
        local w, h = page:GetWidth(), page:GetHeight()
        if not (w and h and w > 0 and h > 0) then return end
        local scale = math.min((w - 2 * EDGE - 40) / GRID_W, (h - 2 * EDGE - TOP - BOTTOM - 8) / GRID_H)
        grid:SetScale(math.max(0.4, math.min(1.5, scale)))
    end
    page:HookScript("OnSizeChanged", fit)

    -- Whether `item` matches the search; true when there is none.
    local function matches(item, query)
        if query == "" then return true end
        local name = itemName(item.i)
        return name ~= nil and name:lower():find(query, 1, true) ~= nil
    end

    function page:Refresh()
        local list, visited = Bank.Visible()
        local m = Bank.Money()
        money:SetText(m and coins(m.c) or "")
        moneyLabel:SetShown(m ~= nil)
        local query = (search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local shown
        fit()
        for n, b in ipairs(tabs) do
            local entry = list[n]
            b:SetShown(entry ~= nil)
            b.index, b.tab = entry and entry.index, entry and entry.tab
            if entry then
                if selected == entry.index then shown = entry end
                local found = 0
                if query ~= "" then
                    for _, item in ipairs(entry.tab.items) do
                        if matches(item, query) then found = found + 1 end
                    end
                end
                local label = entry.tab.name or ("Tab " .. entry.index)
                b.label:SetText(found > 0 and (label .. " |c" .. FOUND .. "(" .. found .. ")|r") or label)
                b.dim:SetShown(query ~= "" and found == 0)
            end
        end
        if not shown and list[1] then shown, selected = list[1], list[1].index end
        for _, b in ipairs(tabs) do b:Select(shown ~= nil and b.index == shown.index) end
        sizeTabs(#list)
        local bySlot = {}
        for _, item in ipairs(shown and shown.tab.items or {}) do bySlot[item.s] = item end
        grid:SetShown(shown ~= nil)
        for s, b in ipairs(slots) do
            local item = bySlot[s]
            b.item = item
            b.icon:SetShown(item ~= nil)
            b.dim:SetShown(item ~= nil and not matches(item, query))
            b.count:SetText(item and item.n > 1 and item.n or "")
            local r, g, bl = qualityColor(item and item.q)
            b.border:SetShown(r ~= nil)
            if r then b.border:SetVertexColor(r, g, bl) end
            if item then b.icon:SetTexture(icon(item.i)) end
        end
        tabName:SetText(shown and (shown.tab.name or ("Tab " .. shown.index)) or "")
        seen:SetText(shown and ("Seen by " .. shown.tab.by .. ", " .. ago(shown.tab.at)) or "")
        empty:SetShown(shown == nil)
        if not visited then
            empty:SetText("Open the guild vault once on this character. The guild bank then shows here, from anywhere: the tabs you may open there.")
        elseif not shown then
            empty:SetText("Nobody has looked in the guild vault with Boogie's Guild Suite yet. Whoever opens it next shares what it holds.")
        end
    end
    search:HookScript("OnTextChanged", function() page:Refresh() end)
    page:HookScript("OnShow", function() Bank.Request() end)
    Bank.Listen(function() if page:IsShown() then page:Refresh() end end)
    T.OnLook(function() if page:IsShown() then page:Refresh() end end)
    -- Names arrive as the client loads them: a search waiting on them looks again.
    local names = CreateFrame("Frame", nil, page)
    pcall(names.RegisterEvent, names, "GET_ITEM_INFO_RECEIVED")
    local pending
    names:SetScript("OnEvent", function()
        if pending or not page:IsShown() or (search:GetText() or "") == "" then return end
        pending = true
        C_Timer.After(0.3, function()
            pending = nil
            if page:IsShown() then page:Refresh() end
        end)
    end)
end
