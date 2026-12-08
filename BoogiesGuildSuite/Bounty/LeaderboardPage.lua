local _, board = ...
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Leaderboard page
--
-- Left: guildmates ranked by the bounties they fulfilled and the gold those earned them, this week
-- or all time, with their world PvP kills and deaths. Right: the chosen member's record and the
-- bounties they fulfilled lately. Everything comes from the guild's ledger (Ledger.lua), so only
-- members running the addon are ranked.
----------------------------------------------------------------------
local LATELY = 4

-- The guild roster: key -> { level, class (as shown), classFile, online }.
local function roster()
    local out = {}
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return out end
    for i = 1, GetNumGuildMembers() or 0 do
        local full, _, _, level, class, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if type(full) == "string" then
            out[board.Owner(full)] = { level = level, class = class, classFile = classFile, online = online and true or false }
        end
    end
    return out
end

local function build(left, right)
    local page = { week = true }
    local members = {}
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Leaderboard")
    local filters = T.Filters(left, { { "week", "This week" }, { "all", "All time" } }, function(key)
        page.week = key == "week"
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local resets = T.Text(left, 10, T.FADED)
    resets:SetPoint("TOPRIGHT", -16, -52)
    resets:SetJustifyH("RIGHT")

    local COLS = { { "#", 20, "CENTER" }, { "Name", 68, "LEFT" }, { "K", 196, "CENTER" }, { "D", 222, "CENTER" },
        { "Bounties", 258, "CENTER" } }
    for _, col in ipairs(COLS) do
        local fs = T.Text(left, 9, T.FADED)
        if col[3] == "LEFT" then
            fs:SetPoint("TOPLEFT", col[2] + 6, -80)
        else
            fs:SetPoint("TOP", left, "TOPLEFT", col[2] + 6, -80)
            fs:SetJustifyH("CENTER")
        end
        fs:SetText(col[1]:upper())
    end
    local goldHead = T.Text(left, 9, T.FADED)
    goldHead:SetPoint("TOPRIGHT", -36, -80)
    goldHead:SetText("GOLD")
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -94)
    rule:SetPoint("TOPRIGHT", -12, -94)

    local list = T.List(left, 36, function(r)
        r.medal = r:CreateTexture(nil, "ARTWORK")
        r.medal:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        r.medal:SetSize(22, 22)
        r.medal:SetPoint("LEFT", 8, 0)
        r.ring = r:CreateTexture(nil, "OVERLAY")
        r.ring:SetTexture(T.RING)
        r.ring:SetAllPoints(r.medal)
        r.ring:SetVertexColor(0.45, 0.30, 0.12)
        r.rank = T.Text(r, 11, T.INK)
        r.rank:SetPoint("CENTER", r.medal, "CENTER", 0, 0)
        r.rank:SetJustifyH("CENTER")
        r.portrait = T.Portrait(r, 26)
        r.portrait:SetPoint("LEFT", 36, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 68, 0)
        r.name:SetWidth(116)
        r.k = T.Text(r, 12, T.INK)
        r.d = T.Text(r, 12, T.INK)
        r.n = T.Text(r, 12, T.INK)
        for i, fs in ipairs({ r.k, r.d, r.n }) do
            fs:SetPoint("CENTER", r, "LEFT", ({ 196, 222, 258 })[i], 0)
            fs:SetJustifyH("CENTER")
        end
        r.gold = T.Text(r, 12, T.INK)
        r.gold:SetPoint("RIGHT", -8, 0)
        r.gold:SetJustifyH("RIGHT")
    end, function(r, row)
        local medal = T.MEDALS[row.rank]
        r.medal:SetShown(medal ~= nil)
        r.ring:SetShown(medal ~= nil)
        if medal then r.medal:SetVertexColor(medal[1], medal[2], medal[3]) end
        r.rank:SetText(row.rank)
        T.RankInk(r.rank, medal)
        local m = members[row.name]
        r.portrait:Set(m and (m.classFile or m.class), false, nil, row.name)
        r.name:SetText(row.name)
        r.k:SetText(row.kills)
        r.d:SetText(row.deaths)
        r.n:SetText(row.claims)
        r.gold:SetText(T.Short(row.copper))
    end, function(row) return row.name end, function(row) page:ShowMember(row) end)
    list.scroll:SetPoint("TOPLEFT", 6, -98)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)

    ------------------------------------------------------------------
    -- A member
    ------------------------------------------------------------------
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local hint = T.Para(none, 13, T.FADED, 330)
    hint:SetPoint("CENTER", 0, 20)
    hint:SetJustifyH("CENTER")
    hint:SetText("Fulfill a bounty with a kill in world PvP to make the board. Choose a name to see their record.")

    local card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local portrait = T.Portrait(card, 64)
    portrait:SetPoint("TOPLEFT", 16, -12)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 92, -16)
    local name = T.Text(card, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 92, -33)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 92, -60)
    local stats = T.Stats(card, 4, 370)
    stats:SetPoint("TOPLEFT", 18, -88)
    local highlights = T.Section(card, "Highlights")
    highlights:SetPoint("TOPLEFT", 18, -152)
    local streak = T.Field(card, "Best streak", 100, 360)
    streak:SetPoint("TOPLEFT", 18, -170)
    local ratio = T.Field(card, "Kills per death", 100, 360)
    ratio:SetPoint("TOPLEFT", 18, -188)
    local lately = T.Section(card, "Lately")
    lately:SetPoint("TOPLEFT", 18, -216)
    local lines = {}
    for i = 1, LATELY do
        local line = CreateFrame("Frame", nil, card)
        line:SetSize(370, 30)
        line:SetPoint("TOPLEFT", 18, -234 - (i - 1) * 31)
        line.what = T.Text(line, 12, T.INK)
        line.what:SetPoint("TOPLEFT", 0, -2)
        line.what:SetPoint("RIGHT", -70, 0)
        line.where = T.Text(line, 10, T.FADED)
        line.where:SetPoint("TOPLEFT", 0, -17)
        line.gold = T.Text(line, 12, T.INK)
        line.gold:SetPoint("TOPRIGHT", 0, -2)
        line.gold:SetJustifyH("RIGHT")
        lines[i] = line
    end
    local nothing = T.Text(card, 11, T.FADED)
    nothing:SetPoint("TOPLEFT", 18, -236)
    nothing:SetText("No bounties fulfilled yet.")

    function page:ShowMember(row)
        self.member = row
        none:SetShown(row == nil)
        card:SetShown(row ~= nil)
        if not row then return end
        local m = members[row.name]
        portrait:Set(m and (m.classFile or m.class), false, T.MEDALS[row.rank], row.name)
        kicker:SetText("#" .. row.rank .. (self.week and " THIS WEEK" or " ALL TIME"))
        name:SetText(row.name)
        sub:SetText(m and ("Level " .. tostring(m.level or "?") .. " " .. (m.class or "")) or "")
        local sheet = (board.Ledger.Sheets() or {})[row.name]
        local week = board.Ledger.Standings(true)
        local weekRow
        for _, w in ipairs(week) do if w.name == row.name then weekRow = w end end
        local p = sheet and sheet.pvp or { k = 0, d = 0, s = 0 }
        stats[1]:Set(row.claims, "Bounties", self.week and "this week" or ((weekRow and weekRow.claims or 0) .. " this week"))
        stats[2]:Set(T.Short(row.copper), "Gold earned", self.week and "this week" or "all time")
        stats[3]:Set(row.kills, "Kills", self.week and ((p.k or 0) .. " all time") or ((weekRow and weekRow.kills or 0) .. " this week"))
        stats[4]:Set(row.deaths, "Deaths", self.week and ((p.d or 0) .. " all time") or ((weekRow and weekRow.deaths or 0) .. " this week"))
        streak:Set((p.s or 0) .. " kills without dying")
        ratio:Set(row.deaths > 0 and string.format("%.1f", row.kills / row.deaths) or (row.kills > 0 and "Never died" or "—"))
        local claims = sheet and sheet.claims or {}
        for i, line in ipairs(lines) do
            local c = claims[i]
            line:SetShown(c ~= nil)
            if c then
                line.what:SetText("Killed " .. c.t .. T.Color(T.FADED, "  for " .. c.p))
                line.where:SetText((c.z or "Somewhere") .. "  ·  " .. T.Ago(c.at))
                line.gold:SetText(T.Short(board.Ledger.ClaimTotal(c)))
            end
        end
        nothing:SetShown(#claims == 0)
    end

    function page:Refresh()
        filters:Select(self.week and "week" or "all")
        resets:SetText(self.week and ("resets " .. T.In(board.Ledger.ResetsIn())) or "")
        members = roster()
        local rows = board.Ledger.Standings(self.week)
        list:SetItems(rows, board.Ledger.Sheets() and "Nobody fulfilled a bounty or fought in world PvP yet." or "Join a guild to see its leaderboard.")
        local chosen = self.member and list:Select(self.member.name)
        if not chosen and rows[1] then chosen = list:Select(rows[1].name) end
        self:ShowMember(chosen)
    end
    function page:Focus(name)
        self.member = { name = name }
        self:Refresh()
    end
    return page
end

board.Window.Register("leaderboard", { label = "Leaderboard", build = build })
