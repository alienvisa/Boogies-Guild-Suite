local _, board = ...
local Bank = board.GuildBank
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Guild Bank page
--
-- In the guild window under Crafting Orders: the guild bank's tabs as they were last seen at a
-- guild vault (GuildBank.lua), the bank's gold, who saw each tab and when. A search marks the items
-- whose name matches, on the tab shown, and counts them on the other tabs' buttons.
----------------------------------------------------------------------
local COLUMNS, ROWS, SIZE, GAP = 14, 7, 34, 3
local TAB_SIZE, TAB_GAP = 32, 6
local EMPTY = "Interface\\Buttons\\UI-EmptySlot-Disabled"
local BORDER = "Interface\\Common\\WhiteIconFrame"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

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

local function text(parent, font, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if r then fs:SetTextColor(r, g, b) end
    fs:SetJustifyH("LEFT")
    return fs
end

function Bank.Build(page)
    local selected
    local title = text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Guild Bank")
    local money = text(page, "GameFontHighlight")
    money:SetPoint("TOPRIGHT", -16, -16)
    money:SetJustifyH("RIGHT")

    local search = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
    search:SetSize(170, 20)
    search:SetPoint("TOPRIGHT", -14, -40)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)

    -- The tabs, as buttons along the top.
    local tabs = {}
    for i = 1, Bank.MAX_TABS do
        local b = CreateFrame("Button", nil, page)
        b:SetSize(TAB_SIZE, TAB_SIZE)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * (TAB_SIZE + TAB_GAP), -40)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.mark:SetBlendMode("ADD")
        b.mark:SetAllPoints()
        b.found = text(b, "NumberFontNormal")
        b.found:SetPoint("BOTTOMRIGHT", -1, 2)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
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

    local tabName = text(page, "GameFontNormal")
    tabName:SetPoint("TOPLEFT", 16, -80)
    local seen = text(page, "GameFontDisableSmall")
    seen:SetPoint("LEFT", tabName, "RIGHT", 10, 0)

    -- The slots: COLUMNS by ROWS, filled column by column as the vault fills them.
    local grid = CreateFrame("Frame", nil, page)
    grid:SetPoint("TOPLEFT", 16, -98)
    grid:SetSize(COLUMNS * (SIZE + GAP), ROWS * (SIZE + GAP))
    local slots = {}
    for s = 1, COLUMNS * ROWS do
        local column, row = math.floor((s - 1) / ROWS), (s - 1) % ROWS
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(SIZE, SIZE)
        b:SetPoint("TOPLEFT", column * (SIZE + GAP), -row * (SIZE + GAP))
        b.back = b:CreateTexture(nil, "BACKGROUND")
        b.back:SetTexture(EMPTY)
        b.back:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.border = b:CreateTexture(nil, "OVERLAY")
        b.border:SetTexture(BORDER)
        b.border:SetAllPoints()
        b.count = text(b, "NumberFontNormal")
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

    local empty = text(page, "GameFontDisable")
    empty:SetPoint("CENTER", grid, "CENTER", 0, 0)
    empty:SetJustifyH("CENTER")
    empty:SetWidth(420)
    -- One line along the bottom of the page, which clips anything below it.
    local note = text(page, "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 16, 8)
    note:SetPoint("RIGHT", -16, 0)
    note:SetWordWrap(false)
    note:SetText("As last seen at a guild vault. Only the tabs you may open there show.")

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
        local query = (search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local shown
        for n, b in ipairs(tabs) do
            local entry = list[n]
            b:SetShown(entry ~= nil)
            b.index, b.tab = entry and entry.index, entry and entry.tab
            if entry then
                b.icon:SetTexture(entry.tab.icon or QUESTION)
                if selected == entry.index then shown = entry end
                local found = 0
                if query ~= "" then
                    for _, item in ipairs(entry.tab.items) do
                        if matches(item, query) then found = found + 1 end
                    end
                end
                b.found:SetText(found > 0 and found or "")
            end
        end
        if not shown and list[1] then shown, selected = list[1], list[1].index end
        for _, b in ipairs(tabs) do b.mark:SetShown(shown ~= nil and b.index == shown.index) end
        local bySlot = {}
        for _, item in ipairs(shown and shown.tab.items or {}) do bySlot[item.s] = item end
        grid:SetShown(shown ~= nil)
        for s, b in ipairs(slots) do
            local item = bySlot[s]
            b.item = item
            b.icon:SetShown(item ~= nil)
            b.count:SetText(item and item.n > 1 and item.n or "")
            local r, g, bl = qualityColor(item and item.q)
            b.border:SetShown(r ~= nil)
            if r then b.border:SetVertexColor(r, g, bl) end
            if item then b.icon:SetTexture(icon(item.i)) end
            b:SetAlpha(item and not matches(item, query) and 0.25 or 1)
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
