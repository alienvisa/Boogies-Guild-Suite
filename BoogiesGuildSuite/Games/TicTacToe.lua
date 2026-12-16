local _, board = ...
local G = board.Games
----------------------------------------------------------------------
-- Boogie's Guild Suite - Tic-Tac-Toe, the first game on the Games board (Games/Games.lua)
--
-- Nine squares, Alliance against Horde: side "a" is the Alliance and moves first, each side marks
-- its squares with its crest (the client's own). Three in a row wins; a full board is a draw.
--   state = { c = { [square] = "a" | "b" }, n = squares taken }
--   move  = the square, 1 to 9, row by row from the top left
----------------------------------------------------------------------
local LINES = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 }, { 1, 5, 9 }, { 3, 5, 7 } }
local CELL, GAP = 76, 4

-- The side with three in a row, and the row.
local function winner(c)
    for _, line in ipairs(LINES) do
        local v = c[line[1]]
        if v and v == c[line[2]] and v == c[line[3]] then return v, line end
    end
end

local function view(parent)
    local T = board.Theme
    local v = {}
    local grid = CreateFrame("Frame", nil, parent)
    grid:SetSize(CELL * 3 + GAP * 2, CELL * 3 + GAP * 2)
    grid:SetPoint("CENTER")
    -- The lines between the squares, in ink.
    for i = 1, 2 do
        local across = T.Fill(grid, "ARTWORK", 1, T.INK, 0.75)
        across:SetPoint("TOPLEFT", 4, -(CELL * i + GAP * (i - 1)))
        across:SetPoint("TOPRIGHT", -4, -(CELL * i + GAP * (i - 1)))
        across:SetHeight(GAP)
        local down = T.Fill(grid, "ARTWORK", 1, T.INK, 0.75)
        down:SetPoint("TOPLEFT", CELL * i + GAP * (i - 1), -4)
        down:SetPoint("BOTTOMLEFT", CELL * i + GAP * (i - 1), 4)
        down:SetWidth(GAP)
    end
    v.cells = {}
    for i = 1, 9 do
        local row, col = math.floor((i - 1) / 3), (i - 1) % 3
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(CELL, CELL)
        b:SetPoint("TOPLEFT", col * (CELL + GAP), -row * (CELL + GAP))
        b.lit = T.Fill(b, "BACKGROUND", 0, T.AMBER, 0.28)
        b.lit:SetPoint("TOPLEFT", 4, -4)
        b.lit:SetPoint("BOTTOMRIGHT", -4, 4)
        b.hover = T.Fill(b, "HIGHLIGHT", 0, T.INK, 0.08)
        b.hover:SetAllPoints()
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetSize(CELL - 14, CELL - 14)
        b.mark:SetPoint("CENTER")
        b.ghost = b:CreateTexture(nil, "ARTWORK")
        b.ghost:SetSize(CELL - 14, CELL - 14)
        b.ghost:SetPoint("CENTER")
        b.ghost:SetAlpha(0.3)
        b.ghost:Hide()
        b:SetScript("OnClick", function() if v.play then v.play(i) end end)
        b:SetScript("OnEnter", function(self) if self.open then self.ghost:Show() end end)
        b:SetScript("OnLeave", function(self) self.ghost:Hide() end)
        v.cells[i] = b
    end

    -- side: the player's ("a" or "b"); myTurn: whether a click makes a move.
    function v:Paint(match, state, side, myTurn, play)
        self.play = myTurn and play or nil
        local _, line = winner(state.c)
        local lit = {}
        for _, i in ipairs(line or {}) do lit[i] = true end
        for i, b in ipairs(self.cells) do
            local who = state.c[i]
            b.mark:SetTexture(who and G.CREST[who] or nil)
            b.mark:SetShown(who ~= nil)
            b.lit:SetShown(lit[i] == true)
            b.open = myTurn and who == nil
            b.ghost:SetTexture(G.CREST[side])
            b:EnableMouse(b.open)
            if not b.open then b.ghost:Hide() end
        end
    end
    return v
end

G.Register({
    key = "ttt",
    name = "Tic-Tac-Toe",
    icon = "Interface\\Icons\\Ability_DualWield",
    about = "Alliance against Horde: take turns claiming squares; three in a row wins. The Alliance moves first; who plays it is drawn by lot.",
    sides = { a = "Alliance", b = "Horde" },
    new = function() return { c = {}, n = 0 } end,
    turn = function(s) return s.n % 2 == 0 and "a" or "b" end,
    play = function(s, move, side)
        if type(move) ~= "number" or move % 1 ~= 0 or move < 1 or move > 9 then return false end
        if s.c[move] or winner(s.c) or s.n >= 9 then return false end
        if side ~= (s.n % 2 == 0 and "a" or "b") then return false end
        s.c[move] = side
        s.n = s.n + 1
        return true
    end,
    over = function(s)
        local w = winner(s.c)
        if w then return w end
        if s.n >= 9 then return "draw" end
    end,
    view = view,
})
