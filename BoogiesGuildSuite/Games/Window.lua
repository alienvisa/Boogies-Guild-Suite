local _, board = ...
local T, G = board.Theme, board.Games
local C = board.Crafting.Board
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Games board
--
-- Games to play with guildmates (Games/Games.lua), on a board like the others: the games and the
-- player's matches on the left; on the right, the chosen game, with the guildmates online to
-- challenge and the game's leaderboard, or the chosen match: the game itself, whose move it is,
-- and the buttons that answer
-- a challenge, take one back, give up or play again. It takes over the guild window from its own
-- tab (GuildWindow.lua), and opens on a match from its banner or chat link.
----------------------------------------------------------------------
local W = board.NewBoard({ name = "the Games board", order = { "games" },
    host = "ShowGamesHost", unhost = "HideGamesHost" })
board.GamesBoard = W

local STATES = {
    invited = { "Challenge", T.AMBER }, live = { "Playing", T.BLUE }, over = { "Finished", T.GREEN },
    declined = { "Declined", T.FADED }, cancelled = { "Taken back", T.FADED }, expired = { "Ran out", T.FADED },
}
local GAMES_SHOWN = 4

-- What a match row and the table say of where it stands, and whether it waits on the player.
local function standing(o)
    local def, me = G.Def(o.g), board.Owner()
    local them = G.NameOf(G.Opponent(o))
    if o.st == "invited" then
        if o.by == me then
            if not G.Online(G.Opponent(o)) then return "Waiting: " .. them .. " is offline", false end
            return "Waiting for " .. them .. " to accept", false
        end
        return them .. " challenges you", true
    elseif o.st == "live" then
        if G.MyTurn(o) then return "Your move", true end
        return them .. "'s move" .. (G.Online(G.Opponent(o)) and "" or " (offline)"), false
    elseif o.st == "over" then
        local side = G.Side(o)
        local gave = o.how == "resign"
        if o.r == "draw" then return "A draw", false end
        if o.r == side then return gave and (them .. " resigned: you win") or "You won", false end
        return gave and "You resigned" or (them .. " won"), false
    elseif o.st == "declined" then
        return (o.by == me and them .. " declined" or "You declined"), false
    elseif o.st == "cancelled" then
        return (o.by == me and "You took it back" or them .. " took it back"), false
    end
    return "No answer in time", false
end
W.Standing = standing

local function build(left, right)
    local page = {}
    local games, list, none, card, table_, buttons

    ------------------------------------------------------------------
    -- The games, and the player's matches
    ------------------------------------------------------------------
    local _, count = C.Heading(left, "Games")
    local playHead = T.Section(left, "Play")
    playHead:SetPoint("TOPLEFT", 18, -50)
    games = T.List(left, 40, function(r)
        r.icon = C.Icon(r, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 44, -6)
        r.name:SetPoint("RIGHT", -8, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 44, -22)
        r.sub:SetPoint("RIGHT", -8, 0)
    end, function(r, def)
        r.icon:Set(def.icon)
        r.name:SetText(def.name)
        local best = def.players == 1 and G.Best(def.key)
        local w, l, d = G.Record(def.key)
        r.sub:SetText(def.players == 1 and ("Solo" .. (best and ("  ·  best " .. best) or ""))
            or ("Two players" .. (w + l + d > 0 and string.format("  ·  you %d-%d-%d", w, l, d) or "")))
    end, function(def) return "g:" .. def.key end, function(def)
        page.list.selected = nil
        page.list:Paint()
        page:ShowGame(def)
    end)
    games.scroll:SetPoint("TOPLEFT", 6, -64)
    games.scroll:SetPoint("RIGHT", -28, 0)
    page.games = games

    local matchHead = T.Section(left, "Your matches")
    list = T.List(left, 40, function(r)
        r.icon = C.Icon(r, 28)
        r.icon:SetPoint("LEFT", 8, 0)
        r.right = T.Text(r, 11, T.INK)
        r.right:SetPoint("RIGHT", -8, 0)
        r.right:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("TOPLEFT", 44, -6)
        r.name:SetPoint("RIGHT", -90, 0)
        r.sub = T.Text(r, 10, T.FADED)
        r.sub:SetPoint("TOPLEFT", 44, -22)
        r.sub:SetPoint("RIGHT", -90, 0)
    end, function(r, o)
        local def = G.Def(o.g)
        r.icon:Set(def and def.icon or 134400)
        r.name:SetText((def and def.name or o.g) .. T.Color(T.FADED, "  vs ") .. C.Name(G.Opponent(o), page.roster))
        local text, mine = standing(o)
        r.sub:SetText(text)
        r.sub:SetTextColor((mine and C.AMBER or T.FADED)[1], (mine and C.AMBER or T.FADED)[2], (mine and C.AMBER or T.FADED)[3])
        local label, color = STATES[o.st][1], STATES[o.st][2]
        r.right:SetText(T.Color(color, label))
    end, function(o) return "m:" .. o.id end, function(o)
        page.games.selected = nil
        page.games:Paint()
        page:ShowMatch(o)
    end)
    list.scroll:SetPoint("TOPLEFT", matchHead, "BOTTOMLEFT", -12, -6)
    list.scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    page.list = list
    -- The games take as many rows as there are, up to GAMES_SHOWN, and the matches the rest.
    local function placeLists()
        local rows = math.min(#G.List(), GAMES_SHOWN)
        games.scroll:SetHeight(math.max(40, rows * 40))
        matchHead:ClearAllPoints()
        matchHead:SetPoint("TOPLEFT", 18, -64 - rows * 40 - 12)
    end

    ------------------------------------------------------------------
    -- One game: who to play
    ------------------------------------------------------------------
    none = C.Hint(right, "Pick a game to challenge a guildmate, or a match to play your move.")
    card = CreateFrame("Frame", nil, right)
    card:SetAllPoints()
    local icon = C.Icon(card, 48)
    icon:SetPoint("TOPLEFT", 18, -16)
    local kicker = T.Text(card, 13, T.RED, true)
    kicker:SetPoint("TOPLEFT", 78, -14)
    local title = T.Text(card, 20, T.INK, true)
    title:SetPoint("TOPLEFT", 78, -31)
    title:SetPoint("RIGHT", -16, 0)
    local about = T.Para(card, 12, T.INK, 380)
    about:SetPoint("TOPLEFT", 18, -84)
    local whoHead = T.Section(card, "Challenge a guildmate")
    whoHead:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -18)
    local function players()
        local out = {}
        for _, p in ipairs(G.Players()) do
            out[#out + 1] = { p.key, G.NameOf(p.key) .. (p.online and "" or T.Color(T.FADED, " (offline)")) }
        end
        return out
    end
    local who = C.Menu(card, 200, players, function() return page.opponent end, function(key) page.opponent = key end)
    who:SetPoint("TOPLEFT", whoHead, "BOTTOMLEFT", 0, -10)
    local challenge = T.Button(card, "Challenge", 110, function()
        if not (page.def and page.opponent) then return end
        local o, why = G.Challenge(page.def.key, page.opponent)
        if o then
            page:ShowMatch(o)
        elseif why then
            G.Say(nil, why)
        end
    end)
    challenge:SetPoint("LEFT", who, "RIGHT", 10, 0)
    local nobody = T.Para(card, 11, T.FADED, 380)
    nobody:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -10)

    -- The game's leaderboard: every guildmate's wins, losses and draws, sorted by a column.
    local boardHead = T.Section(card, "Leaderboard")
    boardHead:SetPoint("TOPLEFT", nobody, "BOTTOMLEFT", 0, -22)
    local COLUMNS = { { "w", "Wins", -150 }, { "l", "Losses", -88 }, { "d", "Draws", -26 } }
    local heads = {}
    local ranks
    local function column(parent, x, size, color)
        local fs = T.Text(parent, size, color)
        fs:SetPoint("RIGHT", parent, "RIGHT", x, 0)
        fs:SetWidth(56)
        fs:SetJustifyH("RIGHT")
        return fs
    end
    local headRow = CreateFrame("Frame", nil, card)
    headRow:SetHeight(18)
    headRow:SetPoint("TOPLEFT", boardHead, "BOTTOMLEFT", -12, -8)
    headRow:SetPoint("RIGHT", card, "RIGHT", -40, 0)
    local playerHead = T.Text(headRow, 10, T.FADED)
    playerHead:SetPoint("LEFT", 38, 0)
    playerHead:SetText("PLAYER")
    for _, c in ipairs(COLUMNS) do
        local b = CreateFrame("Button", nil, headRow)
        b:SetSize(60, 18)
        b:SetPoint("RIGHT", headRow, "RIGHT", c[3] + 2, 0)
        b.text = T.Text(b, 10, T.FADED)
        b.text:SetAllPoints()
        b.text:SetJustifyH("RIGHT")
        b.text:SetText(c[2]:upper())
        b:SetScript("OnClick", function()
            page.sortBy = c[1]
            page:PaintRanks()
        end)
        heads[c[1]] = b
    end
    page.heads = heads
    ranks = T.List(card, 22, function(r)
        r.rank = T.Text(r, 11, T.FADED)
        r.rank:SetPoint("LEFT", 10, 0)
        r.rank:SetWidth(22)
        r.rank:SetJustifyH("RIGHT")
        r.name = T.Text(r, 12, T.INK)
        r.name:SetPoint("LEFT", 38, 0)
        r.name:SetPoint("RIGHT", -220, 0)
        r.cols = {}
        for _, c in ipairs(COLUMNS) do r.cols[c[1]] = column(r, c[3], 12, T.INK) end
        r.mine = T.Fill(r, "BACKGROUND", 0, C.AMBER, 0.14)
        r.mine:SetAllPoints()
    end, function(r, rec)
        r.rank:SetText(rec.rank .. ".")
        r.name:SetText(C.Name(rec.key, page.roster))
        for _, c in ipairs(COLUMNS) do
            r.cols[c[1]]:SetText(tostring(rec[c[1]]))
            local on = c[1] == (page.sortBy or "w")
            local color = on and T.INK or T.FADED
            r.cols[c[1]]:SetTextColor(color[1], color[2], color[3])
        end
        r.mine:SetShown(rec.key == board.Owner())
    end, function(rec) return "r:" .. rec.key end)
    ranks.scroll:SetPoint("TOPLEFT", headRow, "BOTTOMLEFT", 0, -2)
    ranks.scroll:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -40, 14)
    page.ranks = ranks

    -- Sorted by the chosen column, most first; then by fewer losses, more wins, and name.
    function page:PaintRanks()
        local by = self.sortBy or "w"
        local recs = self.def and G.Records(self.def.key) or {}
        table.sort(recs, function(x, y)
            if x[by] ~= y[by] then return x[by] > y[by] end
            if x.l ~= y.l then return x.l < y.l end
            if x.w ~= y.w then return x.w > y.w end
            return x.key < y.key
        end)
        for i, rec in ipairs(recs) do rec.rank = i end
        for key, b in pairs(heads) do
            local color = key == by and T.RED or T.FADED
            b.text:SetTextColor(color[1], color[2], color[3])
        end
        ranks:SetItems(recs, "No games finished yet.")
    end

    function page:ShowGame(def)
        self.def, self.match = def, nil
        G.watching = nil
        none:Hide()
        table_:Hide()
        card:Show()
        icon:Set(def.icon)
        kicker:SetText(def.players == 1 and "SOLO" or "TWO PLAYERS")
        title:SetText(def.name)
        about:SetText(def.about or "")
        local list = G.Players()
        local still = false
        for _, p in ipairs(list) do if p.key == self.opponent then still = true end end
        if not still then self.opponent = list[1] and list[1].key end
        who:Update()
        who:SetShown(#list > 0)
        challenge:SetShown(#list > 0)
        nobody:SetText(#list > 0
            and "A guildmate who is offline gets the challenge when they log in, from whoever is online then, and you get their answer the same way."
            or "No guildmate plays yet. Guildmates show here once they log in with Boogie's Guild Suite.")
        self:PaintRanks()
    end

    ------------------------------------------------------------------
    -- One match: the game itself
    ------------------------------------------------------------------
    table_ = CreateFrame("Frame", nil, right)
    table_:SetAllPoints()
    local mIcon = C.Icon(table_, 48)
    mIcon:SetPoint("TOPLEFT", 18, -16)
    local mKicker = T.Text(table_, 13, T.RED, true)
    mKicker:SetPoint("TOPLEFT", 78, -14)
    local mTitle = T.Text(table_, 20, T.INK, true)
    mTitle:SetPoint("TOPLEFT", 78, -31)
    mTitle:SetPoint("RIGHT", -16, 0)
    local mSub = T.Text(table_, 11, T.FADED)
    mSub:SetPoint("TOPLEFT", 78, -56)
    mSub:SetPoint("RIGHT", -16, 0)
    local banner = T.Fill(table_, "BACKGROUND", 1, C.AMBER, 0.16)
    banner:SetPoint("TOPLEFT", 12, -78)
    banner:SetPoint("TOPRIGHT", -12, -78)
    banner:SetHeight(28)
    local line = T.Text(table_, 13, T.INK)
    line:SetPoint("LEFT", banner, "LEFT", 10, 0)
    line:SetPoint("RIGHT", banner, "RIGHT", -10, 0)
    local area = CreateFrame("Frame", nil, table_)
    area:SetPoint("TOPLEFT", 12, -112)
    area:SetPoint("BOTTOMRIGHT", -12, 44)
    local views = {}
    page.views = views

    local add, flow
    add, flow, buttons = C.ButtonRow(table_)
    local function act(fn)
        return function()
            if page.match then fn(page.match.id) end
            page:Refresh()
        end
    end
    local accept = add("Accept", 84, act(G.Accept))
    local decline = add("Decline", 84, act(G.Decline))
    local cancel = add("Take back", 96, act(G.Cancel))
    local resign = add("Resign", 84, function()
        page.confirming = page.match and page.match.id
        page:Refresh()
    end)
    local yes = add("Yes, resign", 100, function()
        page.confirming = nil
        if page.match then G.Resign(page.match.id) end
        page:Refresh()
    end)
    local keep = add("Keep playing", 104, function()
        page.confirming = nil
        page:Refresh()
    end)
    local again = add("Play again", 96, function()
        local o = page.match and G.Rematch(page.match.id)
        if o then page:ShowMatch(o) else page:Refresh() end
    end)

    function page:ShowMatch(o)
        o = o and G.Get(o.id)
        if not o then
            self.match = nil
            G.watching = nil
            card:Hide()
            table_:Hide()
            none:Show()
            return
        end
        self.match, self.def = o, nil
        if self.confirming ~= o.id then self.confirming = nil end
        G.watching = o.id
        none:Hide()
        card:Hide()
        table_:Show()
        local def = G.Def(o.g)
        local side, me = G.Side(o), board.Owner()
        local them = G.Opponent(o)
        mIcon:Set(def and def.icon or 134400)
        mKicker:SetText(STATES[o.st][1]:upper())
        local c = STATES[o.st][2]
        mKicker:SetTextColor(c[1], c[2], c[3])
        mTitle:SetText(def and def.name or o.g)
        local marks = def and def.sides
        mSub:SetText("You" .. (marks and side and (" (" .. marks[side] .. ")") or "") .. " vs "
            .. C.Name(them, self.roster) .. (marks and side and (" (" .. marks[G.Other(side)] .. ")") or ""))
        local text, mine = standing(o)
        if self.confirming then text, mine = "Resign? " .. G.NameOf(them) .. " wins the match.", true end
        line:SetText(text)
        if mine then banner:SetColorTexture(C.AMBER[1], C.AMBER[2], C.AMBER[3], 0.16)
        else banner:SetColorTexture(T.INK[1], T.INK[2], T.INK[3], 0.05) end

        for key, v in pairs(views) do v.frame:SetShown(key == o.g) end
        local state = G.State(o)
        if def and def.view and state then
            local v = views[o.g]
            if not v then
                local holder = CreateFrame("Frame", nil, area)
                holder:SetAllPoints()
                v = def.view(holder)
                v.frame = holder
                views[o.g] = v
            end
            v.frame:Show()
            local myTurn = o.st == "live" and G.MyTurn(o) and not self.confirming
            v:Paint(o, state, side, myTurn, function(move)
                if G.Move(o.id, move) then page:Refresh() end
            end)
        end

        for _, b in ipairs(buttons) do b:Hide() end
        if self.confirming then
            yes:Show()
            keep:Show()
        elseif o.st == "invited" then
            accept:SetShown(o.by ~= me)
            decline:SetShown(o.by ~= me)
            cancel:SetShown(o.by == me)
        elseif o.st == "live" then
            resign:Show()
        else
            again:Show()
        end
        flow()
    end

    function page:Refresh()
        self.roster = board.Crafting.ProfDirectory.Roster()
        placeLists()
        games:SetItems(G.List(), "No games yet.")
        local matches = G.Matches()
        list:SetItems(matches, "No matches yet.")
        local waiting = 0
        for _, o in ipairs(matches) do if select(2, standing(o)) then waiting = waiting + 1 end end
        count:SetText(waiting > 0 and T.Color(C.AMBER, C.Count(waiting, "waits on you", "wait on you")) or "")
        if self.match then
            list.selected = "m:" .. self.match.id
            list:Paint()
            self:ShowMatch(self.match)
        elseif self.def then
            self:ShowGame(self.def)
        else
            card:Hide()
            table_:Hide()
            none:Show()
        end
    end
    -- arg: a match's id, or a game's key.
    function page:Focus(arg)
        local o = G.Get(arg)
        if o then
            games.selected = nil
            games:Paint()
            self:ShowMatch(o)
            list.selected = "m:" .. o.id
            list:Paint()
            return
        end
        local def = G.Def(arg)
        if def then
            list.selected = nil
            list:Paint()
            games.selected = "g:" .. def.key
            games:Paint()
            self:ShowGame(def)
        end
    end
    right:HookScript("OnHide", function() G.watching = nil end)
    page:Refresh()
    return page
end

W.Register("games", { label = "Games", build = build })
G.Listen(function() W:Refresh() end)

-- Opens the board, on a match (its id) or a game (its key) when given.
function board.ShowGame(arg) W.Open("games", arg) end
