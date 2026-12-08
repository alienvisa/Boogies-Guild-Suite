local _, board = ...
local T, P, D, S = board.Theme, board.Progress, board.Dungeons, board.PvPStats
----------------------------------------------------------------------
-- Boogie's Guild Suite - the PvP page
--
-- Like the Dungeons and Raids pages (InstancesPage.lua), for player vs. player (PvPStats.lua).
-- Left: the open world and each battleground, with how many guildmates fought there and the
-- guild's honorable kills, this week or all time. Right: the chosen one, the guild's totals there,
-- and who fought there, best first; choosing a name opens them on the leaderboard's ranking for it.
----------------------------------------------------------------------
-- "1 HK", "3 HKs".
local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- What the guild did at `place`, on one line.
local function summary(place, total)
    if place.world then
        return count(total.hk, "HK", "HKs") .. "  ·  " .. count(total.kb, "KB", "KBs")
    end
    return total.won .. " won of " .. total.played
end
-- What one member did at `place`, on one line.
local function line(place, row)
    if place.world then return count(row.hk, "HK", "HKs") .. "  ·  " .. count(row.kb, "KB", "KBs") end
    return row.won .. " won of " .. row.played .. "  ·  " .. count(row.hk, "HK", "HKs")
end

local function build(left, right)
    local page = { week = false }
    local members = {}
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("PvP")
    local filters = T.Filters(left, { { "all", "All time" }, { "week", "This week" } }, function(key)
        page.week = key == "week"
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local resets = T.Text(left, 10, T.FADED)
    resets:SetPoint("TOPRIGHT", -16, -52)
    resets:SetJustifyH("RIGHT")

    local nameHead = T.Text(left, 9, T.FADED)
    nameHead:SetPoint("TOPLEFT", 52, -80)
    nameHead:SetText("WHERE")
    local byHead = T.Text(left, 9, T.FADED)
    byHead:SetPoint("TOP", left, "TOPLEFT", 252, -80)
    byHead:SetJustifyH("CENTER")
    byHead:SetText("FOUGHT BY")
    local hkHead = T.Text(left, 9, T.FADED)
    hkHead:SetPoint("TOPRIGHT", -36, -80)
    hkHead:SetText("HKS")
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -94)
    rule:SetPoint("TOPRIGHT", -12, -94)

    local list = T.List(left, 36, function(r)
        r.badge = D.Badge(r, 28)
        r.badge:SetPoint("LEFT", 8, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 46, -4)
        r.name:SetWidth(180)
        r.what = T.Text(r, 10, T.FADED)
        r.what:SetPoint("TOPLEFT", 46, -19)
        r.what:SetWidth(180)
        r.by = T.Text(r, 12, T.INK)
        r.by:SetPoint("CENTER", r, "LEFT", 246, 0)
        r.by:SetJustifyH("CENTER")
        r.hk = T.Text(r, 12, T.INK)
        r.hk:SetPoint("RIGHT", -8, 0)
        r.hk:SetJustifyH("RIGHT")
    end, function(r, row)
        local any = #row.ranking > 0
        r.badge:Set(row.place)
        r.badge.icon:SetDesaturated(not any)
        r.badge:SetAlpha(any and 1 or 0.55)
        r.name:SetText(row.place.name)
        local c = any and T.INK or T.FADED
        r.name:SetTextColor(c[1], c[2], c[3])
        if row.place.world then
            r.what:SetText("Outside battlegrounds")
        else
            r.what:SetText(row.total.played > 0 and summary(row.place, row.total)
                or ("Not fought here" .. (page.week and " this week" or "")))
        end
        r.by:SetText(any and #row.ranking or "—")
        r.hk:SetText(row.total.hk > 0 and row.total.hk or "")
    end, function(row) return row.place.key end, function(row) page:ShowPlace(row) end)
    list.scroll:SetPoint("TOPLEFT", 6, -98)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)

    ------------------------------------------------------------------
    -- One place
    ------------------------------------------------------------------
    local none = CreateFrame("Frame", nil, right)
    none:SetAllPoints()
    local hint = T.Para(none, 13, T.FADED, 330)
    hint:SetPoint("CENTER", 0, 20)
    hint:SetJustifyH("CENTER")

    local card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local badge = D.Badge(card, 64)
    badge:SetPoint("TOPLEFT", 16, -12)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 92, -16)
    local name = T.Text(card, 22, T.INK, true)
    name:SetPoint("TOPLEFT", 92, -33)
    name:SetPoint("RIGHT", -16, 0)
    local sub = T.Text(card, 11, T.FADED)
    sub:SetPoint("TOPLEFT", 92, -60)
    sub:SetPoint("RIGHT", -16, 0)
    local stats = T.Stats(card, 3, 370)
    stats:SetPoint("TOPLEFT", 18, -88)
    local section = T.Section(card, "Who fought there")
    section:SetPoint("TOPLEFT", 18, -152)

    local ranking = T.List(card, 32, function(r)
        r.medal = r:CreateTexture(nil, "ARTWORK")
        r.medal:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        r.medal:SetSize(20, 20)
        r.medal:SetPoint("LEFT", 6, 0)
        r.ring = r:CreateTexture(nil, "OVERLAY")
        r.ring:SetTexture(T.RING)
        r.ring:SetAllPoints(r.medal)
        r.ring:SetVertexColor(0.45, 0.30, 0.12)
        r.rank = T.Text(r, 10, T.INK)
        r.rank:SetPoint("CENTER", r.medal, "CENTER", 0, 0)
        r.rank:SetJustifyH("CENTER")
        r.portrait = T.Portrait(r, 24)
        r.portrait:SetPoint("LEFT", 32, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 62, 0)
        r.what = T.Text(r, 12, T.INK)
        r.what:SetPoint("RIGHT", -8, 0)
        r.what:SetJustifyH("RIGHT")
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
        r.what:SetText(page.place and line(page.place.place, row) or "")
    end, function(row) return row.name end, function(row)
        local place = page.place and page.place.place
        D.Show("progress", { name = row.name, view = place and place.world and "world" or "battles" })
    end)
    ranking.scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -166)
    ranking.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)

    function page:ShowPlace(row)
        self.place = row
        none:SetShown(row == nil)
        card:SetShown(row ~= nil)
        if not row then return end
        local place, total = row.place, row.total
        badge:Set(place)
        kicker:SetText(place.world and "OPEN WORLD" or "BATTLEGROUND")
        name:SetText(place.name)
        local when = self.week and "this week" or "all time"
        if place.world then
            sub:SetText("Duels: " .. total.duelsWon .. " won, " .. total.duelsLost .. " lost")
            stats[1]:Set(total.hk, "Honorable kills", when)
            stats[2]:Set(total.kb, "Killing blows", when)
            stats[3]:Set(total.deaths, "Deaths", when)
        else
            local bits = {}
            for i, goal in ipairs(place.goals) do bits[i] = count(total.goals[i], goal[2], goal[3]) end
            sub:SetText(table.concat(bits, "  ·  "))
            stats[1]:Set(total.won, "Victories", "of " .. total.played .. " battles")
            stats[2]:Set(S.Rate(total.won, total.played), "Win rate", when)
            stats[3]:Set(total.hk, "Honorable kills", total.kb .. " killing blows")
        end
        local where = place.world and "world PvP" or place.name
        ranking:SetItems(row.ranking, self.week and ("Nobody fought in " .. where .. " this week.")
            or ("Nobody in the guild has fought in " .. where .. " yet."))
    end

    function page:Refresh()
        filters:Select(self.week and "week" or "all")
        resets:SetText(self.week and ("resets " .. T.In(P.ResetsIn())) or "")
        members = D.Roster()
        local rows = {}
        for _, place in ipairs(S.Places()) do
            local r, total = S.Ranking(place, self.week)
            rows[#rows + 1] = { place = place, ranking = r, total = total }
        end
        local empty = (P.Supported() and P.Sheets() and S.Sharing() == 0)
            and "Nobody has shared their PvP statistics yet. They show as guildmates log in with this version of Boogie's Guild Suite."
            or (not (P.Supported() and P.Sheets()) and D.EmptyText() or nil)
        hint:SetText(empty or "")
        list:SetItems(empty and {} or rows, empty)
        local chosen = self.place and list:Select(self.place.place.key)
        if not chosen and rows[1] and not empty then chosen = list:Select(rows[1].place.key) end
        self:ShowPlace(chosen)
    end
    -- Opens on the place named `key` ("World PvP", "Warsong Gulch").
    function page:Focus(key)
        self.place = { place = { key = key } }
        self:Refresh()
    end
    return page
end

D.Register("pvp", { label = "PvP", build = build })
