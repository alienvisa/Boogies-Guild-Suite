local _, board = ...
local T, P, D = board.Theme, board.Progress, board.Dungeons
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Dungeons and Raids pages
--
-- Left: the dungeons (or the raids) in level order, with how many guildmates cleared each and how
-- often its end boss died, this week or all time. Right: the chosen one, and who cleared it, most
-- kills first; choosing a name opens them on the leaderboard.
----------------------------------------------------------------------
local function build(raid)
    return function(left, right)
        local page = { week = false }
        local members = {}
        local heading = T.Text(left, 22, T.RED, true)
        heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
        heading:SetText(raid and "Raids" or "Dungeons")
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
        nameHead:SetText(raid and "RAID" or "DUNGEON")
        local byHead = T.Text(left, 9, T.FADED)
        byHead:SetPoint("TOP", left, "TOPLEFT", 252, -80)
        byHead:SetJustifyH("CENTER")
        byHead:SetText("CLEARED BY")
        local killHead = T.Text(left, 9, T.FADED)
        killHead:SetPoint("TOPRIGHT", -36, -80)
        killHead:SetText("KILLS")
        local rule = T.Rule(left, T.FADED, 0.5)
        rule:SetPoint("TOPLEFT", 12, -94)
        rule:SetPoint("TOPRIGHT", -12, -94)

        local list = T.List(left, 36, function(r)
            r.badge = D.Badge(r, 28)
            r.badge:SetPoint("LEFT", 8, 0)
            r.name = T.Text(r, 12, T.INK)
            r.name:SetPoint("TOPLEFT", 46, -4)
            r.name:SetWidth(180)
            r.boss = T.Text(r, 10, T.FADED)
            r.boss:SetPoint("TOPLEFT", 46, -19)
            r.boss:SetWidth(180)
            r.by = T.Text(r, 12, T.INK)
            r.by:SetPoint("CENTER", r, "LEFT", 246, 0)
            r.by:SetJustifyH("CENTER")
            r.kills = T.Text(r, 12, T.INK)
            r.kills:SetPoint("RIGHT", -8, 0)
            r.kills:SetJustifyH("RIGHT")
        end, function(r, row)
            r.badge:Set(row.entry)
            r.name:SetText(row.entry.name)
            r.boss:SetText(raid and D.Bosses(row.entry) or (D.Level(row.entry) .. "  ·  " .. D.Bosses(row.entry)))
            local c = #row.ranking > 0 and T.INK or T.FADED
            r.name:SetTextColor(c[1], c[2], c[3])
            r.by:SetText(#row.ranking > 0 and #row.ranking or "—")
            r.kills:SetText(row.total > 0 and row.total or "")
        end, function(row) return row.entry.key end, function(row) page:ShowEntry(row) end)
        list.scroll:SetPoint("TOPLEFT", 6, -98)
        list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)

        ------------------------------------------------------------------
        -- One dungeon or raid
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
        local section = T.Section(card, "Who cleared it")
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
            r.kills = T.Text(r, 12, T.INK)
            r.kills:SetPoint("RIGHT", -8, 0)
            r.kills:SetJustifyH("RIGHT")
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
            r.kills:SetText(row.kills == 1 and "1 kill" or (row.kills .. " kills"))
        end, function(row) return row.name end, function(row) D.Show("progress", row.name) end)
        ranking.scroll:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -166)
        ranking.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -30, 10)

        function page:ShowEntry(row)
            self.entry = row
            none:SetShown(row == nil)
            card:SetShown(row ~= nil)
            if not row then return end
            local e = row.entry
            badge:Set(e)
            kicker:SetText(D.Kind(e):upper())
            name:SetText(e.name)
            sub:SetText((#e.bosses > 1 and "End bosses: " or "End boss: ") .. D.Bosses(e))
            local when = self.week and "this week" or "all time"
            stats[1]:Set(row.total, "Kills", when)
            stats[2]:Set(#row.ranking .. "/" .. self.sharing, "Cleared by", "guildmates sharing")
            local top = row.ranking[1]
            stats[3]:Set(top and top.kills or "—", "Most kills", top and top.name or "nobody yet")
            ranking:SetItems(row.ranking, self.week and ("Nobody cleared " .. e.name .. " this week.")
                or ("Nobody in the guild has cleared " .. e.name .. " yet."))
        end

        function page:Refresh()
            filters:Select(self.week and "week" or "all")
            resets:SetText(self.week and ("resets " .. T.In(P.ResetsIn())) or "")
            members = D.Roster()
            self.sharing = P.Totals(false).members
            local rows = {}
            for _, entry in ipairs(P.Instances(raid)) do
                local r, total = P.Ranking(entry, self.week)
                rows[#rows + 1] = { entry = entry, ranking = r, total = total }
            end
            hint:SetText(P.Supported() and ("The game lists no " .. (raid and "raids." or "dungeons.")) or D.EmptyText())
            list:SetItems(rows, P.Supported() and ("The game lists no " .. (raid and "raids." or "dungeons.")) or D.EmptyText())
            local chosen = self.entry and list:Select(self.entry.entry.key)
            if not chosen and rows[1] then chosen = list:Select(rows[1].entry.key) end
            self:ShowEntry(chosen)
        end
        function page:Focus(key)
            self.entry = { entry = { key = key } }
            self:Refresh()
        end
        return page
    end
end

D.Register("dungeons", { label = "Dungeons", build = build(false) })
D.Register("raids", { label = "Raids", build = build(true) })
