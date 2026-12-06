local _, board = ...
local T, P, D = board.Theme, board.Progress, board.Dungeons
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Dungeons & Raids leaderboard
--
-- Left: guildmates ranked by the dungeons they cleared (killed the end boss of), then the raids,
-- then end boss kills, this week or all time. Right: the chosen member's record, and every dungeon
-- and raid with how often they cleared it; choosing one opens it on its own page.
----------------------------------------------------------------------
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"

local function build(left, right)
    local page = { week = false }
    local members = {}
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Leaderboard")
    local filters = T.Filters(left, { { "all", "All time" }, { "week", "This week" } }, function(key)
        page.week = key == "week"
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    local resets = T.Text(left, 10, T.FADED)
    resets:SetPoint("TOPRIGHT", -16, -52)
    resets:SetJustifyH("RIGHT")

    -- Column centres, clear of the names on the left and the deaths on the right.
    local CENTRES = { 184, 234, 270 }
    local COLS = { { "#", 20 }, { "Dungeons", CENTRES[1] }, { "Raids", CENTRES[2] }, { "Kills", CENTRES[3] } }
    for _, col in ipairs(COLS) do
        local fs = T.Text(left, 9, T.FADED)
        fs:SetPoint("TOP", left, "TOPLEFT", col[2] + 6, -80)
        fs:SetJustifyH("CENTER")
        fs:SetText(col[1]:upper())
    end
    local nameHead = T.Text(left, 9, T.FADED)
    nameHead:SetPoint("TOPLEFT", 74, -80)
    nameHead:SetText("NAME")
    local deathHead = T.Text(left, 9, T.FADED)
    deathHead:SetPoint("TOPRIGHT", -36, -80)
    deathHead:SetText("DEATHS")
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
        r.name:SetWidth(100)
        r.cleared = T.Text(r, 12, T.INK)
        r.raids = T.Text(r, 12, T.INK)
        r.kills = T.Text(r, 12, T.INK)
        for i, fs in ipairs({ r.cleared, r.raids, r.kills }) do
            fs:SetPoint("CENTER", r, "LEFT", CENTRES[i], 0)
            fs:SetJustifyH("CENTER")
        end
        r.deaths = T.Text(r, 12, T.INK)
        r.deaths:SetPoint("RIGHT", -8, 0)
        r.deaths:SetJustifyH("RIGHT")
    end, function(r, row)
        local medal = T.MEDALS[row.rank]
        r.medal:SetShown(medal ~= nil)
        r.ring:SetShown(medal ~= nil)
        if medal then r.medal:SetVertexColor(medal[1], medal[2], medal[3]) end
        r.rank:SetText(row.rank)
        local m = members[row.name]
        r.portrait:Set(m and (m.classFile or m.class), false, nil, row.name)
        r.name:SetText(row.name)
        r.cleared:SetText(row.cleared .. "/" .. page.dungeons)
        r.raids:SetText(row.raids .. "/" .. page.raidCount)
        r.kills:SetText(row.kills + row.raidKills)
        r.deaths:SetText(row.deaths)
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
    local section = T.Section(card, "Dungeons and raids")
    section:SetPoint("TOPLEFT", 18, -152)

    -- Every dungeon and raid, with how often the member cleared it.
    local done = T.List(card, 24, function(r)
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
        local k = page.member and page.member.done[entry.key] or 0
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
        -- Each box is a quarter of the card: short lines only.
        stats[1]:Set(row.cleared .. "/" .. self.dungeons, "Dungeons", "cleared")
        stats[2]:Set(row.raids .. "/" .. self.raidCount, "Raids", "cleared")
        stats[3]:Set(row.kills + row.raidKills, "End bosses", row.entered .. " entered")
        stats[4]:Set(row.deaths, "Deaths", when)
        done:SetItems(P.Catalog(), "The game lists no dungeons.")
    end

    function page:Refresh()
        filters:Select(self.week and "week" or "all")
        resets:SetText(self.week and ("resets " .. T.In(P.ResetsIn())) or "")
        members = D.Roster()
        self.dungeons, self.raidCount = #P.Instances(false), #P.Instances(true)
        local rows = P.Standings(self.week)
        hint:SetText(D.EmptyText())
        list:SetItems(rows, self.week and "Nobody has cleared a dungeon this week yet." or D.EmptyText())
        local chosen = self.member and list:Select(self.member.name)
        if not chosen and rows[1] then chosen = list:Select(rows[1].name) end
        self:ShowMember(chosen)
    end
    function page:Focus(who)
        self.member = { name = who }
        self:Refresh()
    end
    return page
end

D.Register("progress", { label = "Leaderboard", build = build })
