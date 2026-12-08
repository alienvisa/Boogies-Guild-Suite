local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Bounty Board's look
--
-- Aged parchment panels in a dark wooden frame, ink-brown text, headings in the game's Morpheus
-- face, red buttons. The parchment, splatter, cross and ring are the addon's own textures
-- (art/make_bounty_textures.py draws them); everything else is the client's.
--
-- Pieces every page uses: text, buttons, filters (a row of words, one underlined), a scrolling
-- list of pooled rows, a portrait (class icon in a brass ring, crossed out when fulfilled), a row
-- of stat boxes, section headings over a rule, and label/value lines.
--
-- Two looks (T.SetLook): "light", and "dark": the same parchment dimmed to old leather, with cream
-- ink. The colors below (T.INK and the rest) are changed in place, so whatever holds one sees the
-- look in use; the text, fills, parchment and wood made here are remembered and colored again, and
-- T.OnLook's listeners (the boards, the banners) paint what they colored themselves.
----------------------------------------------------------------------
local T = {}
board.Theme = T
local PATH = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\"
T.PARCHMENT, T.SPLAT, T.CROSS, T.RING = PATH .. "Parchment", PATH .. "Splat", PATH .. "Cross", PATH .. "Ring"
T.SKULL = "Interface\\AddOns\\BoogiesGuildSuite\\BountySkull"
T.ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
T.HEAD, T.BODY = "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF"
T.INK = { 0.24, 0.15, 0.07 }
T.FADED = { 0.46, 0.34, 0.21 }
T.RED = { 0.60, 0.10, 0.06 }
T.GREEN = { 0.16, 0.40, 0.10 }
T.BLUE = { 0.14, 0.27, 0.55 }
T.AMBER = { 0.62, 0.40, 0.04 }
T.GOLD = { 1, 0.82, 0.30 }
T.WOOD = { 0.36, 0.25, 0.15 }
T.BRASS = { 0.80, 0.64, 0.36 }
-- The parchment's tint, and the dark line around a panel.
T.PAPER = { 1, 1, 1 }
T.EDGE = { 0.12, 0.07, 0.03 }
T.MEDALS = { { 1, 0.80, 0.25 }, { 0.80, 0.82, 0.86 }, { 0.80, 0.48, 0.24 } }
-- A rank's number: dark on its medal whatever the look, else in the page's ink.
local MEDAL_INK = { 0.24, 0.15, 0.07 }
function T.RankInk(fs, medal)
    local c = medal and MEDAL_INK or T.INK
    fs:SetTextColor(c[1], c[2], c[3], 1)
end
-- Where a left panel's heading starts: clear of the guild window's emblem, which sits over the
-- board's top-left corner (GuildWindow.lua raises it above the boards).
T.HEADING_X = 64

----------------------------------------------------------------------
-- The looks
----------------------------------------------------------------------
local LOOKS = {
    light = {
        INK = { 0.24, 0.15, 0.07 }, FADED = { 0.46, 0.34, 0.21 }, RED = { 0.60, 0.10, 0.06 },
        GREEN = { 0.16, 0.40, 0.10 }, BLUE = { 0.14, 0.27, 0.55 }, AMBER = { 0.62, 0.40, 0.04 },
        WOOD = { 0.36, 0.25, 0.15 }, PAPER = { 1, 1, 1 }, EDGE = { 0.12, 0.07, 0.03 },
    },
    dark = {
        INK = { 0.92, 0.85, 0.70 }, FADED = { 0.70, 0.60, 0.46 }, RED = { 0.98, 0.50, 0.38 },
        GREEN = { 0.58, 0.84, 0.46 }, BLUE = { 0.60, 0.74, 1.00 }, AMBER = { 1.00, 0.76, 0.32 },
        WOOD = { 0.22, 0.15, 0.09 }, PAPER = { 0.34, 0.28, 0.23 }, EDGE = { 0.03, 0.02, 0.01 },
    },
}
T.LOOKS = LOOKS
local look = "light"
local weak = { __mode = "k" }
local inked = setmetatable({}, weak)     -- [font string] = the color it was given
local filled = setmetatable({}, weak)    -- [texture] = { color, alpha }
local tinted = setmetatable({}, weak)    -- [texture] = { color, alpha }: parchment and wood
local lookListeners = {}

-- The look in use: "light" or "dark".
function T.Look() return look end
-- fn() after the look changed.
function T.OnLook(fn) lookListeners[#lookListeners + 1] = fn end
-- Changes the look: the colors in place, then everything made here, then the listeners.
function T.SetLook(name)
    local colors = LOOKS[name] and name or "light"
    for key, c in pairs(LOOKS[colors]) do
        local held = T[key]
        held[1], held[2], held[3] = c[1], c[2], c[3]
    end
    local changed = look ~= colors
    look = colors
    for fs, c in pairs(inked) do fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
    for tex, f in pairs(filled) do tex:SetColorTexture(f[1][1], f[1][2], f[1][3], f[2]) end
    for tex, f in pairs(tinted) do tex:SetVertexColor(f[1][1], f[1][2], f[1][3], f[2]) end
    if not changed then return end
    for _, fn in ipairs(lookListeners) do
        local ok, err = pcall(fn, look)
        if not ok and board.Log then board.Log("Window", "A look listener failed: %s", tostring(err)) end
    end
end
-- Tints `tex` with `color` (T.PAPER, T.WOOD), now and whenever the look changes.
function T.Tint(tex, color, alpha)
    tinted[tex] = { color, alpha or 1 }
    tex:SetVertexColor(color[1], color[2], color[3], alpha or 1)
    return tex
end
-- A parchment texture: T.PARCHMENT, tinted for the look.
function T.Paper(tex)
    tex:SetTexture(T.PARCHMENT)
    return T.Tint(tex, T.PAPER)
end

-- A frame from a client template, or a plain one when the client lacks it.
function T.Make(kind, parent, template)
    if template then
        local ok, frame = pcall(CreateFrame, kind, nil, parent, template)
        if ok and frame then return frame, true end
    end
    return CreateFrame(kind, nil, parent), false
end

----------------------------------------------------------------------
-- Text
----------------------------------------------------------------------
function T.Font(fs, size, color, head)
    fs:SetFont(head and T.HEAD or T.BODY, size, "")
    fs:SetShadowOffset(0, 0)
    if color then
        fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        inked[fs] = color
    end
end
-- A line of text: size, color (T.INK by default), head for the Morpheus face.
function T.Text(parent, size, color, head, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
    T.Font(fs, size, color or T.INK, head)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
-- Text that wraps within `width`.
function T.Para(parent, size, color, width)
    local fs = T.Text(parent, size, color)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    fs:SetJustifyV("TOP")
    return fs
end

-- "3 min ago", "5 h ago", "2 days ago".
function T.Ago(t)
    local s = GetServerTime() - (t or 0)
    if s < 60 then return "just now" end
    if s < 3600 then return math.floor(s / 60) .. " min ago" end
    if s < 86400 then return math.floor(s / 3600) .. " h ago" end
    local d = math.floor(s / 86400)
    return d == 1 and "yesterday" or (d .. " days ago")
end
-- "in 6 days", "in 5 h".
function T.In(seconds)
    if seconds <= 0 then return "now" end
    if seconds < 3600 then return "in " .. math.max(1, math.floor(seconds / 60)) .. " min" end
    if seconds < 86400 then return "in " .. math.floor(seconds / 3600) .. " h" end
    local d = math.floor(seconds / 86400)
    return d == 1 and "in 1 day" or ("in " .. d .. " days")
end
-- An amount with the game's coin icons.
function T.Coins(copper)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.Coins and c.Coins(copper or 0) or tostring(copper or 0)
end
-- The largest coin only, for lists: "50g".
function T.Short(copper)
    copper = copper or 0
    local icon = "|TInterface\\MoneyFrame\\UI-%sIcon:12:12:1:0|t"
    if copper >= 10000 then return math.floor(copper / 10000) .. icon:format("Gold") end
    if copper >= 100 then return math.floor(copper / 100) .. icon:format("Silver") end
    return copper .. icon:format("Copper")
end
function T.Hex(color)
    return string.format("ff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end
function T.Color(color, s) return "|c" .. T.Hex(color) .. tostring(s) .. "|r" end

----------------------------------------------------------------------
-- Surfaces
----------------------------------------------------------------------
function T.Fill(parent, layer, level, color, alpha)
    local t = parent:CreateTexture(nil, layer, nil, level)
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    filled[t] = { color, alpha or 1 }
    return t
end
-- A one-pixel rim inside `frame`.
function T.Rim(frame, color, alpha, layer)
    local edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
        local t = T.Fill(frame, layer or "BORDER", 1, color, alpha)
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        if side[3] then t:SetWidth(side[3]) else t:SetHeight(side[4]) end
        edges[i] = t
    end
    return edges
end
-- A parchment panel.
function T.Panel(parent)
    local f = CreateFrame("Frame", nil, parent)
    local paper = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetAllPoints()
    T.Paper(paper)
    T.Rim(f, T.EDGE, 0.9)
    f.paper = paper
    return f
end
-- Dark wood: the client's rock, stained brown.
function T.Wood(frame, inset, level)
    local back = T.Fill(frame, "BACKGROUND", level or -8, { 0.10, 0.07, 0.04 })
    back:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
    back:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, (level or -8) + 1)
    grain:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
    grain:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)
    grain:SetTexture(T.ROCK, "REPEAT", "REPEAT")
    grain:SetHorizTile(true)
    grain:SetVertTile(true)
    T.Tint(grain, T.WOOD, 0.95)
    return back, grain
end
-- A brass edge around `frame`, as the craft banners have.
function T.Brass(frame, size)
    local ok, rim = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if not (ok and rim and rim.SetBackdrop) then return end
    rim:SetFrameLevel(frame:GetFrameLevel() + 1)
    rim:SetPoint("TOPLEFT", -2, 2)
    rim:SetPoint("BOTTOMRIGHT", 2, -2)
    rim:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = size or 16 })
    rim:SetBackdropBorderColor(T.BRASS[1], T.BRASS[2], T.BRASS[3], 1)
    rim:EnableMouse(false)
    return rim
end
-- A thin rule.
function T.Rule(parent, color, alpha)
    local t = T.Fill(parent, "ARTWORK", 0, color or T.FADED, alpha or 0.45)
    t:SetHeight(1)
    return t
end

----------------------------------------------------------------------
-- Controls
----------------------------------------------------------------------
-- A tab hanging below a board: dark wood in a brass rim, its caption lit gold and a gold line
-- along its top when chosen. tab:Select(on) lights it and lifts it over its neighbours. Tabs hang
-- from the bottom border, so their tops lie over it: over the board's brass edge and over the guild
-- window's metal edge, which GuildWindow.lua lifts EDGE_OVER levels above the page.
T.TAB_W, T.TAB_H = 104, 28
T.EDGE_OVER = 100
T.TAB_OVER = T.EDGE_OVER + 10
local TAB_IDLE = { 0.80, 0.70, 0.52 }
function T.Tab(parent, caption, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or T.TAB_W, T.TAB_H)
    T.Wood(b, 0)
    T.Brass(b, 12)
    b.glow = T.Fill(b, "ARTWORK", 0, T.GOLD, 0.85)
    b.glow:SetPoint("TOPLEFT", 4, -3)
    b.glow:SetPoint("TOPRIGHT", -4, -3)
    b.glow:SetHeight(2)
    b.label = T.Text(b, 12, TAB_IDLE)
    -- Its color follows whether it is chosen, not the look.
    inked[b.label] = nil
    b.label:SetPoint("CENTER", 0, -1)
    b.label:SetJustifyH("CENTER")
    b.label:SetText(caption or "")
    local hover = T.Fill(b, "HIGHLIGHT", 0, { 1, 0.9, 0.6 }, 0.08)
    hover:SetAllPoints()
    b:SetFrameLevel(parent:GetFrameLevel() + T.TAB_OVER)
    function b:Select(on)
        self.glow:SetShown(on)
        local c = on and T.GOLD or TAB_IDLE
        self.label:SetTextColor(c[1], c[2], c[3])
        self:SetFrameLevel(parent:GetFrameLevel() + T.TAB_OVER + (on and 2 or 0))
    end
    return b
end

-- A red button, as the client draws them.
function T.Button(parent, caption, width, click)
    local b = T.Make("Button", parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(caption)
    b:SetScript("OnClick", click)
    return b
end
function T.Edit(parent, width, maxBytes, numeric)
    local box = T.Make("EditBox", parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetMaxBytes(maxBytes)
    box:SetAutoFocus(false)
    box:SetNumeric(numeric or false)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end
function T.Check(parent, caption)
    local box = T.Make("CheckButton", parent, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    local label = box.Text or box.text
    if type(label) ~= "table" or not label.SetFont then
        label = T.Text(box, 12)
        label:SetPoint("LEFT", box, "RIGHT", 2, 0)
    end
    T.Font(label, 12, T.INK)
    label:SetText(caption)
    box.label = label
    return box
end
-- A row of words, one chosen and underlined in red: items { { key, label } }. onSelect(key).
function T.Filters(parent, items, onSelect)
    local bar = { buttons = {} }
    local last
    for _, item in ipairs(items) do
        local b = CreateFrame("Button", nil, parent)
        b.label = T.Text(b, 11, T.FADED)
        b.label:SetPoint("LEFT")
        b.label:SetText(item[2]:upper())
        b:SetSize(b.label:GetStringWidth() + 4, 18)
        b.line = T.Fill(b, "ARTWORK", 0, T.RED)
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOMLEFT", 0, -1)
        b.line:SetPoint("BOTTOMRIGHT", -4, -1)
        if last then b:SetPoint("LEFT", last, "RIGHT", 14, 0) end
        b:SetScript("OnClick", function() bar:Select(item[1]); onSelect(item[1]) end)
        bar.buttons[item[1]] = b
        bar.first = bar.first or b
        last = b
    end
    function bar:Select(key)
        self.key = key
        for k, b in pairs(self.buttons) do
            local on = k == key
            b.line:SetShown(on)
            local c = on and T.RED or T.FADED
            b.label:SetTextColor(c[1], c[2], c[3])
        end
    end
    function bar:SetPoint(...) self.first:SetPoint(...) end
    return bar
end

-- A class's file name ("ROGUE") from its name as the client shows it, or nil.
function T.ClassFile(class)
    if type(class) ~= "string" or class == "" then return end
    local coords = CLASS_ICON_TCOORDS or {}
    local upper = class:upper():gsub("%s", "")
    if coords[upper] then return upper end
    for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
        if type(names) == "table" then
            for token, name in pairs(names) do
                if name == class then return token end
            end
        end
    end
end
function T.ClassIcon(tex, class)
    local file = T.ClassFile(class)
    local coords = file and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file]
    if coords then
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        tex:SetTexture(T.SKULL)
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

-- Race faces. The old character-creation sheet, which Forever ships: 8 faces across, 4 rows, the
-- male faces in the top two rows and the female ones in the two below. A race not on the sheet
-- takes the client's current race icon, raceicon128-<race>-<sex> (Undead is "undead" there and
-- "Scourge" to the client; Skyborne's carry Forever's "-c60").
local RACES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races"
local RACE_TILES = {
    Human = { 0, 0 }, Dwarf = { 1, 0 }, Gnome = { 2, 0 }, NightElf = { 3, 0 },
    Draenei = { 4, 0 }, Worgen = { 5, 0 }, Pandaren = { 6, 0 },
    Tauren = { 0, 1 }, Scourge = { 1, 1 }, Troll = { 2, 1 }, Orc = { 3, 1 },
    BloodElf = { 4, 1 }, Goblin = { 5, 1 },
}
local RACE_ATLAS, RACE_SUFFIX = { Scourge = "undead" }, { Skyborne = "-c60" }
T.RACES = RACES
-- Dresses `tex` as the face of `race` (the client's token) and `sex` (2 or 3). True when it did.
function T.RaceFace(tex, race, sex)
    if type(race) ~= "string" or (sex ~= 2 and sex ~= 3) then return false end
    local tile = RACE_TILES[race]
    if tile then
        -- 8% in on every side, so the tile's own frame stays outside the round mask.
        local w, h = 1 / 8, 1 / 4
        local col, row = tile[1], tile[2] + (sex == 3 and 2 or 0)
        tex:SetTexture(RACES)
        tex:SetTexCoord(col * w + w * 0.08, (col + 1) * w - w * 0.08, row * h + h * 0.08, (row + 1) * h - h * 0.08)
        return true
    end
    if not tex.SetAtlas then return false end
    local atlas = ("raceicon128-%s-%s%s"):format(RACE_ATLAS[race] or race:lower(), sex == 3 and "female" or "male", RACE_SUFFIX[race] or "")
    if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(atlas) then return false end
    if not pcall(tex.SetAtlas, tex, atlas) then return false end
    tex:SetTexCoord(0, 1, 0, 1)
    return true
end
-- A portrait in a brass ring: Set(class, crossed, tint, who) shows `who` (a name, or
-- { name, race, sex }) as a face of their race and sex with their class on its shoulder, else
-- their class icon, else a skull; `crossed` crosses it out in red.
function T.Portrait(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local back = f:CreateTexture(nil, "ARTWORK", nil, 0)
    back:SetPoint("TOPLEFT", size * 0.08, -size * 0.08)
    back:SetPoint("BOTTOMRIGHT", -size * 0.08, size * 0.08)
    back:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    back:SetVertexColor(0.12, 0.08, 0.05, 1)
    f.icon = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.icon:SetPoint("TOPLEFT", size * 0.10, -size * 0.10)
    f.icon:SetPoint("BOTTOMRIGHT", -size * 0.10, size * 0.10)
    f.face = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.face:SetPoint("TOPLEFT", size * 0.10, -size * 0.10)
    f.face:SetPoint("BOTTOMRIGHT", -size * 0.10, size * 0.10)
    f.face:Hide()
    local mask = f.CreateMaskTexture and f:CreateMaskTexture()
    if mask and f.face.AddMaskTexture then
        mask:SetAllPoints(f.face)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        f.face:AddMaskTexture(mask)
    end
    f.ring = f:CreateTexture(nil, "OVERLAY", nil, 0)
    f.ring:SetAllPoints()
    f.ring:SetTexture(T.RING)
    f.badge = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.badge:SetSize(size * 0.40, size * 0.40)
    f.badge:SetPoint("BOTTOMRIGHT", size * 0.02, -size * 0.02)
    f.badge:Hide()
    f.cross = f:CreateTexture(nil, "OVERLAY", nil, 2)
    f.cross:SetPoint("CENTER")
    f.cross:SetSize(size * 1.05, size * 1.05)
    f.cross:SetTexture(T.CROSS)
    f.cross:Hide()
    function f:Set(class, crossed, tint, who)
        local name = type(who) == "table" and who.name or who
        local faces = board.Faces
        local face = false
        if faces and type(name) == "string" then
            -- In sight, they say what they are now; else what came with the entry, else what was seen.
            local unit = faces.Unit(name)
            local race, sex
            if unit then
                faces.Remember(unit)
                race, sex = faces.Get(name)
            end
            if not race and type(who) == "table" then race, sex = board.RaceToken(who.race), board.SexToken(who.sex) end
            if not race then race, sex = faces.Get(name) end
            face = T.RaceFace(self.face, race, sex)
        end
        self.face:SetShown(face)
        self.icon:SetShown(not face)
        if not face then T.ClassIcon(self.icon, class) end
        -- Beside a face, the class goes on its shoulder; small portraits have no room for it.
        local badge = face and size >= 40 and T.ClassFile(class)
        if badge then T.ClassIcon(self.badge, class) end
        self.badge:SetShown(badge and true or false)
        self.cross:SetShown(crossed == true)
        local c = tint or { 1, 1, 1 }
        self.ring:SetVertexColor(c[1], c[2], c[3])
    end
    return f
end

-- A row of `n` stat boxes across `width`, with faint dividers: row[i]:Set(value, caption, sub).
function T.Stats(parent, n, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 54)
    local each = width / n
    for i = 1, n do
        local box = CreateFrame("Frame", nil, row)
        box:SetSize(each, 54)
        box:SetPoint("TOPLEFT", (i - 1) * each, 0)
        box.value = T.Text(box, 19, T.INK, true)
        box.value:SetPoint("TOP", 0, -2)
        box.value:SetJustifyH("CENTER")
        box.caption = T.Text(box, 9, T.FADED)
        box.caption:SetPoint("TOP", box.value, "BOTTOM", 0, -3)
        box.caption:SetJustifyH("CENTER")
        box.sub = T.Text(box, 9, T.FADED)
        box.sub:SetPoint("TOP", box.caption, "BOTTOM", 0, -1)
        box.sub:SetJustifyH("CENTER")
        if i > 1 then
            local line = T.Fill(row, "ARTWORK", 0, T.FADED, 0.35)
            line:SetSize(1, 40)
            line:SetPoint("TOPLEFT", (i - 1) * each, -4)
        end
        function box:Set(value, caption, sub, color)
            self.value:SetText(value or "")
            local c = color or T.INK
            self.value:SetTextColor(c[1], c[2], c[3])
            self.caption:SetText((caption or ""):upper())
            self.sub:SetText(sub or "")
        end
        row[i] = box
    end
    return row
end

-- A red heading over a rule, from `x` to the right edge of `parent`. Returns the heading.
function T.Section(parent, caption)
    local fs = T.Text(parent, 11, T.RED)
    fs:SetText(caption:upper())
    local rule = T.Rule(parent)
    rule:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -14, 0)
    fs.rule = rule
    return fs
end

-- A label and its value on one line; Set(value).
function T.Field(parent, caption, labelWidth, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 16)
    f.label = T.Text(f, 11, T.FADED)
    f.label:SetPoint("TOPLEFT")
    f.label:SetWidth(labelWidth)
    f.label:SetText(caption)
    f.value = T.Para(f, 11, T.INK, width - labelWidth)
    f.value:SetPoint("TOPLEFT", labelWidth, 0)
    function f:Set(value)
        self.value:SetText(value or "")
        self:SetHeight(math.max(16, (self.value:GetStringHeight() or 12) + 4))
    end
    return f
end

----------------------------------------------------------------------
-- A scrolling list of pooled rows
----------------------------------------------------------------------
-- build(row) makes a row's parts once; paint(row, item, selected) fills it. key(item) names an item
-- so the selection survives a refresh; click(item) when a row is chosen. Only the rows in sight
-- are drawn, so a long list (the recipe book) costs no more than a short one.
local SEEN_ROWS = 24   -- rows drawn at least, while the list's height is not known yet
function T.List(parent, rowHeight, build, paint, key, click)
    local scroll = T.Make("ScrollFrame", parent, "UIPanelScrollFrameTemplate")
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    local list = { scroll = scroll, child = child, rows = {}, items = {} }
    scroll:SetScript("OnSizeChanged", function(_, width)
        child:SetWidth(math.max(1, width or 1))
        list:Paint()
    end)
    if scroll.HookScript then scroll:HookScript("OnVerticalScroll", function() list:Paint() end) end
    list.empty = T.Text(child, 12, T.FADED)
    list.empty:SetPoint("TOPLEFT", 8, -10)
    local function row(i)
        local r = list.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, child)
        r:SetHeight(rowHeight)
        local hover = T.Fill(r, "HIGHLIGHT", 0, T.INK, 0.07)
        hover:SetAllPoints()
        r.selected = T.Fill(r, "BACKGROUND", 1, T.RED, 0.10)
        r.selected:SetAllPoints()
        r.bar = T.Fill(r, "ARTWORK", 2, T.RED, 0.9)
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetWidth(3)
        r.line = T.Rule(r, T.FADED, 0.22)
        r.line:SetPoint("BOTTOMLEFT", 6, 0)
        r.line:SetPoint("BOTTOMRIGHT", -6, 0)
        r:SetScript("OnClick", function(self)
            list.selected = key(self.item)
            list:Paint()
            if click then click(self.item) end
        end)
        build(r)
        list.rows[i] = r
        return r
    end
    function list:Paint()
        local n = #self.items
        self.child:SetHeight(math.max(1, n * rowHeight))
        local top = math.floor(math.max(0, self.scroll:GetVerticalScroll() or 0) / rowHeight)
        top = math.min(top, math.max(0, n - 1))
        local seen = math.max(SEEN_ROWS, math.ceil((self.scroll:GetHeight() or 0) / rowHeight) + 1)
        local used = 0
        for index = top + 1, math.min(n, top + seen) do
            used = used + 1
            local r, item = row(used), self.items[index]
            r.item = item
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
            r:SetPoint("TOPRIGHT", 0, -(index - 1) * rowHeight)
            local on = self.selected ~= nil and key(item) == self.selected
            r.selected:SetShown(on)
            r.bar:SetShown(on)
            paint(r, item, on)
            r:Show()
        end
        for i = used + 1, #self.rows do self.rows[i]:Hide() end
        self.empty:SetShown(n == 0)
    end
    -- Shows `items`; `emptyText` when there are none.
    function list:SetItems(items, emptyText)
        self.items = items
        self.empty:SetText(emptyText or "")
        self:Paint()
    end
    function list:Find(k)
        for _, item in ipairs(self.items) do
            if key(item) == k then return item end
        end
    end
    function list:Select(k)
        self.selected = k
        self:Paint()
        return self:Find(k)
    end
    return list
end
