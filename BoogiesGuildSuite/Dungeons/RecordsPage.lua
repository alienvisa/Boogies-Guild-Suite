local _, board = ...
local T, P, D = board.Theme, board.Progress, board.Dungeons
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Dungeons & Raids records
--
-- Left: the guild's totals, this week or all time. Right: its titles, each held by the guildmate
-- with the most of something (the fewest, for Unbroken), and what it took; choosing one opens the
-- holder on the leaderboard.
----------------------------------------------------------------------
local MIN_ENTERED = 10   -- dungeons a member must have entered to be Unbroken

-- "1 dungeon", "3 dungeons".
local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end
-- key, title, icon, what counts (higher wins unless the sixth is true: lower wins), and how the
-- holder's count reads.
local TITLES = {
    { "veteran", "Dungeon Veteran", "INV_Misc_Head_Dragon_01", function(r) return r.cleared end,
        function(n) return count(n, "dungeon cleared", "dungeons cleared") end },
    { "hunter", "Boss Hunter", "INV_Sword_04", function(r) return r.kills end,
        function(n) return count(n, "end boss slain", "end bosses slain") end },
    { "raider", "Raider", "INV_Misc_Head_Dragon_Black", function(r) return r.raidKills end,
        function(n) return count(n, "raid boss slain", "raid bosses slain") end },
    { "regular", "Regular", "INV_Misc_Key_03", function(r) return r.entered end,
        function(n) return count(n, "dungeon entered", "dungeons entered") end },
    { "fodder", "Cannon Fodder", "INV_Misc_Bone_HumanSkull_01", function(r) return r.deaths end,
        function(n) return count(n, "death in dungeons and raids", "deaths in dungeons and raids") end },
    { "unbroken", "Unbroken", "INV_Shield_06", function(r)
        if r.entered < MIN_ENTERED then return end
        return r.deaths / r.entered
    end, function(_, r) return count(r.deaths, "death", "deaths") .. " in " .. count(r.entered, "dungeon", "dungeons") end, true },
}

-- The holder of each title among `rows`: { [key] = { row, value } }. Ties go to the first by name.
local function holders(rows)
    local out = {}
    for _, t in ipairs(TITLES) do
        local best
        for _, row in ipairs(rows) do
            local v = t[4](row)
            if v and (t[6] or v > 0) then
                local better = not best or (t[6] and v < best.value or (not t[6] and v > best.value))
                    or (v == best.value and row.name < best.row.name)
                if better then best = { row = row, value = v } end
            end
        end
        out[t[1]] = best
    end
    return out
end
D.Holders = holders

local function build(left, right)
    local page = { week = false }
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Records")
    local filters = T.Filters(left, { { "all", "All time" }, { "week", "This week" } }, function(key)
        page.week = key == "week"
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local resets = T.Text(left, 10, T.FADED)
    resets:SetPoint("TOPRIGHT", -16, -52)
    resets:SetJustifyH("RIGHT")

    local dungeons = T.Section(left, "Dungeons")
    dungeons:SetPoint("TOPLEFT", 18, -86)
    local first = T.Stats(left, 3, 336)
    first:SetPoint("TOPLEFT", 18, -104)
    local raids = T.Section(left, "Raids")
    raids:SetPoint("TOPLEFT", 18, -172)
    local second = T.Stats(left, 3, 336)
    second:SetPoint("TOPLEFT", 18, -190)
    local note = T.Para(left, 11, T.FADED, 330)
    note:SetPoint("TOPLEFT", 20, -262)

    ------------------------------------------------------------------
    -- The titles
    ------------------------------------------------------------------
    local titles = T.Text(right, 22, T.RED, true)
    titles:SetPoint("TOPLEFT", 16, -14)
    titles:SetText("Titles")
    local cards = {}
    for i, t in ipairs(TITLES) do
        local c = CreateFrame("Button", nil, right)
        c:SetHeight(50)
        c:SetPoint("TOPLEFT", 14, -50 - (i - 1) * 54)
        c:SetPoint("RIGHT", -14, 0)
        local hover = T.Fill(c, "HIGHLIGHT", 0, T.INK, 0.07)
        hover:SetAllPoints()
        c.line = T.Rule(c, T.FADED, 0.3)
        c.line:SetPoint("BOTTOMLEFT", 4, -2)
        c.line:SetPoint("BOTTOMRIGHT", -4, -2)
        local box = CreateFrame("Frame", nil, c)
        box:SetSize(40, 40)
        box:SetPoint("LEFT", 4, 0)
        c.icon = box:CreateTexture(nil, "ARTWORK")
        c.icon:SetAllPoints()
        c.icon:SetTexture("Interface\\Icons\\" .. t[3])
        c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        T.Rim(box, T.BRASS, 0.9, "OVERLAY")
        c.title = T.Text(c, 15, T.RED, true)
        c.title:SetPoint("TOPLEFT", 54, -5)
        c.title:SetText(t[2])
        c.holder = T.Text(c, 12, T.INK)
        c.holder:SetPoint("TOPLEFT", 54, -24)
        c.what = T.Text(c, 10, T.FADED)
        c.what:SetPoint("TOPRIGHT", -8, -26)
        c.what:SetJustifyH("RIGHT")
        c:SetScript("OnClick", function(self) if self.name then D.Show("progress", self.name) end end)
        cards[i] = c
    end

    function page:Refresh()
        filters:Select(self.week and "week" or "all")
        resets:SetText(self.week and ("resets " .. T.In(P.ResetsIn())) or "")
        local t = P.Totals(self.week)
        local when = self.week and "this week" or "all time"
        local nd, nr = #P.Instances(false), #P.Instances(true)
        first[1]:Set(t.kills, "End bosses", when)
        first[2]:Set(t.cleared .. "/" .. nd, "Cleared", "by someone")
        first[3]:Set(t.entered, "Entered", when)
        second[1]:Set(t.raidKills, "Raid bosses", when)
        second[2]:Set(t.raids .. "/" .. nr, "Cleared", "by someone")
        second[3]:Set(t.deaths, "Deaths", when)
        note:SetText(t.members == 0 and D.EmptyText() or (t.members .. (t.members == 1 and " guildmate shares" or " guildmates share")
            .. " their progress. It comes from the game's statistics, read by Boogie's Guild Suite."))
        local held = holders(P.Standings(self.week))
        for i, title in ipairs(TITLES) do
            local c, h = cards[i], held[title[1]]
            c.name = h and h.row.name
            c.holder:SetText(h and h.row.name or T.Color(T.FADED, "Nobody yet"))
            c.what:SetText(h and title[5](h.value, h.row) or "")
        end
    end
    return page
end

D.Register("records", { label = "Records", right = true, build = build })
