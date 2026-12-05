local _, board = ...
local log = board.Log or function() end
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the boards in the guild window
--
-- Two parchment panels on dark wood, a list on the left and the chosen entry on the right, with
-- tabs hanging below: the left ones from the left edge, those with `right` from the right edge,
-- and an options cog after the left ones when the board has one. Each tab is a page registered
-- with board:Register; it gets a frame in each panel and is asked to Refresh when shown and when
-- its data changes.
--
-- board.NewBoard(spec) makes one; spec = { name = how the log calls it, order = { page keys },
-- host = the name of board's function bringing the board's page up in the guild window (true
-- when it is up), unhost = the one putting it away, cog = { tip, open } or nil }.
--
-- The Bounty Board (board.Window): Bounties, Leaderboard and Memory on the left, Shame and Kudos on
-- the right. It takes over the guild window (GuildWindow.lua hands it a page through Attach, and
-- board.ShowBountyHost brings that page up). /bgs, the guild window's Bounty Board tab and the
-- banners open it; the guild window's other tabs, or closing it, put it away.
----------------------------------------------------------------------
local SPLIT, EDGE, GAP, TAB_W, TAB_H = 372, 8, 8, 104, 28
local IDLE = { 0.80, 0.70, 0.52 }

function board.NewBoard(spec)
    local W = { pages = {}, defs = {} }
    local frame, current
    local order = spec.order

    -- A page: def = { label, right = true to sit with the tabs on the right,
    --   build = function(left, right) return page end } where page has Refresh() and Focus(arg).
    function W.Register(key, def) W.defs[key] = def end

    local function tab(def, key)
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(TAB_W, TAB_H)
        T.Wood(b, 0)
        T.Brass(b, 12)
        b.glow = T.Fill(b, "ARTWORK", 0, T.GOLD, 0.85)
        b.glow:SetPoint("TOPLEFT", 4, -3)
        b.glow:SetPoint("TOPRIGHT", -4, -3)
        b.glow:SetHeight(2)
        b.label = T.Text(b, 12, IDLE)
        b.label:SetPoint("CENTER", 0, -1)
        b.label:SetJustifyH("CENTER")
        b.label:SetText(def.label)
        local hover = T.Fill(b, "HIGHLIGHT", 0, { 1, 0.9, 0.6 }, 0.08)
        hover:SetAllPoints()
        b:SetScript("OnClick", function() W.Show(key) end)
        return b
    end
    local function cog()
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(TAB_H + 4, TAB_H)
        T.Wood(b, 0)
        T.Brass(b, 12)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", 0, 0)
        icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hover = T.Fill(b, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.12)
        hover:SetAllPoints()
        b:SetScript("OnClick", function() spec.cog.open() end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Options")
            GameTooltip:AddLine(spec.cog.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end

    -- Builds the board inside `container`, once.
    function W.Attach(container)
        if frame then return end
        frame = container
        T.Wood(frame, 0)
        T.Brass(frame, 14)

        local left, right = T.Panel(frame), T.Panel(frame)
        left:SetPoint("TOPLEFT", EDGE, -EDGE)
        left:SetPoint("BOTTOMLEFT", EDGE, EDGE)
        left:SetWidth(SPLIT)
        right:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0)
        right:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
        W.left, W.right = left, right

        local x, xr = 14, 14
        for _, key in ipairs(order) do
            local def = W.defs[key]
            if def and def.right then xr = xr + TAB_W + 4 end
        end
        xr = xr - TAB_W - 4
        for _, key in ipairs(order) do
            local def = W.defs[key]
            if def then
                local l, r = CreateFrame("Frame", nil, left), CreateFrame("Frame", nil, right)
                l:SetAllPoints()
                r:SetAllPoints()
                l:Hide()
                r:Hide()
                local page = def.build(l, r)
                page.left, page.right = l, r
                page.tab = tab(def, key)
                if def.right then
                    page.tab:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -xr, 4)
                    xr = xr - TAB_W - 4
                else
                    page.tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x, 4)
                    x = x + TAB_W + 4
                end
                W.pages[key] = page
            end
        end
        if spec.cog then
            W.cog = cog()
            W.cog:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x + 6, 4)
        end
        frame:HookScript("OnShow", function() W:Refresh() end)
    end

    -- Shows page `key`, focused on `arg` when given.
    function W.Show(key, arg)
        if not frame then return end
        local page = W.pages[key] or W.pages[order[1]]
        if not page then return end
        for k, p in pairs(W.pages) do
            local on = p == page
            p.left:SetShown(on)
            p.right:SetShown(on)
            p.tab.glow:SetShown(on)
            local c = on and T.GOLD or IDLE
            p.tab.label:SetTextColor(c[1], c[2], c[3])
            p.tab:SetFrameLevel(frame:GetFrameLevel() + (on and 3 or 1))
            if on then current = k end
        end
        if not frame:IsShown() then frame:Show() end
        page:Refresh()
        if arg ~= nil and page.Focus then page:Focus(arg) end
    end
    -- Opens the board on page `key` (its first by default), focused on `arg`: in the guild window,
    -- or where it was attached when there is none (the tests).
    function W.Open(key, arg)
        local host = board[spec.host]
        if host then
            if not host() then return end
        elseif frame then
            frame:Show()
        end
        if not frame then return end
        W.Show(key or current or order[1], arg)
        log("Window", "Opened %s on %s", spec.name, tostring(current))
    end
    function W.Toggle()
        if W:IsVisible() then W.Close() else W.Open() end
    end
    function W.Close()
        local unhost = board[spec.unhost]
        if unhost then unhost() elseif frame then frame:Hide() end
    end
    function W:IsVisible() return frame ~= nil and frame:IsVisible() end
    function W:Refresh()
        if not (frame and frame:IsShown() and current) then return end
        local page = W.pages[current]
        if page then page:Refresh() end
    end
    function W.Current() return current end
    function W.Frame() return frame end
    return W
end

local W = board.NewBoard({ name = "the Bounty Board", order = { "bounties", "leaderboard", "memory", "shame", "kudos" },
    host = "ShowBountyHost", unhost = "HideBountyHost",
    cog = { tip = "Where bounty banners appear, their size and how long they stay.",
        open = function() if board.Options then board.Options.Open() end end } })
board.Window = W
board.page = W   -- Bounty.lua refreshes the board through board.page

if board.Ledger then board.Ledger.Listen(function() W:Refresh() end) end
-- A player in sight shows the face of their race: a new target, focus or group repaints portraits.
local watch = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "GROUP_ROSTER_UPDATE" }) do
    pcall(watch.RegisterEvent, watch, event)
end
local repaint
watch:SetScript("OnEvent", function()
    if repaint or not W:IsVisible() then return end
    repaint = true
    C_Timer.After(0.3, function()
        repaint = false
        W:Refresh()
    end)
end)
if board.PvP then
    board.PvP.Listen("kill", function() W:Refresh() end)
    board.PvP.Listen("death", function() W:Refresh() end)
end
