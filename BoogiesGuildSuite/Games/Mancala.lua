local _, board = ...
local G = board.Games
----------------------------------------------------------------------
-- Boogie's Guild Suite - Mancala, on the Games board (Games/Games.lua)
--
-- The six-pit game of sowing seeds, as most play it (Kalah), played here with coins: copper, silver
-- and gold (the client's own), all worth one. Each side has six pits of four coins
-- and a store on its right. A move takes every seed from one of the mover's pits and sows them one
-- by one to the right, round the board, into the mover's store but never the other's. A last seed
-- that falls in the mover's own store earns another move. One that falls in an empty pit of the
-- mover's, across from seeds, takes them both to the store. When one side's pits are empty, each
-- side keeps what is left on its own side, and the fuller store wins.
--
--   pits  = 1 to 6 for side "a" (left to right as "a" sees them), 7 its store; 8 to 13 side "b"'s,
--           14 its store. Seeds go round from 1 up to 14 and back to 1.
--   move  = the mover's pit, 1 to 6, counted from their left
--   state = { p = { [pit] = seeds }, turn = "a" | "b", n = moves made,
--             last = { side, from, to = where the last seed fell, took = seeds captured, again },
--             result = "a" | "b" | "draw" }
----------------------------------------------------------------------
local Mancala = {}
local PATH = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\Mancala\\"
local SEEDS = 4
local STORE = { a = 7, b = 14 }

local function other(side) return side == "a" and "b" or "a" end
local function pitOf(side, n) return side == "a" and n or n + 7 end
local function sideOfPit(i)
    if i >= 1 and i <= 6 then return "a" elseif i >= 8 and i <= 13 then return "b" end
end
local function across(i) return 14 - i end
Mancala.Pit, Mancala.Store = pitOf, STORE

function Mancala.New()
    local p = {}
    for i = 1, 14 do p[i] = (i == 7 or i == 14) and 0 or SEEDS end
    return { p = p, turn = "a", n = 0 }
end

local function empty(st, side)
    for n = 1, 6 do if st.p[pitOf(side, n)] > 0 then return false end end
    return true
end

-- Sows from the mover's pit `move` (1 to 6) when it holds seeds.
local function play(st, move, side)
    if st.result or side ~= st.turn or type(move) ~= "number" or move % 1 ~= 0 or move < 1 or move > 6 then return false end
    local p = st.p
    local from = pitOf(side, move)
    local seeds = p[from]
    if seeds == 0 then return false end
    p[from] = 0
    local i, skip = from, STORE[other(side)]
    while seeds > 0 do
        i = i % 14 + 1
        if i ~= skip then
            p[i] = p[i] + 1
            seeds = seeds - 1
        end
    end
    local last = { side = side, from = from, to = i }
    if sideOfPit(i) == side and p[i] == 1 and p[across(i)] > 0 then
        last.took = p[across(i)] + 1
        last.across = across(i)
        p[STORE[side]] = p[STORE[side]] + last.took
        p[i], p[across(i)] = 0, 0
    end
    st.n = st.n + 1
    st.last = last
    if empty(st, "a") or empty(st, "b") then
        -- What is left goes to the store of the side it is on.
        for _, s in ipairs({ "a", "b" }) do
            for n = 1, 6 do
                local pit = pitOf(s, n)
                p[STORE[s]] = p[STORE[s]] + p[pit]
                p[pit] = 0
            end
        end
        local a, b = p[STORE.a], p[STORE.b]
        st.result = a > b and "a" or b > a and "b" or "draw"
    elseif i == STORE[side] then
        last.again = true
    else
        st.turn = other(side)
    end
    return true
end
Mancala.Play = play

----------------------------------------------------------------------
-- The board
----------------------------------------------------------------------
local PIT, STEP, STORE_W, STORE_H, SEED = 50, 58, 52, 114, 17
local WIDTH, HEIGHT = 500, 176
-- Mostly copper, some silver, a little gold.
local COINS = { "Copper", "Silver", "Copper", "Gold", "Copper", "Silver", "Copper" }
local GOLDEN = 2.39996

local function view(parent)
    local T = board.Theme
    local v = { at = {} }
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(WIDTH, HEIGHT + 60)
    frame:SetPoint("TOP", 0, -4)
    local wood = CreateFrame("Frame", nil, frame)
    wood:SetSize(WIDTH, HEIGHT)
    wood:SetPoint("TOP", 0, -22)
    -- Dark wood bound in gold.
    local rim = T.Fill(wood, "BACKGROUND", 0, { 0.16, 0.09, 0.04 }, 1)
    rim:SetAllPoints()
    local trim = T.Fill(wood, "BACKGROUND", 1, { 0.78, 0.60, 0.20 }, 1)
    trim:SetPoint("TOPLEFT", 3, -3)
    trim:SetPoint("BOTTOMRIGHT", -3, 3)
    local grain = T.Fill(wood, "BACKGROUND", 2, { 0.46, 0.27, 0.13 }, 1)
    grain:SetPoint("TOPLEFT", 5, -5)
    grain:SetPoint("BOTTOMRIGHT", -5, 5)
    local sheen = wood:CreateTexture(nil, "BACKGROUND", nil, 3)
    sheen:SetPoint("TOPLEFT", 5, -5)
    sheen:SetPoint("BOTTOMRIGHT", -5, 5)
    sheen:SetColorTexture(1, 1, 1, 1)
    sheen:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.18), CreateColor(1, 0.9, 0.7, 0.12))

    -- A hollow: a pit or a store, with its seeds and how many.
    local function hollow(i, w, h, max)
        local b = CreateFrame("Button", nil, wood)
        b:SetSize(w, h)
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetAllPoints()
        b.bg:SetTexture(PATH .. (h > w and "Store" or "Pit"))
        -- A glow in the hollow's own shape.
        b.lit = b:CreateTexture(nil, "ARTWORK", nil, 1)
        b.lit:SetPoint("TOPLEFT", 2, -2)
        b.lit:SetPoint("BOTTOMRIGHT", -2, 2)
        b.lit:SetTexture(PATH .. "Glow")
        b.lit:Hide()
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetPoint("TOPLEFT", 4, -4)
        hover:SetPoint("BOTTOMRIGHT", -4, 4)
        hover:SetColorTexture(1, 0.9, 0.6, 0.18)
        b.seeds = {}
        -- Spreads `n` coins like a sunflower's seeds, over the hollow however few, turned a little
        -- in each pit.
        function b:Spread(n)
            local room, stretch = math.min(w, h) / 2 - SEED / 2 - 5, h / w
            for k = 1, math.min(n, max) do
                local a = k * GOLDEN + i
                local reach = room * math.sqrt((k - 0.5) / math.max(n, 4, math.min(n, max)))
                self.seeds[k]:SetPoint("CENTER", self, "CENTER", math.cos(a) * reach, math.sin(a) * reach * stretch)
            end
        end
        for k = 1, max do
            local s = b:CreateTexture(nil, "OVERLAY")
            s:SetSize(SEED, SEED)
            s:SetTexture("Interface\\MoneyFrame\\UI-" .. COINS[(i * 5 + k * 3) % #COINS + 1] .. "Icon")
            s:Hide()
            b.seeds[k] = s
        end
        b.count = T.Text(wood, 13, { 0.98, 0.92, 0.78 }, true)
        b.pit = i
        b:SetScript("OnClick", function(self) v:Click(self.pit) end)
        v.at[i] = b
        return b
    end
    for i = 1, 14 do
        if i == 7 or i == 14 then hollow(i, STORE_W, STORE_H, 30) else hollow(i, PIT, PIT, 16) end
    end
    local top = T.Text(frame, 13, T.INK)
    top:SetPoint("BOTTOMLEFT", wood, "TOPLEFT", 4, 4)
    local bottom = T.Text(frame, 13, T.INK)
    bottom:SetPoint("TOPRIGHT", wood, "BOTTOMRIGHT", -4, -4)
    local status = T.Text(frame, 15, T.INK, true)
    status:SetPoint("TOP", wood, "BOTTOM", 0, -26)
    local note = T.Text(frame, 12, T.FADED)
    note:SetPoint("TOP", status, "BOTTOM", 0, -6)
    v.status, v.note, v.top, v.bottom = status, note, top, bottom

    -- Where each pit sits: the player's row along the bottom, their store on the right.
    local function place(side)
        local mine, theirs = side, other(side)
        for n = 1, 6 do
            local b = v.at[pitOf(mine, n)]
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", wood, "TOPLEFT", 80 + (n - 1) * STEP, -98)
            b.count:ClearAllPoints()
            b.count:SetPoint("TOP", b, "BOTTOM", 0, -3)
            local t = v.at[pitOf(theirs, n)]
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", wood, "TOPLEFT", 80 + (6 - n) * STEP, -28)
            t.count:ClearAllPoints()
            t.count:SetPoint("BOTTOM", t, "TOP", 0, 3)
        end
        local right, left = v.at[STORE[mine]], v.at[STORE[theirs]]
        right:ClearAllPoints()
        right:SetPoint("TOPRIGHT", wood, "TOPRIGHT", -16, -32)
        left:ClearAllPoints()
        left:SetPoint("TOPLEFT", wood, "TOPLEFT", 16, -32)
        right.count:ClearAllPoints()
        right.count:SetPoint("TOP", right, "BOTTOM", 0, -3)
        left.count:ClearAllPoints()
        left.count:SetPoint("BOTTOM", left, "TOP", 0, 3)
    end

    function v:Click(pit)
        if not self.play or sideOfPit(pit) ~= self.side or self.state.p[pit] == 0 then return end
        self.play(self.side == "a" and pit or pit - 7)
    end

    function v:Paint(match, st, side, myTurn, play)
        self.state, self.side, self.play = st, side, myTurn and play or nil
        if side ~= self.placed then place(side); self.placed = side end
        local last = st.last
        for i = 1, 14 do
            local b = self.at[i]
            local n = st.p[i]
            b:Spread(n)
            for k, s in ipairs(b.seeds) do s:SetShown(k <= n) end
            b.count:SetText(tostring(n))
            local lit
            if last and i == last.to then lit = { 1, 0.72, 0.18, 0.55 }
            elseif last and (i == last.from or i == last.across) then lit = { 1, 0.92, 0.75, 0.18 } end
            if lit then b.lit:SetVertexColor(lit[1], lit[2], lit[3], lit[4]); b.lit:Show() else b.lit:Hide() end
            local open = self.play ~= nil and sideOfPit(i) == side and n > 0
            b:EnableMouse(open)
        end
        local them = G.NameOf(G.Opponent(match))
        local mine, theirs = st.p[STORE[side]], st.p[STORE[other(side)]]
        top:SetText(them)
        bottom:SetText("You")
        local text
        if st.result then
            if st.result == "draw" then text = string.format("A draw, %d each", mine)
            elseif st.result == side then text = string.format("You win, %d to %d", mine, theirs)
            else text = string.format("%s wins, %d to %d", them, theirs, mine) end
        elseif match.st == "over" then
            text = "Game over"
        else
            text = st.turn == side and "Your move" or (them .. "'s move")
        end
        status:SetText(text)
        local said = ""
        if last then
            local who = last.side == side and "You" or them
            if last.took then
                said = string.format("%s captured %d coins.", who, last.took)
            elseif last.again and not st.result then
                said = string.format("%s ended in %s store: another move.", who, last.side == side and "your" or "their")
            end
        elseif not st.result then
            said = "Pick one of your pits along the bottom to sow its coins to the right."
        end
        note:SetText(said)
    end
    return v
end

G.Register({
    key = "mancala",
    name = "Mancala",
    icon = "Interface\\Icons\\INV_Misc_Coin_02",
    about = "Sow coins round the board to fill your store. End in your store to move again; end in an empty pit of yours to capture across. Who starts is drawn by lot.",
    new = Mancala.New,
    turn = function(st) return st.turn end,
    play = play,
    over = function(st) return st.result end,
    view = view,
    rules = Mancala,
})
