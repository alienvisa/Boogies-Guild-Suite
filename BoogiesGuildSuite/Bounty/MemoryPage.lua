local _, board = ...
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Memory page
--
-- The character's own world PvP record (PvP.lua). Left: every enemy player met in a fight, with
-- how often each side won, filtered to all, those who killed the player, or those the player
-- killed. Right: the player's totals, nemesis and latest fights; or, for one enemy, the record
-- against them, their bounties, and a button to post one.
----------------------------------------------------------------------
local LATELY = 4
local function foeLine(f)
    local bits = {}
    if f.level then bits[#bits + 1] = "Level " .. f.level end
    if f.race then bits[#bits + 1] = f.race end
    if f.class then bits[#bits + 1] = f.class end
    return table.concat(bits, " ")
end

local function build(left, right)
    local page = { filter = "all" }
    local heading = T.Text(left, 22, T.RED, true)
    heading:SetPoint("TOPLEFT", T.HEADING_X, -14)
    heading:SetText("Memory")
    local filters = T.Filters(left, { { "all", "All" }, { "killers", "Killed me" }, { "victims", "I killed" } }, function(key)
        page.filter = key
        page:Refresh()
    end)
    filters:SetPoint("TOPLEFT", 16, -48)
    for _, col in ipairs({ { "YOU", -58 }, { "THEM", -18 } }) do
        local fs = T.Text(left, 9, T.FADED)
        fs:SetPoint("TOPRIGHT", col[2] - 14, -80)
        fs:SetJustifyH("RIGHT")
        fs:SetText(col[1])
    end
    local nameHead = T.Text(left, 9, T.FADED)
    nameHead:SetPoint("TOPLEFT", 58, -80)
    nameHead:SetText("WORLD PVP FOES")
    local rule = T.Rule(left, T.FADED, 0.5)
    rule:SetPoint("TOPLEFT", 12, -94)
    rule:SetPoint("TOPRIGHT", -12, -94)

    local list = T.List(left, 42, function(r)
        r.portrait = T.Portrait(r, 32)
        r.portrait:SetPoint("LEFT", 8, 0)
        r.name = T.Text(r, 13, T.INK)
        r.name:SetPoint("TOPLEFT", 50, -6)
        r.name:SetPoint("RIGHT", -80, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 50, -23)
        r.sub:SetPoint("RIGHT", -80, 0)
        r.k = T.Text(r, 14, T.BLUE, true)
        r.k:SetPoint("RIGHT", -48, 0)
        r.k:SetJustifyH("RIGHT")
        r.d = T.Text(r, 14, T.RED, true)
        r.d:SetPoint("RIGHT", -10, 0)
        r.d:SetJustifyH("RIGHT")
    end, function(r, f)
        r.portrait:Set(f.class, false, nil, f.name)
        r.name:SetText(f.name)
        local where = f.zone and (f.zone .. "  ·  ") or ""
        r.sub:SetText(where .. T.Ago(f.at))
        r.k:SetText(f.k)
        r.d:SetText(f.d)
    end, function(f) return f.key end, function(f) page:ShowFoe(f) end)
    list.scroll:SetPoint("TOPLEFT", 6, -98)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)

    ------------------------------------------------------------------
    -- The right: the player's record, or one foe's
    ------------------------------------------------------------------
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
    sub:SetPoint("RIGHT", -16, 0)
    local stats = T.Stats(card, 4, 370)
    stats:SetPoint("TOPLEFT", 18, -88)
    local foesHead = T.Section(card, "Highlights")
    foesHead:SetPoint("TOPLEFT", 18, -150)
    local nemesis = T.Field(card, "Nemesis", 100, 360)
    nemesis:SetPoint("TOPLEFT", 18, -168)
    local victim = T.Field(card, "Favourite prey", 100, 360)
    victim:SetPoint("TOPLEFT", 18, -186)
    local bounty = T.Field(card, "Bounties", 100, 360)
    bounty:SetPoint("TOPLEFT", 18, -168)
    local lately = T.Section(card, "Lately")
    lately:SetPoint("TOPLEFT", 18, -212)
    local lines = {}
    for i = 1, LATELY do
        local line = CreateFrame("Frame", nil, card)
        line:SetSize(370, 26)
        line:SetPoint("TOPLEFT", 18, -230 - (i - 1) * 27)
        line.icon = T.Portrait(line, 22)
        line.icon:SetPoint("LEFT", 0, 0)
        line.what = T.Text(line, 12, T.INK)
        line.what:SetPoint("TOPLEFT", 28, -1)
        line.what:SetPoint("RIGHT", 0, 0)
        line.where = T.Text(line, 10, T.FADED)
        line.where:SetPoint("TOPLEFT", 28, -15)
        lines[i] = line
    end
    local nothing = T.Para(card, 11, T.FADED, 360)
    nothing:SetPoint("TOPLEFT", 18, -232)
    local source = T.Para(card, 9, T.FADED, 300)
    source:SetPoint("BOTTOMLEFT", 18, 16)
    local back = T.Button(card, "Your record", 110, function()
        page.foe = nil
        list:Select(nil)
        page:ShowFoe(nil)
    end)
    back:SetPoint("BOTTOMRIGHT", -16, 12)
    local postOn = T.Button(card, "Post a bounty", 120, function()
        local f = page.foe
        if f then
            board.Window.Show("bounties", { compose = { name = f.name, class = f.class,
                faction = f.faction or (UnitFactionGroup("player") == "Alliance" and "Horde" or "Alliance") } })
        end
    end)
    postOn:SetPoint("RIGHT", back, "LEFT", -8, 0)

    local function fill(entries, foes)
        local shown = 0
        for i, line in ipairs(lines) do
            local e = entries[i]
            line:SetShown(e ~= nil)
            if e then
                shown = shown + 1
                local f = foes[e.foe] or { name = e.foe }
                line.icon:Set(f.class, e.kind == "kill", nil, f.name)
                line.what:SetText(e.kind == "kill" and ("You killed " .. f.name) or T.Color(T.RED, "Killed by ") .. f.name)
                line.where:SetText((e.zone or "Somewhere") .. "  ·  " .. T.Ago(e.at))
            end
        end
        return shown
    end

    function page:ShowFoe(f)
        self.foe = f
        local m = board.PvP.Memory()
        source:SetText(board.PvP.CombatLogLive() and "Kills are your killing blows, read from the combat log."
            or "Kills are honorable kills in world PvP; deaths, enemy players who had you targeted.")
        if not f then
            portrait:Set(select(2, UnitClass("player")), false, nil, board.Owner())
            kicker:SetText("YOUR RECORD")
            name:SetText(board.Owner() or "")
            sub:SetText("World PvP, on this character")
            stats[1]:Set(m.k, "Kills", nil, T.BLUE)
            stats[2]:Set(m.d, "Deaths", nil, T.RED)
            stats[3]:Set(m.d > 0 and string.format("%.1f", m.k / m.d) or tostring(m.k), "Per death")
            stats[4]:Set(m.best, "Best streak", m.streak > 0 and (m.streak .. " now") or nil)
            local top, prey
            for _, foe in pairs(m.foes) do
                if foe.d > 0 and (not top or foe.d > top.d) then top = foe end
                if foe.k > 0 and (not prey or foe.k > prey.k) then prey = foe end
            end
            nemesis:Set(top and (top.name .. T.Color(T.FADED, "  killed you " .. top.d .. "×")) or "Nobody yet")
            victim:Set(prey and (prey.name .. T.Color(T.FADED, "  killed " .. prey.k .. "×")) or "Nobody yet")
            nemesis:Show()
            victim:Show()
            bounty:Hide()
            source:Show()
            postOn:Hide()
            back:Hide()
            local shown = fill(m.log, m.foes)
            nothing:SetText("No fights yet. Kills and deaths against the other faction in the open world are kept here.")
            nothing:SetShown(shown == 0)
            return
        end
        portrait:Set(f.class, false, nil, f.name)
        local hunted = board.Hunt.On(f.key)
        kicker:SetText(f.d > f.k and "NEMESIS" or f.k > 0 and "PREY" or "FOE")
        name:SetText(f.name)
        sub:SetText(foeLine(f))
        stats[1]:Set(f.k, "You killed", nil, T.BLUE)
        stats[2]:Set(f.d, "Killed you", nil, T.RED)
        stats[3]:Set(f.at and T.Ago(f.at):gsub(" ago", "") or "—", "Last met", f.zone)
        stats[4]:Set(#hunted, "Bounties", "open on them")
        nemesis:Hide()
        victim:Hide()
        local total = 0
        for _, b in ipairs(hunted) do total = total + board.Hunt.Total(b) end
        bounty:Set(#hunted > 0 and (T.Coins(total) .. T.Color(T.FADED, "  from " .. hunted[1].author .. (#hunted > 1 and (" and " .. (#hunted - 1) .. " more") or "")))
            or "None open. Post one to put a price on them.")
        bounty:Show()
        source:Hide()
        local entries = {}
        for _, e in ipairs(m.log) do
            if e.foe == f.key then entries[#entries + 1] = e end
        end
        local shown = fill(entries, m.foes)
        nothing:SetText("No fights with them are kept.")
        nothing:SetShown(shown == 0)
        postOn:Show()
        back:Show()
    end

    function page:Refresh()
        filters:Select(self.filter)
        local m = board.PvP.Memory()
        local items = {}
        for key, f in pairs(m.foes) do
            f.key = key
            if self.filter == "all" or (self.filter == "killers" and f.d > 0) or (self.filter == "victims" and f.k > 0) then
                items[#items + 1] = f
            end
        end
        table.sort(items, function(a, b)
            local sa, sb = a.k + a.d, b.k + b.d
            if self.filter == "killers" then sa, sb = a.d, b.d elseif self.filter == "victims" then sa, sb = a.k, b.k end
            if sa ~= sb then return sa > sb end
            return (a.at or 0) > (b.at or 0)
        end)
        list:SetItems(items, self.filter == "killers" and "Nobody has killed you in world PvP."
            or self.filter == "victims" and "You have not killed anyone in world PvP yet." or "No world PvP fights yet.")
        local chosen = self.foe and list:Select(self.foe.key)
        self:ShowFoe(chosen)
    end
    function page:Focus(key)
        self.foe = { key = board.Norm(key) }
        self:Refresh()
    end
    return page
end

board.Window.Register("memory", { label = "Memory", build = build })
