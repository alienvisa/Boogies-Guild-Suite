local _, board = ...
local T, P, D, S = board.Theme, board.Progress, board.Dungeons, board.PvPStats
----------------------------------------------------------------------
-- Boogie's Guild Suite - the guild's leaderboard
--
-- Three rankings, chosen above the list, this week or all time, from the game's own statistics
-- (Progress.lua, PvPStats.lua) but for world killing blows, which are on enemy players only:
--
--   Dungeons & Raids  by the dungeons cleared (end boss killed), then the raids, then end boss kills
--   World PvP         by honorable kills outside battlegrounds, then killing blows on enemy players,
--                     then the fewest deaths
--   Battlegrounds     by victories, then honorable kills, then killing blows
--
-- Right: the chosen member's record in that ranking: every dungeon and raid with how often they
-- cleared it (choosing one opens it on its own page), their duels and bounties, or every
-- battleground with what they did there.
----------------------------------------------------------------------
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local VIEWS = { { "dungeons", "Dungeons & Raids" }, { "world", "World PvP" }, { "battles", "Battlegrounds" } }

-- "1 HK", "3 HKs".
local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end
-- What the PvP rankings say when there is nobody in them.
local function emptyPvP(week, what)
    if not (P.Supported() and P.Sheets()) then return D.EmptyText() end
    if week then return "Nobody has fought in " .. what .. " this week yet." end
    return "Nobody has shared their PvP statistics yet. They show as guildmates log in with this version of Boogie's Guild Suite."
end

----------------------------------------------------------------------
-- Each ranking: its columns (three centred, one on the right), its rows and what it says when there
-- are none.
----------------------------------------------------------------------
local RANKINGS = {
    dungeons = {
        cols = { "Dungeons", "Raids", "Kills" }, right = "Deaths",
        values = function(row, page)
            return row.cleared .. "/" .. page.dungeons, row.raids .. "/" .. page.raidCount, row.kills + row.raidKills, row.deaths
        end,
        rows = function(week) return P.Standings(week) end,
        empty = function(week) return week and "Nobody has cleared a dungeon this week yet." or D.EmptyText() end,
    },
    world = {
        cols = { "HKs", "KBs", "K/D" }, right = "Deaths",
        values = function(row)
            return row.hk, row.kb, row.deaths > 0 and string.format("%.1f", row.kb / row.deaths) or "—", row.deaths
        end,
        rows = function(week) return S.WorldStandings(week) end,
        empty = function(week) return emptyPvP(week, "world PvP") end,
    },
    battles = {
        cols = { "Won", "Played", "HKs" }, right = "KBs",
        values = function(row) return row.won, row.played, row.hk, row.kb end,
        rows = function(week) return S.BattleStandings(week) end,
        empty = function(week) return emptyPvP(week, "a battleground") end,
    },
}

local function build(left, right)
    local page = { week = false, view = "dungeons" }
    local members = {}
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Leaderboard")
    -- All time or this week, across from the heading; the ranking under it.
    local filters = T.Filters(left, { { "all", "All time" }, { "week", "This week" } }, function(key)
        page.week = key == "week"
        page:Refresh()
    end)
    local across = 0
    for _, b in pairs(filters.buttons) do across = across + (b:GetWidth() or 0) + 14 end
    filters:SetPoint("TOPLEFT", left, "TOPRIGHT", -16 - across + 14, -20)
    local resets = T.Text(left, 10, T.FADED)
    resets:SetPoint("TOPRIGHT", -16, -40)
    resets:SetJustifyH("RIGHT")
    local views = T.Filters(left, VIEWS, function(key)
        page.view = key
        page:Refresh()
    end)
    views:SetPoint("TOPLEFT", 16, -58)

    -- Column centres, clear of the names on the left and the last column on the right.
    local CENTRES = { 184, 234, 270 }
    local heads = {}
    for i, x in ipairs(CENTRES) do
        local fs = T.Text(left, 9, T.FADED)
        fs:SetPoint("TOP", left, "TOPLEFT", x + 6, -88)
        fs:SetJustifyH("CENTER")
        heads[i] = fs
    end
    local rankHead = T.Text(left, 9, T.FADED)
    rankHead:SetPoint("TOP", left, "TOPLEFT", 26, -88)
    rankHead:SetText("#")
    local nameHead = T.Text(left, 9, T.FADED)
    nameHead:SetPoint("TOPLEFT", 74, -88)
    nameHead:SetText("NAME")
    local lastHead = T.Text(left, 9, T.FADED)
    lastHead:SetPoint("TOPRIGHT", -36, -88)
    lastHead:SetJustifyH("RIGHT")
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -102)
    rule:SetPoint("TOPRIGHT", -12, -102)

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
        r.name:SetWidth(100)
        r.cols = {}
        for i, x in ipairs(CENTRES) do
            local fs = T.Text(r, 12, T.INK)
            fs:SetPoint("CENTER", r, "LEFT", x, 0)
            fs:SetJustifyH("CENTER")
            r.cols[i] = fs
        end
        r.last = T.Text(r, 12, T.INK)
        r.last:SetPoint("RIGHT", -8, 0)
        r.last:SetJustifyH("RIGHT")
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
        local a, b, c, last = RANKINGS[page.view].values(row, page)
        r.cols[1]:SetText(a)
        r.cols[2]:SetText(b)
        r.cols[3]:SetText(c)
        r.last:SetText(last)
    end, function(row) return row.name end, function(row) page:ShowMember(row) end)
    list.scroll:SetPoint("TOPLEFT", 6, -106)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)

    ------------------------------------------------------------------
    -- A member: who they are and four boxes, then what the ranking adds
    ------------------------------------------------------------------
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local hint = T.Para(none, 13, T.FADED, 330)
    hint:SetPoint("CENTER", 0, 20)
    hint:SetJustifyH("CENTER")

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
    local parts = {}
    for _, v in ipairs(VIEWS) do
        local f = CreateFrame("Frame", nil, card)
        f:SetAllPoints()
        parts[v[1]] = f
    end

    -- Dungeons & Raids: every dungeon and raid, with how often the member cleared it.
    local dungeonPart = parts.dungeons
    local section = T.Section(dungeonPart, "Dungeons and raids")
    section:SetPoint("TOPLEFT", 18, -152)
    local done = T.List(dungeonPart, 24, function(r)
        r.badge = D.Badge(r, 22)
        r.badge:SetPoint("LEFT", 4, 0)
        r.check = r:CreateTexture(nil, "OVERLAY")
        r.check:SetSize(12, 12)
        r.check:SetPoint("BOTTOMRIGHT", r.badge, "BOTTOMRIGHT", 3, -2)
        r.check:SetTexture(READY)
        r.name = T.Text(r, 11, T.INK)
        r.name:SetPoint("LEFT", 32, 0)
        r.name:SetPoint("RIGHT", -110, 0)
        r.kind = T.Text(r, 10, T.FADED)
        r.kind:SetPoint("RIGHT", -52, 0)
        r.kind:SetJustifyH("RIGHT")
        r.kills = T.Text(r, 11, T.INK)
        r.kills:SetPoint("RIGHT", -8, 0)
        r.kills:SetJustifyH("RIGHT")
    end, function(r, entry)
        local k = page.member and page.member.done and page.member.done[entry.key] or 0
        r.badge:Set(entry)
        r.badge.icon:SetDesaturated(k == 0)
        r.badge:SetAlpha(k > 0 and 1 or 0.55)
        r.check:SetShown(k > 0)
        local c = k > 0 and T.INK or T.FADED
        r.name:SetTextColor(c[1], c[2], c[3])
        r.name:SetText(entry.name)
        r.kind:SetText(D.Level(entry))
        r.kills:SetText(k > 0 and ("×" .. k) or "")
    end, function(entry) return entry.key end, function(entry)
        D.Show(entry.raid and "raids" or "dungeons", entry.key)
    end)
    done.scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -166)
    done.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)

    -- World PvP: their record across all of PvP, their duels and their bounties.
    local worldPart = parts.world
    local worldSection = T.Section(worldPart, "Highlights")
    worldSection:SetPoint("TOPLEFT", 18, -152)
    local fields = {}
    for i, caption in ipairs({ "Kills per death", "Duels", "All of PvP", "Bounties" }) do
        local f = T.Field(worldPart, caption, 110, 360)
        f:SetPoint("TOPLEFT", 18, -170 - (i - 1) * 18)
        fields[i] = f
    end
    local worldNote = T.Para(worldPart, 10, T.FADED, 360)
    worldNote:SetPoint("TOPLEFT", 18, -252)
    worldNote:SetText("Outside battlegrounds. Killing blows are on enemy players only. All of PvP counts battlegrounds too.")

    -- Battlegrounds: each one, with what the member did there.
    local battlePart = parts.battles
    local battleSection = T.Section(battlePart, "Battlegrounds")
    battleSection:SetPoint("TOPLEFT", 18, -152)
    local battleList = T.List(battlePart, 40, function(r)
        r.badge = D.Badge(r, 28)
        r.badge:SetPoint("LEFT", 4, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 40, -5)
        r.name:SetPoint("RIGHT", -120, 0)
        r.score = T.Text(r, 12, T.INK)
        r.score:SetPoint("TOPRIGHT", -8, -5)
        r.score:SetJustifyH("RIGHT")
        r.goals = T.Text(r, 10, T.FADED)
        r.goals:SetPoint("TOPLEFT", 40, -22)
        r.goals:SetPoint("RIGHT", -8, 0)
    end, function(r, bg)
        local one = page.member and page.member.by and page.member.by[bg.key]
        local played = one and one.played or 0
        r.badge:Set(bg)
        r.badge.icon:SetDesaturated(played == 0)
        r.badge:SetAlpha(played > 0 and 1 or 0.55)
        local c = played > 0 and T.INK or T.FADED
        r.name:SetTextColor(c[1], c[2], c[3])
        r.name:SetText(bg.name)
        if played == 0 and not (one and one.hk > 0) then
            r.score:SetText("")
            r.goals:SetText("Not fought here" .. (page.week and " this week" or ""))
            return
        end
        r.score:SetText(one.won .. " won of " .. played .. T.Color(T.FADED, "  " .. S.Rate(one.won, played)))
        local bits = { count(one.hk, "HK", "HKs"), count(one.kb, "KB", "KBs") }
        for i, goal in ipairs(bg.goals) do
            if (one.goals[i] or 0) > 0 then bits[#bits + 1] = count(one.goals[i], goal[2], goal[3]) end
        end
        r.goals:SetText(table.concat(bits, "  ·  "))
    end, function(bg) return bg.key end)
    battleList.scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -166)
    battleList.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)

    local function bounties(who, week)
        if not board.Ledger then return "—" end
        for _, row in ipairs(board.Ledger.Standings(week)) do
            if row.name == who then
                if row.claims == 0 then break end
                return count(row.claims, "fulfilled", "fulfilled") .. " for " .. T.Short(row.copper)
            end
        end
        return "None fulfilled" .. (week and " this week" or "")
    end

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
        local when = self.week and "this week" or "all time"
        for key, f in pairs(parts) do f:SetShown(key == self.view) end
        -- Each box is a quarter of the card: short lines only.
        if self.view == "world" then
            stats[1]:Set(row.hk, "Honorable kills", when)
            stats[2]:Set(row.kb, "Killing blows", when)
            stats[3]:Set(row.deaths, "Deaths", when)
            stats[4]:Set(row.duelsWon, "Duels won", row.duelsLost .. " lost")
            fields[1]:Set(S.Ratio(row.kb, row.deaths))
            fields[2]:Set(row.duelsWon + row.duelsLost == 0 and "None fought"
                or (row.duelsWon .. " won, " .. row.duelsLost .. " lost"))
            fields[3]:Set(count(row.allHK, "honorable kill", "honorable kills") .. ", "
                .. count(row.allKB, "killing blow", "killing blows"))
            fields[4]:Set(bounties(row.name, self.week))
        elseif self.view == "battles" then
            stats[1]:Set(row.won, "Victories", "of " .. row.played .. " played")
            stats[2]:Set(S.Rate(row.won, row.played), "Win rate", when)
            stats[3]:Set(row.hk, "Honorable kills", row.kb .. " killing blows")
            stats[4]:Set(row.deaths, "Deaths", when)
            battleList:SetItems(S.BATTLEGROUNDS)
        else
            stats[1]:Set(row.cleared .. "/" .. self.dungeons, "Dungeons", "cleared")
            stats[2]:Set(row.raids .. "/" .. self.raidCount, "Raids", "cleared")
            stats[3]:Set(row.kills + row.raidKills, "End bosses", row.entered .. " entered")
            stats[4]:Set(row.deaths, "Deaths", when)
            done:SetItems(P.Catalog(), "The game lists no dungeons.")
        end
    end

    function page:Refresh()
        local ranking = RANKINGS[self.view]
        filters:Select(self.week and "week" or "all")
        views:Select(self.view)
        resets:SetText(self.week and ("resets " .. T.In(P.ResetsIn())) or "")
        for i, fs in ipairs(heads) do fs:SetText(ranking.cols[i]:upper()) end
        lastHead:SetText(ranking.right:upper())
        members = D.Roster()
        self.dungeons, self.raidCount = #P.Instances(false), #P.Instances(true)
        local rows = ranking.rows(self.week)
        hint:SetText(ranking.empty(self.week))
        list:SetItems(rows, ranking.empty(self.week))
        local chosen = self.member and list:Select(self.member.name)
        if not chosen and rows[1] then chosen = list:Select(rows[1].name) end
        self:ShowMember(chosen)
    end
    -- Opens on `who`: a name, from the dungeon pages and the records (on Dungeons & Raids), or
    -- { name, view }.
    function page:Focus(who)
        if type(who) == "table" then
            self.view = RANKINGS[who.view] and who.view or self.view
            who = who.name
        else
            self.view = "dungeons"
        end
        self.member = { name = who }
        self:Refresh()
    end
    return page
end

D.Register("progress", { label = "Leaderboard", build = build })
