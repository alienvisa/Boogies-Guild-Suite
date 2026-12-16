local _, board = ...
local G = board.Games
----------------------------------------------------------------------
-- Boogie's Guild Suite - Chess, on the Games board (Games/Games.lua)
--
-- The whole game: castling, en passant and promotion, check, mate and stalemate, and the draws
-- that end a game by themselves: the same position three times, fifty moves each without a capture
-- or a pawn move, and too little left on the board to mate. The Alliance plays White's part and
-- moves first: side "a". The Horde is side "b".
--
--   square = 1 to 64: a1 = 1, b1 = 2 ... h1 = 8, a2 = 9 ... h8 = 64
--   piece  = "P", "N", "B", "R", "Q", "K" for the Alliance; the same in lower case for the Horde
--   move   = the squares from and to, as "e2e4"; a pawn that reaches the far rank adds what it
--            becomes: "e7e8q". Castling is the king's move, "e1g1".
--   state  = { b = { [square] = piece }, turn = "a" | "b", k = { a, b = the kings' squares },
--              castle = { K, Q, k, q = castling still allowed }, ep = the square a pawn may take
--              en passant, half = moves since a capture or a pawn move, full = the move number,
--              seen = { [position] = times }, sans = { the moves so far, as SAN }, last = { from, to },
--              check = the side to move is in check, result = "a" | "b" | "draw", why }
--
-- The pieces, in Alliance silver and Horde iron, are drawn from DejaVu Sans's chess glyphs, on
-- squares of sandstone and slate (Textures\Chess; THIRD-PARTY.txt). The faction crests are the
-- client's own.
----------------------------------------------------------------------
local Chess = {}
local PATH = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\Chess\\"
local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local FILES = "abcdefgh"
local KNIGHT = { { 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 } }
local KING = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
local ROOK = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local BISHOP = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local PROMOTE = { "q", "r", "b", "n" }

local function sq(f, r) return (r - 1) * 8 + f end
local function fileOf(s) return (s - 1) % 8 + 1 end
local function rankOf(s) return math.floor((s - 1) / 8) + 1 end
local function at(f, r) if f >= 1 and f <= 8 and r >= 1 and r <= 8 then return (r - 1) * 8 + f end end
local function nameOf(s) return FILES:sub(fileOf(s), fileOf(s)) .. rankOf(s) end
local function parseSq(t)
    local f, r = FILES:find(t:sub(1, 1), 1, true), tonumber(t:sub(2, 2))
    if f and r and r >= 1 and r <= 8 then return sq(f, r) end
end
local function sideOf(p) return p == p:upper() and "a" or "b" end
local function other(side) return side == "a" and "b" or "a" end
Chess.Square, Chess.Name = parseSq, nameOf

----------------------------------------------------------------------
-- The rules
----------------------------------------------------------------------
-- Whether square `s` is attacked by `side`.
local function attacked(b, s, side)
    local f, r = fileOf(s), rankOf(s)
    local pawn, knight, king = side == "a" and "P" or "p", side == "a" and "N" or "n", side == "a" and "K" or "k"
    local rook, bishop, queen = side == "a" and "R" or "r", side == "a" and "B" or "b", side == "a" and "Q" or "q"
    local back = side == "a" and -1 or 1   -- a pawn attacks from the rank behind, as it moves
    local t = at(f - 1, r + back)
    if t and b[t] == pawn then return true end
    t = at(f + 1, r + back)
    if t and b[t] == pawn then return true end
    for _, d in ipairs(KNIGHT) do
        t = at(f + d[1], r + d[2])
        if t and b[t] == knight then return true end
    end
    for _, d in ipairs(KING) do
        t = at(f + d[1], r + d[2])
        if t and b[t] == king then return true end
    end
    for i = 1, 2 do
        local dirs, piece = i == 1 and ROOK or BISHOP, i == 1 and rook or bishop
        for _, d in ipairs(dirs) do
            local x, y = f + d[1], r + d[2]
            while x >= 1 and x <= 8 and y >= 1 and y <= 8 do
                local p = b[(y - 1) * 8 + x]
                if p then
                    if p == piece or p == queen then return true end
                    break
                end
                x, y = x + d[1], y + d[2]
            end
        end
    end
    return false
end

-- Every move of the side to move, legal or not but for leaving its king attacked: { from, to, promotion }.
local function pseudo(st)
    local b, side, out = st.b, st.turn, {}
    local enemy = other(side)
    local function to(s, t)
        local q = b[t]
        if not q then out[#out + 1] = { s, t } return true end
        if sideOf(q) ~= side then out[#out + 1] = { s, t } end
        return false
    end
    for s = 1, 64 do
        local p = b[s]
        if p and sideOf(p) == side then
            local kind, f, r = p:upper(), fileOf(s), rankOf(s)
            if kind == "P" then
                local dir, start, last = side == "a" and 1 or -1, side == "a" and 2 or 7, side == "a" and 8 or 1
                local function add(t)
                    if rankOf(t) == last then
                        for _, q in ipairs(PROMOTE) do out[#out + 1] = { s, t, q } end
                    else
                        out[#out + 1] = { s, t }
                    end
                end
                local one = at(f, r + dir)
                if one and not b[one] then
                    add(one)
                    local two = at(f, r + 2 * dir)
                    if r == start and not b[two] then out[#out + 1] = { s, two } end
                end
                for df = -1, 1, 2 do
                    local t = at(f + df, r + dir)
                    if t then
                        local q = b[t]
                        if (q and sideOf(q) ~= side) or (not q and t == st.ep) then add(t) end
                    end
                end
            elseif kind == "N" or kind == "K" then
                for _, d in ipairs(kind == "N" and KNIGHT or KING) do
                    local t = at(f + d[1], r + d[2])
                    if t then to(s, t) end
                end
                if kind == "K" then
                    local home, c = side == "a" and 5 or 61, st.castle
                    local short, long = side == "a" and "K" or "k", side == "a" and "Q" or "q"
                    local rook = side == "a" and "R" or "r"
                    if s == home and not attacked(b, home, enemy) then
                        if c[short] and not b[home + 1] and not b[home + 2] and b[home + 3] == rook
                            and not attacked(b, home + 1, enemy) and not attacked(b, home + 2, enemy) then
                            out[#out + 1] = { s, home + 2 }
                        end
                        if c[long] and not b[home - 1] and not b[home - 2] and not b[home - 3] and b[home - 4] == rook
                            and not attacked(b, home - 1, enemy) and not attacked(b, home - 2, enemy) then
                            out[#out + 1] = { s, home - 2 }
                        end
                    end
                end
            else
                local dirs = kind == "R" and ROOK or kind == "B" and BISHOP or nil
                for pass = 1, dirs and 1 or 2 do
                    for _, d in ipairs(dirs or (pass == 1 and ROOK or BISHOP)) do
                        local x, y = f + d[1], r + d[2]
                        while x >= 1 and x <= 8 and y >= 1 and y <= 8 do
                            if not to(s, (y - 1) * 8 + x) then break end
                            x, y = x + d[1], y + d[2]
                        end
                    end
                end
            end
        end
    end
    return out
end

-- Whether move `m` leaves the mover's king safe.
local function safe(st, m)
    local b, side = st.b, st.turn
    local s, t = m[1], m[2]
    local p, cap = b[s], b[t]
    local passed, passedPiece
    if (p == "P" or p == "p") and t == st.ep and not cap then
        passed = t + (side == "a" and -8 or 8)
        passedPiece = b[passed]
        b[passed] = nil
    end
    b[t], b[s] = p, nil
    local king = (p == "K" or p == "k") and t or st.k[side]
    local ok = not attacked(b, king, other(side))
    b[s], b[t] = p, cap
    if passed then b[passed] = passedPiece end
    return ok
end

-- The legal moves of the side to move, kept until the next move.
local function legal(st)
    if st.moves then return st.moves end
    local out = {}
    for _, m in ipairs(pseudo(st)) do
        if safe(st, m) then out[#out + 1] = m end
    end
    st.moves = out
    return out
end
Chess.Legal = legal

local function uci(m) return nameOf(m[1]) .. nameOf(m[2]) .. (m[3] or "") end
Chess.Move = uci

-- Whether neither side has enough left to mate.
local function bare(b)
    local minor, bishops = {}, {}
    for s = 1, 64 do
        local p = b[s]
        if p and p ~= "K" and p ~= "k" then
            local kind = p:upper()
            if kind == "P" or kind == "R" or kind == "Q" then return false end
            minor[#minor + 1] = kind
            if kind == "B" then bishops[#bishops + 1] = (fileOf(s) + rankOf(s)) % 2 end
        end
    end
    if #minor <= 1 then return true end
    if #bishops == #minor then
        for i = 2, #bishops do if bishops[i] ~= bishops[1] then return false end end
        return true
    end
    return false
end

-- The position, for counting repetitions: an en passant square only counts when a pawn could take.
local function key(st)
    local parts = {}
    for s = 1, 64 do parts[s] = st.b[s] or "." end
    local c = st.castle
    parts[65] = st.turn .. (c.K and "K" or "") .. (c.Q and "Q" or "") .. (c.k and "k" or "") .. (c.q and "q" or "")
    if st.ep then
        for _, m in ipairs(legal(st)) do
            if m[2] == st.ep and st.b[m[1]]:upper() == "P" then parts[66] = st.ep break end
        end
    end
    return table.concat(parts)
end

-- Move `m` as written (SAN), without + or #: worked out before the move is made.
local function san(st, m)
    local b, s, t = st.b, m[1], m[2]
    local p = b[s]
    local kind = p:upper()
    if kind == "K" and math.abs(t - s) == 2 then return t > s and "O-O" or "O-O-O" end
    local takes = b[t] ~= nil or (kind == "P" and t == st.ep)
    if kind == "P" then
        return (takes and (FILES:sub(fileOf(s), fileOf(s)) .. "x") or "") .. nameOf(t) .. (m[3] and ("=" .. m[3]:upper()) or "")
    end
    local sameFile, sameRank, any = false, false, false
    for _, o in ipairs(legal(st)) do
        if o[2] == t and o[1] ~= s and b[o[1]] == p then
            any = true
            if fileOf(o[1]) == fileOf(s) then sameFile = true end
            if rankOf(o[1]) == rankOf(s) then sameRank = true end
        end
    end
    local from = ""
    if any then
        if not sameFile then from = FILES:sub(fileOf(s), fileOf(s))
        elseif not sameRank then from = tostring(rankOf(s))
        else from = nameOf(s) end
    end
    return kind .. from .. (takes and "x" or "") .. nameOf(t)
end

local RIGHTS = { [5] = { "K", "Q" }, [1] = { "Q" }, [8] = { "K" }, [61] = { "k", "q" }, [57] = { "q" }, [64] = { "k" } }
-- Makes legal move `m`. quick: only the move, without SAN or how the game stands (for counting).
local function apply(st, m, quick)
    local b, s, t, promo = st.b, m[1], m[2], m[3]
    local side = st.turn
    local written = not quick and san(st, m)
    local p, cap = b[s], b[t]
    local kind = p:upper()
    if kind == "P" and t == st.ep and not cap then
        local passed = t + (side == "a" and -8 or 8)
        cap = b[passed]
        b[passed] = nil
    end
    b[t], b[s] = p, nil
    if promo then b[t] = side == "a" and promo:upper() or promo end
    if kind == "K" then
        st.k[side] = t
        if t - s == 2 then b[t - 1], b[t + 1] = b[t + 1], nil
        elseif s - t == 2 then b[t + 1], b[t - 2] = b[t - 2], nil end
    end
    for _, x in ipairs({ s, t }) do
        for _, right in ipairs(RIGHTS[x] or {}) do st.castle[right] = nil end
    end
    st.ep = (kind == "P" and math.abs(t - s) == 16) and (s + t) / 2 or nil
    st.half = (kind == "P" or cap) and 0 or st.half + 1
    if side == "b" then st.full = st.full + 1 end
    st.turn = other(side)
    st.moves = nil
    if quick then return end
    st.last = { s, t }
    local position = key(st)
    st.seen[position] = (st.seen[position] or 0) + 1
    st.check = attacked(b, st.k[st.turn], side)
    if #legal(st) == 0 then
        st.result, st.why = st.check and side or "draw", st.check and "checkmate" or "stalemate"
    elseif st.seen[position] >= 3 then
        st.result, st.why = "draw", "repetition"
    elseif st.half >= 100 then
        st.result, st.why = "draw", "fifty"
    elseif bare(b) then
        st.result, st.why = "draw", "material"
    end
    st.sans[#st.sans + 1] = written .. (st.why == "checkmate" and "#" or st.check and "+" or "")
end

-- A position from FEN.
function Chess.FromFEN(fen)
    local place, turn, castle, ep, half, full = fen:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*(%d*)%s*(%d*)")
    local st = { b = {}, k = {}, castle = {}, turn = turn == "b" and "b" or "a", half = tonumber(half) or 0,
        full = tonumber(full) or 1, seen = {}, sans = {} }
    local r, f = 8, 1
    for ch in place:gmatch(".") do
        if ch == "/" then r, f = r - 1, 1
        elseif ch:match("%d") then f = f + tonumber(ch)
        else
            local s = sq(f, r)
            st.b[s] = ch
            if ch == "K" then st.k.a = s elseif ch == "k" then st.k.b = s end
            f = f + 1
        end
    end
    for ch in castle:gmatch("[KQkq]") do st.castle[ch] = true end
    st.ep = ep ~= "-" and parseSq(ep) or nil
    st.check = attacked(st.b, st.k[st.turn], other(st.turn))
    st.seen[key(st)] = 1
    return st
end

local function copy(st)
    local b, castle = {}, {}
    for s, p in pairs(st.b) do b[s] = p end
    for k, v in pairs(st.castle) do castle[k] = v end
    return { b = b, k = { a = st.k.a, b = st.k.b }, castle = castle, ep = st.ep, half = st.half, full = st.full,
        turn = st.turn, seen = {}, sans = {} }
end
-- The positions `depth` moves on: how a move generator is checked.
function Chess.Perft(st, depth)
    local moves = legal(st)
    if depth <= 1 then return #moves end
    local n = 0
    for _, m in ipairs(moves) do
        local next = copy(st)
        apply(next, m, true)
        n = n + Chess.Perft(next, depth - 1)
    end
    return n
end

-- Makes `move` ("e2e4", "e7e8q") for `side` when it is legal.
local function play(st, move, side)
    if st.result or side ~= st.turn or type(move) ~= "string" or #move < 4 or #move > 5 then return false end
    local s, t, promo = parseSq(move:sub(1, 2)), parseSq(move:sub(3, 4)), move:sub(5, 5)
    if promo == "" then promo = nil end
    if not (s and t) then return false end
    for _, m in ipairs(legal(st)) do
        if m[1] == s and m[2] == t and m[3] == promo then
            apply(st, m)
            return true
        end
    end
    return false
end
Chess.Play = play

----------------------------------------------------------------------
-- The board
----------------------------------------------------------------------
local FACTION = { a = "Alliance", b = "Horde" }
local WHY = {
    checkmate = "Checkmate", stalemate = "Stalemate: a draw", repetition = "Draw: the same position three times",
    fifty = "Draw: fifty moves without a capture or a pawn move", material = "Draw: neither side can mate",
}
local function texture(p) return PATH .. (sideOf(p) == "a" and "A" or "H") .. p:upper() end

local function view(parent)
    local T = board.Theme
    local v = { at = {}, cells = {} }
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT")
    -- A frame of dark wood, trimmed in gold.
    local rim = T.Fill(frame, "BACKGROUND", 0, { 0.16, 0.09, 0.04 }, 1)
    local trim = T.Fill(frame, "BACKGROUND", 1, { 0.78, 0.60, 0.20 }, 1)
    local files, ranks = {}, {}
    for i = 1, 8 do
        files[i] = T.Text(frame, 11, T.FADED)
        ranks[i] = T.Text(frame, 11, T.FADED)
    end
    for i = 1, 64 do
        local b = CreateFrame("Button", nil, frame)
        b.bg = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.bg:SetAllPoints()
        b.tint = b:CreateTexture(nil, "BORDER")
        b.tint:SetAllPoints()
        b.piece = b:CreateTexture(nil, "ARTWORK")
        b.piece:SetPoint("TOPLEFT", 1, -1)
        b.piece:SetPoint("BOTTOMRIGHT", -1, 1)
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetAllPoints()
        b.mark:SetAlpha(0.45)
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnClick", function(self) v:Click(self.sq) end)
        v.cells[i] = b
    end
    -- What became of a pawn on the far rank, picked from four.
    local picker = CreateFrame("Frame", nil, frame)
    picker:SetFrameLevel(frame:GetFrameLevel() + 10)
    local pickBg = T.Fill(picker, "BACKGROUND", 0, T.INK, 0.92)
    pickBg:SetAllPoints()
    picker.choices = {}
    for i, q in ipairs(PROMOTE) do
        local b = CreateFrame("Button", nil, picker)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.2)
        b.promo = q
        b:SetScript("OnClick", function(self)
            picker:Hide()
            if v.play and v.pending then v.play(v.pending .. self.promo) end
        end)
        picker.choices[i] = b
    end
    picker:Hide()
    v.picker = picker
    -- Beside the board: how the game stands, and its moves.
    local crest = frame:CreateTexture(nil, "ARTWORK")
    crest:SetSize(30, 30)
    local status = T.Text(frame, 14, T.INK, true)
    local list = T.Text(frame, 12, T.INK)
    list:SetJustifyV("TOP")
    list:SetWordWrap(true)
    v.status, v.list, v.crest = status, list, crest

    local size
    local function layout(cell)
        size = cell
        local edge = cell * 8
        frame:SetSize(edge + 18, edge + 18)
        rim:SetPoint("TOPLEFT", 10, 6)
        rim:SetSize(edge + 12, edge + 12)
        trim:SetPoint("TOPLEFT", 14, 2)
        trim:SetSize(edge + 4, edge + 4)
        for i, b in ipairs(v.cells) do
            local row, col = math.floor((i - 1) / 8), (i - 1) % 8
            b:SetSize(cell, cell)
            b:SetPoint("TOPLEFT", 16 + col * cell, -row * cell)
        end
        for i = 1, 8 do
            files[i]:SetPoint("TOP", frame, "TOPLEFT", 16 + (i - 0.5) * cell, -edge - 4)
            ranks[i]:SetPoint("CENTER", frame, "TOPLEFT", 6, -(i - 0.5) * cell)
        end
        for i, b in ipairs(picker.choices) do
            b:SetSize(cell, cell)
            b:SetPoint("TOPLEFT", 2 + (i - 1) * cell, -2)
        end
        picker:SetSize(cell * 4 + 4, cell + 4)
        crest:SetPoint("TOPLEFT", frame, "TOPLEFT", edge + 30, 4)
        status:SetPoint("LEFT", crest, "RIGHT", 6, 0)
        status:SetWidth(math.max(120, (parent:GetWidth() or 0) - edge - 70))
        status:SetWordWrap(true)
        list:SetPoint("TOPLEFT", crest, "BOTTOMLEFT", 4, -10)
        list:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
        list:SetPoint("BOTTOM", parent, "BOTTOM", 0, 0)
    end

    -- The tints and the move marks: the last move, the piece picked and where it may go, a king in check.
    function v:Mark()
        local st = self.state
        local targets = {}
        if self.sel then
            for _, m in ipairs(legal(st)) do
                if m[1] == self.sel then
                    targets[m[2]] = targets[m[2]] or {}
                    table.insert(targets[m[2]], m)
                end
            end
        end
        self.targets = targets
        for s, b in pairs(self.at) do
            local tint
            if s == self.sel then tint = { 0.30, 0.55, 0.20, 0.55 }
            elseif st.last and (s == st.last[1] or s == st.last[2]) then tint = { 1.0, 0.80, 0.25, 0.45 }
            elseif (st.check or st.why == "checkmate") and s == st.k[st.turn] then tint = { 0.80, 0.10, 0.05, 0.55 } end
            if tint then b.tint:SetColorTexture(tint[1], tint[2], tint[3], tint[4]); b.tint:Show() else b.tint:Hide() end
            if targets[s] then
                b.mark:SetTexture(PATH .. (st.b[s] and "Ring" or "Dot"))
                b.mark:Show()
            else
                b.mark:Hide()
            end
        end
    end

    function v:Click(s)
        if not self.play then return end
        local st = self.state
        picker:Hide()
        local moves = self.targets and self.targets[s]
        if self.sel and moves then
            if #moves > 1 then
                -- A promotion: the four choices, over the board's middle.
                self.pending = nameOf(self.sel) .. nameOf(s)
                for i, b in ipairs(picker.choices) do
                    local q = PROMOTE[i]
                    b.icon:SetTexture(texture(self.side == "a" and q:upper() or q))
                end
                -- Under the square, on the board.
                local col = 0
                for i, b in ipairs(self.cells) do if b == self.at[s] then col = (i - 1) % 8 end end
                picker:ClearAllPoints()
                picker:SetPoint("TOPLEFT", frame, "TOPLEFT", 14 + math.max(0, math.min(4, col - 1.5)) * size, -size)
                picker:Show()
                return
            end
            self.sel = nil
            self.play(uci(moves[1]))
            return
        end
        local p = st.b[s]
        if p and sideOf(p) == self.side and self.sel ~= s then self.sel = s else self.sel = nil end
        self:Mark()
    end

    function v:Paint(match, st, side, myTurn, play)
        local cell = math.max(24, math.min(44, math.floor(((parent:GetHeight() or 0) - 20) / 8)))
        if cell ~= size then layout(cell) end
        if match.id ~= self.id or #st.sans ~= self.n then
            self.sel, self.pending = nil, nil
            picker:Hide()
        end
        self.id, self.n = match.id, #st.sans
        self.state, self.side, self.play = st, side, myTurn and play or nil
        local flip = side == "b"
        self.at = {}
        for i, b in ipairs(self.cells) do
            local row, col = math.floor((i - 1) / 8), (i - 1) % 8
            local s = flip and sq(8 - col, row + 1) or sq(col + 1, 8 - row)
            b.sq = s
            self.at[s] = b
            b.bg:SetTexture(PATH .. ((fileOf(s) + rankOf(s)) % 2 == 0 and "Dark" or "Light"))
            local p = st.b[s]
            if p then b.piece:SetTexture(texture(p)); b.piece:Show() else b.piece:Hide() end
            b:EnableMouse(self.play ~= nil)
        end
        for i = 1, 8 do
            local f = flip and 9 - i or i
            files[i]:SetText(FILES:sub(f, f))
            ranks[i]:SetText(tostring(flip and i or 9 - i))
        end
        local text, shown = nil, st.turn
        if st.why == "checkmate" then
            text, shown = "Checkmate: the " .. FACTION[st.result] .. " wins", st.result
        elseif st.result then
            text, shown = WHY[st.why] or "Game over", nil
        elseif match.st == "over" then
            text, shown = "Game over", nil
        else
            text = FACTION[st.turn] .. " to move" .. (st.check and T.Color(T.RED, "  Check!") or "")
        end
        status:SetText(text)
        crest:SetTexture(shown and G.CREST[shown] or nil)
        crest:SetShown(shown ~= nil)
        -- The moves, the latest that fit.
        local lines = {}
        for n = 1, #st.sans, 2 do
            lines[#lines + 1] = string.format("%d.  %s  %s", (n + 1) / 2, st.sans[n], st.sans[n + 1] or "")
        end
        local room = math.max(1, math.floor((size * 8 - 30) / 14))
        local first = math.max(1, #lines - room + 1)
        list:SetText(table.concat(lines, "\n", first, #lines))
        self:Mark()
    end
    return v
end

G.Register({
    key = "chess",
    name = "Chess",
    icon = PATH .. "AN",
    about = "The game of kings, Alliance against Horde. The Alliance moves first; who plays it is drawn by lot. Click a piece, then the square it goes to.",
    sides = { a = "Alliance", b = "Horde" },
    new = function() return Chess.FromFEN(START) end,
    turn = function(st) return st.turn end,
    play = play,
    over = function(st) return st.result end,
    view = view,
    rules = Chess,
})
