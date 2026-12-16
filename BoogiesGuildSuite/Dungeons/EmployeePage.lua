local _, board = ...
local T, E, D = board.Theme, board.Employee, board.Dungeons
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Employee of the Month page of the Leaderboard
--
-- Left: this month's Employee of the Month, chosen by last month's votes, and the hall of fame of
-- the months before. Right: today's vote, and this month's standings so far.
----------------------------------------------------------------------
-- "in 5 hours", "in 40 minutes": until the realm's next day.
local function untilTomorrow()
    local t, today = GetServerTime(), E.Day()
    local step = 3600
    local s = 0
    while s < 2 * 86400 and E.Day(t + s) == today do s = s + step end
    -- Back to the minute it turned.
    local lo = s - step
    while lo < s and E.Day(t + lo) == today do lo = lo + 60 end
    return T.In(lo)
end

local function build(left, right)
    local C = board.Crafting.Board
    local page = {}

    ------------------------------------------------------------------
    -- This month's employee, and the hall of fame
    ------------------------------------------------------------------
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Employee of the Month")
    local monthHead = T.Section(left, "")
    monthHead:SetPoint("TOPLEFT", 18, -56)

    local portrait = T.Portrait(left, 84)
    portrait:SetPoint("TOPLEFT", 24, -78)
    local name = T.Text(left, 20, T.INK, true)
    name:SetPoint("TOPLEFT", portrait, "TOPRIGHT", 14, -12)
    name:SetPoint("RIGHT", left, "RIGHT", -16, 0)
    name:SetJustifyH("LEFT")
    local votes = T.Text(left, 12, T.FADED)
    votes:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
    votes:SetPoint("RIGHT", left, "RIGHT", -16, 0)
    votes:SetJustifyH("LEFT")
    local cheer = T.Text(left, 12, T.GREEN)
    cheer:SetPoint("TOPLEFT", votes, "BOTTOMLEFT", 0, -6)
    local nobody = T.Para(left, 12, T.FADED, 320)
    nobody:SetPoint("TOPLEFT", 22, -84)

    local hallHead = T.Section(left, "Hall of Fame")
    hallHead:SetPoint("TOPLEFT", 18, -188)
    local hall = T.List(left, 26, function(r)
        r.month = T.Text(r, 12, T.RED, true)
        r.month:SetPoint("LEFT", 12, 0)
        r.month:SetWidth(120)
        r.month:SetJustifyH("LEFT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 136, 0)
        r.name:SetPoint("RIGHT", -64, 0)
        r.name:SetJustifyH("LEFT")
        r.votes = T.Text(r, 11, T.FADED)
        r.votes:SetPoint("RIGHT", -10, 0)
        r.votes:SetJustifyH("RIGHT")
    end, function(r, entry)
        r.month:SetText(E.MonthName(entry.month))
        r.name:SetText(C.Name(entry.key, page.roster))
        r.votes:SetText(entry.votes and C.Count(entry.votes, "vote", "votes") or "")
    end, function(entry) return "h:" .. entry.month end)
    hall.scroll:SetPoint("TOPLEFT", hallHead, "BOTTOMLEFT", -10, -8)
    hall.scroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -30, 14)
    page.hall = hall

    ------------------------------------------------------------------
    -- Today's vote, and this month's standings
    ------------------------------------------------------------------
    local voteHead = T.Text(right, 22, T.RED, true)
    voteHead:SetPoint("TOPLEFT", 16, -14)
    voteHead:SetText("Cast Your Vote")
    local about = T.Para(right, 12, T.INK, 460)
    about:SetPoint("TOPLEFT", 18, -48)
    about:SetPoint("RIGHT", right, "RIGHT", -24, 0)
    -- Who to vote for: the player types a name, and the closest names show under the box. Enter
    -- takes the first of them (and votes, once one is taken); a click takes any.
    local SHOWN = 8
    local box = T.Edit(right, 214, 64)
    box:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 6, -12)
    page.box = box
    local hint = T.Text(box, 12, T.FADED)
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText("Type a guildmate's name")
    local list = CreateFrame("Frame", nil, right)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
    list:SetWidth(232)
    list:SetFrameLevel(right:GetFrameLevel() + 40)
    T.Fill(list, "BACKGROUND", 0, { 0.06, 0.04, 0.02 }, 0.96):SetAllPoints()
    T.Rim(list, T.BRASS, 0.9, "BORDER")
    list:Hide()
    page.suggestions = list
    local rows = {}
    local vote
    local function choose(key)
        page.choice = key
        box:SetText(E.NameOf(key))
        box:SetCursorPosition(#box:GetText())
        list:Hide()
        vote:SetEnabled(true)
    end
    page.Choose = choose
    for i = 1, SHOWN do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(20)
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
        r:SetPoint("RIGHT", -4, 0)
        r.top = T.Fill(r, "BACKGROUND", 0, T.BRASS, 0.22)
        r.top:SetAllPoints()
        local hover = T.Fill(r, "HIGHLIGHT", 0, { 1, 1, 1 }, 0.12)
        hover:SetAllPoints()
        r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetPoint("RIGHT", -6, 0)
        r.text:SetJustifyH("LEFT")
        r:SetScript("OnClick", function(self) if self.key then choose(self.key) end end)
        rows[i] = r
    end
    page.rows = rows
    local function suggest()
        local found = E.Suggest(box:GetText(), SHOWN)
        page.found = found
        for i, r in ipairs(rows) do
            local c = found[i]
            r.key = c and c.key
            r:SetShown(c ~= nil)
            r.top:SetShown(i == 1)
            if c then
                r.text:SetText(E.NameOf(c.key) .. (c.online and "" or "|cff8c8c8c (offline)|r"))
            end
        end
        list:SetHeight(8 + #found * 20)
        list:SetShown(#found > 0 and box:HasFocus())
    end
    box:SetScript("OnTextChanged", function(self, typed)
        hint:SetShown((self:GetText() or "") == "" and not self:HasFocus())
        if not typed then return end
        page.choice = nil
        vote:SetEnabled(false)
        suggest()
    end)
    box:SetScript("OnEditFocusGained", function(self)
        hint:Hide()
        if not page.choice then suggest() end
    end)
    -- Late, so a click on a suggestion lands first.
    box:SetScript("OnEditFocusLost", function(self)
        C_Timer.After(0.2, function()
            if not box:HasFocus() then list:Hide() end
            hint:SetShown((box:GetText() or "") == "" and not box:HasFocus())
        end)
    end)
    box:SetScript("OnEnterPressed", function(self)
        if page.choice then
            self:ClearFocus()
            vote:Click()
            return
        end
        local first = page.found and page.found[1]
        if first then choose(first.key) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        list:Hide()
        self:ClearFocus()
    end)
    vote = T.Button(right, "Vote", 100, function()
        if not page.choice then return end
        local ok, why = E.Vote(page.choice)
        if ok then
            page.choice = nil
            box:SetText("")
            box:ClearFocus()
            list:Hide()
        elseif why then
            page.why = why
        end
        page:Refresh()
    end)
    vote:SetPoint("LEFT", box, "RIGHT", 10, 0)
    page.vote = vote
    local status = T.Para(right, 12, T.FADED, 460)
    status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -10)
    page.status = status

    local standHead = T.Section(right, "")
    standHead:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -20)
    local mine = T.Text(right, 10, T.FADED)
    mine:SetPoint("TOPRIGHT", right, "TOPRIGHT", -24, -14)
    mine:SetJustifyH("RIGHT")
    local standings = T.List(right, 24, function(r)
        r.medal = r:CreateTexture(nil, "ARTWORK")
        r.medal:SetSize(20, 20)
        r.medal:SetPoint("LEFT", 8, 0)
        r.medal:SetTexture(T.RING)
        r.rank = T.Text(r, 11, T.INK)
        r.rank:SetPoint("CENTER", r.medal, "CENTER", 0, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 38, 0)
        r.name:SetWidth(200)
        r.name:SetJustifyH("LEFT")
        r.count = T.Text(r, 12, T.INK)
        r.count:SetPoint("RIGHT", -10, 0)
        r.count:SetJustifyH("RIGHT")
        r.you = T.Fill(r, "BACKGROUND", 0, T.AMBER, 0.14)
        r.you:SetAllPoints()
    end, function(r, row)
        local medal = T.MEDALS[row.rank]
        r.medal:SetShown(medal ~= nil)
        if medal then r.medal:SetVertexColor(medal[1], medal[2], medal[3]) end
        T.RankInk(r.rank, medal ~= nil)
        r.rank:SetText(row.rank)
        r.name:SetText(C.Name(row.key, page.roster))
        r.count:SetText(row.votes)
        r.you:SetShown(row.key == board.Owner())
    end, function(row) return "s:" .. row.key end)
    standings.scroll:SetPoint("TOPLEFT", standHead, "BOTTOMLEFT", -10, -8)
    standings.scroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -30, 14)
    page.standings = standings

    function page:Refresh()
        self.roster = board.Crafting.ProfDirectory.Roster()
        local month = E.Month()
        local me = board.Owner()

        -- This month's employee.
        monthHead:SetText(E.MonthName(month):upper())
        local now = E.Employee(month)
        portrait:SetShown(now ~= nil)
        name:SetShown(now ~= nil)
        votes:SetShown(now ~= nil)
        cheer:SetShown(now ~= nil and now.key == me)
        nobody:SetShown(now == nil)
        if now then
            local w = self.roster[now.key]
            portrait:Set(w and w.class, false, T.GOLD, E.NameOf(now.key))
            name:SetText(E.NameOf(now.key))
            votes:SetText(string.format("%s in %s", C.Count(now.votes or 0, "vote", "votes"), E.MonthName(now.voted, true)))
            cheer:SetText("That's you. Well done!")
        else
            nobody:SetText(string.format("Nobody had a vote in %s. Vote for a guildmate this month: whoever has the most becomes %s's Employee of the Month.",
                E.MonthName(E.Prev(month), true), E.MonthName(E.Next(month), true)))
        end
        self.employee = now
        local past = {}
        for _, entry in ipairs(E.Hall()) do
            if entry.month < month then past[#past + 1] = entry end
        end
        hall:SetItems(past, "The hall of fame fills as the months go by.")

        -- Today's vote.
        about:SetText(string.format("Each day, vote for the guildmate who did the most for the guild. Whoever has the most votes in %s is Employee of the Month for %s.",
            E.MonthName(month, true), E.MonthName(E.Next(month), true)))
        local voted = E.Voted()
        box:SetShown(voted == nil)
        if voted then list:Hide() end
        vote:SetShown(voted == nil)
        vote:SetEnabled(self.choice ~= nil)
        if voted then
            status:ClearAllPoints()
            status:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -12)
            status:SetPoint("RIGHT", right, "RIGHT", -24, 0)
            status:SetText(T.Color(T.GREEN, "You voted for " .. E.NameOf(voted) .. " today.") .. "  "
                .. "Your next vote opens " .. untilTomorrow() .. ".")
        else
            status:ClearAllPoints()
            status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -10)
            status:SetPoint("RIGHT", right, "RIGHT", -24, 0)
            local text = self.why and T.Color(T.RED, self.why)
                or (#E.Candidates() == 0 and "Nobody else is on the guild roster yet."
                or T.Color(T.AMBER, "You have a vote today.") .. "  Type a guildmate's name, pick them, and press Vote.")
            status:SetText(text)
        end
        self.why = nil

        -- This month so far.
        standHead:SetText((E.MonthName(month, true) .. " so far"):upper())
        local rows = E.Standings(month)
        for i, row in ipairs(rows) do row.rank = i end
        standings:SetItems(rows, "No votes yet this month.")
        local n = E.MyVotes(month)
        mine:SetText(n > 0 and ("You voted " .. C.Count(n, "time", "times") .. " this month") or "")
    end
    function page:Focus() end
    page:Refresh()
    return page
end

D.Register("employee", { label = "Employee", build = build })
E.Listen(function() D:Refresh() end)

-- Opens the Leaderboard on the Employee of the Month.
function board.ShowEmployee() D.Open("employee") end
