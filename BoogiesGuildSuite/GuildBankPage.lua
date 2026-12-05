local _, board = ...
local Bank = board.GuildBank
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Guild Bank page
--
-- In the guild window under Crafting Orders: the guild bank's tabs as they were last seen at a
-- guild vault (GuildBank.lua), the bank's gold, who saw each tab and when. A search marks the items
-- whose name matches, on the tab shown, and counts them on the other tabs' buttons.
----------------------------------------------------------------------
-- Drawn as the guild vault draws it (Blizzard_GuildBankUI), with the game's own art: the vault's
-- red lining and seven columns of two by seven slots, with the tabs as a row of buttons along the
-- top and who saw the tab last on a banner along the bottom. The lining fills the page; the slots
-- keep the vault's proportions, scaled to fill what room is left.
local ART = "Interface\\GuildBankFrame\\"
local COLUMNS, ROWS, SIZE = 14, 7, 37
local COLUMN_W, COLUMN_H, COLUMN_GAP = 100, 311, 3
local GRID_W = 7 * COLUMN_W + 6 * COLUMN_GAP
local TAB_H, TAB_GAP, TAB_PAD = 22, 4, 24
local BAR, BAND = 32, 28              -- the room for the tabs above the slots, the banner below
local RED = 24 / 344                  -- the share of the lining's height its red band shows red
local HEADER, FOOTER, MARGIN = 40, 24, 12
local BORDER = "Interface\\Common\\WhiteIconFrame"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local RING = "Interface\\Buttons\\UI-Quickslot2"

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

-- The banner the vault puts its tab's name on: two ends and a middle that stretches.
local function banner(parent)
    local mid = parent:CreateTexture(nil, "ARTWORK")
    mid:SetTexture(ART .. "UI-TabNameBorder")
    mid:SetTexCoord(0.0625, 0.546875, 0, 0.5625)
    mid:SetSize(10, 18)
    local left = parent:CreateTexture(nil, "ARTWORK")
    left:SetTexture(ART .. "UI-TabNameBorder")
    left:SetTexCoord(0, 0.0625, 0, 0.5625)
    left:SetSize(8, 18)
    left:SetPoint("RIGHT", mid, "LEFT")
    local right = parent:CreateTexture(nil, "ARTWORK")
    right:SetTexture(ART .. "UI-TabNameBorder")
    right:SetTexCoord(0.546875, 0.609375, 0, 0.5625)
    right:SetSize(8, 18)
    right:SetPoint("LEFT", mid, "RIGHT")
    return mid
end

function Bank.Build(page)
    local selected
    local title = text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Guild Bank")

    local search = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
    search:SetSize(170, 20)
    search:SetPoint("TOPRIGHT", -14, -12)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)

    -- The vault's red lining fills the page; the slots, the banners and the tabs on it keep the
    -- vault's proportions, scaled by fit() to the room there is.
    local vault = CreateFrame("Frame", nil, page)
    vault:SetPoint("TOPLEFT", MARGIN, -HEADER)
    vault:SetPoint("BOTTOMRIGHT", -MARGIN, FOOTER)
    -- Cut from the vault's two halves: the left one from its top left corner, the right one from
    -- 512 across and 11 down.
    local lining = vault:CreateTexture(nil, "BACKGROUND")
    lining:SetTexture(ART .. "UI-GuildBankFrame-Left")
    lining:SetTexCoord(24 / 512, 1, 40 / 512, 384 / 512)
    lining:SetPoint("TOPLEFT")
    lining:SetPoint("BOTTOMLEFT")
    lining:SetWidth(488)
    local liningRight = vault:CreateTexture(nil, "BACKGROUND")
    liningRight:SetTexture(ART .. "UI-GuildBankFrame-Right")
    liningRight:SetTexCoord(0, 242 / 512, 29 / 512, 373 / 512)
    liningRight:SetPoint("TOPLEFT", lining, "TOPRIGHT")
    liningRight:SetPoint("BOTTOMRIGHT")

    -- Who saw the tab last, on a banner along the bottom.
    local bottom = CreateFrame("Frame", nil, vault)
    bottom:SetSize(1, 1)
    bottom:SetPoint("BOTTOM", 0, 5)
    local seenPlate = banner(bottom)
    seenPlate:SetPoint("BOTTOM")
    local seen = text(bottom, "GameFontHighlightSmall")
    seen:SetPoint("CENTER", seenPlate, "CENTER", 0, 1)

    -- The tabs: a row of buttons along the top, from the left, each with its tab's name. The chosen one is lit; on
    -- a search, the others count what they hold that matches, or go dark if nothing does.
    local band = CreateFrame("Frame", nil, vault)
    band:SetPoint("TOPLEFT")
    band:SetPoint("TOPRIGHT")
    band:SetHeight(BAR)
    local row = CreateFrame("Frame", nil, band)
    row:SetSize(1, TAB_H)
    row:SetPoint("LEFT", 6, 0)
    local tabs = {}
    for i = 1, Bank.MAX_TABS do
        local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        b:SetSize(80, TAB_H)
        -- The name in the middle of the button, however wide it is.
        local label = b.GetFontString and b:GetFontString()
        if label then
            label:ClearAllPoints()
            label:SetPoint("CENTER")
            label:SetJustifyH("CENTER")
        end
        if i == 1 then
            b:SetPoint("LEFT")
        else
            b:SetPoint("LEFT", tabs[i - 1], "RIGHT", TAB_GAP, 0)
        end
        b.dim = b:CreateTexture(nil, "OVERLAY")
        b.dim:SetPoint("TOPLEFT", 2, -2)
        b.dim:SetPoint("BOTTOMRIGHT", -2, 2)
        b.dim:SetColorTexture(0, 0, 0, 0.6)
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

    -- The slots: seven columns of two by seven, on the vault's column art, filled column by column
    -- as the vault fills them.
    local area = CreateFrame("Frame", nil, vault)
    area:SetPoint("TOPLEFT", 0, -BAR)
    area:SetPoint("BOTTOMRIGHT", 0, BAND)
    local grid = CreateFrame("Frame", nil, area)
    grid:SetPoint("CENTER")
    grid:SetSize(GRID_W, COLUMN_H)
    for c = 1, COLUMNS / 2 do
        local art = grid:CreateTexture(nil, "BORDER")
        art:SetTexture(ART .. "UI-GuildBankFrame-Slots")
        art:SetTexCoord(0, 0.78125, 0, 0.607421875)
        art:SetSize(COLUMN_W, COLUMN_H)
        art:SetPoint("TOPLEFT", (c - 1) * (COLUMN_W + COLUMN_GAP), 0)
    end
    local slots = {}
    for s = 1, COLUMNS * ROWS do
        local column, row = math.floor((s - 1) / ROWS), (s - 1) % ROWS
        local pair, side = math.floor(column / 2), column % 2
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(SIZE, SIZE)
        b:SetPoint("TOPLEFT", pair * (COLUMN_W + COLUMN_GAP) + 7 + side * (SIZE + 12), -3 - row * (SIZE + 7))
        b.icon = b:CreateTexture(nil, "BORDER")
        b.icon:SetAllPoints()
        b.ring = b:CreateTexture(nil, "ARTWORK")
        b.ring:SetTexture(RING)
        b.ring:SetSize(64, 64)
        b.ring:SetPoint("CENTER", 0, -1)
        b.border = b:CreateTexture(nil, "OVERLAY")
        b.border:SetTexture(BORDER)
        b.border:SetAllPoints()
        b.dim = b:CreateTexture(nil, "OVERLAY", nil, 1)
        b.dim:SetAllPoints()
        b.dim:SetColorTexture(0, 0, 0, 0.8)
        b.count = text(b, "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -5, 2)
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

    local empty = text(vault, "GameFontHighlight")
    empty:SetPoint("CENTER", 0, 0)
    empty:SetJustifyH("CENTER")
    empty:SetWidth(460)
    -- Along the bottom of the page: where this comes from, and the bank's gold, as the vault shows it.
    local money = text(page, "GameFontHighlight")
    money:SetPoint("BOTTOMRIGHT", -16, 8)
    money:SetJustifyH("RIGHT")
    local note = text(page, "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 16, 8)
    note:SetPoint("RIGHT", money, "LEFT", -12, 0)
    note:SetWordWrap(false)
    note:SetText("As last seen at a guild vault. Only the tabs you may open there show.")

    -- Scales the slots to fill the lining between the tabs and the banner.
    local function fit()
        local w, h = page:GetWidth(), page:GetHeight()
        if not (w and h and w > 0 and h > 0) then return end
        local scale = math.min((w - 2 * MARGIN - 12) / GRID_W, (h - HEADER - FOOTER - BAR - BAND) / COLUMN_H)
        grid:SetScale(math.max(0.4, math.min(1.5, scale)))
        band:SetHeight(math.max(TAB_H, (h - HEADER - FOOTER) * RED))
        lining:SetWidth((w - 2 * MARGIN) * 488 / 730)
    end
    -- Sizes the tab buttons to their names, narrower if they would run off the lining.
    local function sizeTabs(count)
        local room = (page:GetWidth() or 0) - 2 * MARGIN - 12
        local most = count > 0 and room > 0 and (room - (count - 1) * TAB_GAP) / count or nil
        local total = 0
        for n, b in ipairs(tabs) do
            local label = b.GetFontString and b:GetFontString()
            local width = label and label:GetStringWidth()
            if width then
                width = math.min(width + TAB_PAD, most or math.huge)
                b:SetWidth(width)
                if n <= count then total = total + width + (n > 1 and TAB_GAP or 0) end
            end
        end
        if total > 0 then row:SetWidth(total) end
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
                b:SetText(found > 0 and (label .. " |cff40ff40(" .. found .. ")|r") or label)
                b.dim:SetShown(query ~= "" and found == 0)
            end
        end
        if not shown and list[1] then shown, selected = list[1], list[1].index end
        for _, b in ipairs(tabs) do
            local chosen = shown ~= nil and b.index == shown.index
            if chosen then b:LockHighlight() else b:UnlockHighlight() end
            b:SetNormalFontObject(chosen and "GameFontHighlight" or "GameFontNormal")
        end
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
        seen:SetText(shown and ("Seen by " .. shown.tab.by .. ", " .. ago(shown.tab.at)) or "")
        bottom:SetShown(shown ~= nil)
        local seenW = seen:GetStringWidth()
        if seenW then seenPlate:SetWidth(seenW + 16) end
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
