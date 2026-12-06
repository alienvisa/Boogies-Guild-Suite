local _, board = ...
local log = board.Log or function() end
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - bounty banners
--
-- A wanted-poster banner when the player fulfills a bounty ("claim"), when a guildmate fulfills
-- one of theirs ("owed"), and when an enemy player with a bounty comes into sight ("nearby").
-- Left-click opens that bounty on the board, right-click dismisses it. It shows for the time set
-- in the options and fades; the pointer over it holds it. One at a time, MAX_WAITING more queued.
-- Unlike the craft banners these show in combat too; there the board opens in a guild window
-- already open.
--
-- Settings (Options.lua): "bountyBanner" = { x, y } offset of its center from the screen's,
-- "bountyScale" its size, "bountyHold" seconds on screen.
----------------------------------------------------------------------
local FADE_IN, FADE_OUT, LINGER, GAP, MAX_WAITING = 0.25, 1, 1.5, 0.4, 5
local WIDTH, HEIGHT = 380, 104
local SCALE_MIN, SCALE_MAX, HOLD_MIN, HOLD_MAX = 0.6, 1.6, 1, 30
local DEFAULT_SCALE, DEFAULT_HOLD = 1, 3
local HINT = "Left-click to open  ·  Right-click to dismiss"
local TITLES = { claim = "Bounty Fulfilled", owed = "Your Bounty Was Fulfilled", nearby = "Wanted Nearby" }

local Banner = { SCALE_MIN = SCALE_MIN, SCALE_MAX = SCALE_MAX, HOLD_MIN = HOLD_MIN, HOLD_MAX = HOLD_MAX }
board.BountyBanner = Banner

local frame, current, age, paused, moving, dragging
local queue = {}

local function option(key) return board.Options and board.Options.Get(key) end
local function clamp(v, lo, hi, default)
    v = tonumber(v)
    if not v or v ~= v then return default end
    return math.max(lo, math.min(hi, v))
end
function Banner.Scale() return clamp(option("bountyScale"), SCALE_MIN, SCALE_MAX, DEFAULT_SCALE) end
function Banner.Hold() return clamp(option("bountyHold"), HOLD_MIN, HOLD_MAX, DEFAULT_HOLD) end
local function changed() if Banner.changed then Banner.changed() end end

local function names(list)
    if #list <= 2 then return table.concat(list, " and ") end
    return list[1] .. ", " .. list[2] .. " and " .. (#list - 2) .. " more"
end
-- What the banner says.
local function paint()
    local e, info = current, current.info
    frame.title:SetText(TITLES[e.kind]:upper())
    frame.hint:SetText(HINT)
    if e.kind == "claim" then
        frame.portrait:Set(info.foe.class, true, nil, info.foe.name)
        frame.name:SetText("You killed " .. info.foe.name)
        frame.note:SetText("Collect " .. T.Coins(info.copper) .. T.Color(T.INK, " from " .. names(info.posters)))
    elseif e.kind == "owed" then
        frame.portrait:Set(info.claim.cl, true, nil, { name = info.claim.t, race = info.claim.ra, sex = info.claim.sx })
        frame.name:SetText(info.killer .. " killed " .. info.claim.t)
        frame.note:SetText("You owe them " .. T.Coins(info.claim.c))
    else
        frame.portrait:Set(info.foe.class, false, nil, info.foe.name)
        local who = info.foe.name
        local about = {}
        for _, part in ipairs({ info.foe.level and ("Level " .. info.foe.level) or false, info.foe.race or false, info.foe.class or false }) do
            if part then about[#about + 1] = part end
        end
        frame.name:SetText(who .. (#about > 0 and T.Color(T.FADED, "  " .. table.concat(about, " ")) or ""))
        frame.note:SetText(T.Coins(info.copper) .. T.Color(T.INK, (info.count or 1) > 1 and ("  ·  " .. info.count .. " bounties")
            or ("  ·  " .. (board.modes[info.mode] or "") .. "  ·  from " .. names(info.posters))))
    end
end

local pump
local function finish()
    if not current then return end
    current = nil
    frame:Hide()
    C_Timer.After(GAP, function() pump() end)
end
local function update(_, elapsed)
    if not current then return end
    local hold = Banner.Hold()
    if paused then
        age = math.min(age, math.max(FADE_IN, FADE_IN + hold - LINGER))
        frame:SetAlpha(1)
        return
    end
    age = age + elapsed
    if age < FADE_IN then
        frame:SetAlpha(age / FADE_IN)
    elseif age < FADE_IN + hold then
        frame:SetAlpha(1)
    elseif age < FADE_IN + hold + FADE_OUT then
        frame:SetAlpha(1 - (age - FADE_IN - hold) / FADE_OUT)
    else
        finish()
    end
end

-- Where it was put, else near the top of the screen below the craft banners; and its size.
local function place()
    local pos = option("bountyBanner")
    local x, y
    if type(pos) == "table" then x, y = tonumber(pos.x), tonumber(pos.y) end
    local scale = Banner.Scale()
    frame:SetScale(scale)
    frame:ClearAllPoints()
    if x and y then
        frame:SetPoint("CENTER", UIParent, "CENTER", x / scale, y / scale)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -240 / scale)
    end
end
Banner.Place = function() if frame then place() end end
local function drop()
    if not dragging then return end
    dragging = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local midX, midY = UIParent:GetCenter()
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local compat = board.Crafting and board.Crafting.Compat
    if x and midX and not (compat and compat.IsSecret(x, y, midX, midY)) and board.Options then
        board.Options.Set("bountyBanner", { x = math.floor(x * scale - midX + 0.5), y = math.floor(y * scale - midY + 0.5) })
    end
    place()
    changed()
end

local function build()
    frame = CreateFrame("Button", nil, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:Hide()
    place()
    local back = T.Fill(frame, "BACKGROUND", -8, { 0.16, 0.10, 0.05 })
    back:SetAllPoints()
    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    paper:SetPoint("TOPLEFT", 2, -2)
    paper:SetPoint("BOTTOMRIGHT", -2, 2)
    paper:SetTexture(T.PARCHMENT)
    T.Brass(frame, 14)
    local splat = frame:CreateTexture(nil, "BORDER")
    splat:SetTexture(T.SPLAT)
    splat:SetSize(110, 110)
    splat:SetPoint("RIGHT", 18, -8)
    splat:SetAlpha(0.28)

    frame.portrait = T.Portrait(frame, 64)
    frame.portrait:SetPoint("LEFT", 14, 4)
    frame.title = T.Text(frame, 15, T.RED, true)
    frame.title:SetPoint("TOPLEFT", 90, -12)
    frame.title:SetPoint("RIGHT", -14, 0)
    frame.name = T.Text(frame, 14, T.INK)
    frame.name:SetPoint("TOPLEFT", 90, -34)
    frame.name:SetPoint("RIGHT", -14, 0)
    frame.note = T.Text(frame, 12, T.INK)
    frame.note:SetPoint("TOPLEFT", 90, -55)
    frame.note:SetPoint("RIGHT", -14, 0)
    frame.hint = T.Text(frame, 9, T.FADED)
    frame.hint:SetPoint("BOTTOM", 0, 9)
    frame.hint:SetJustifyH("CENTER")
    local glow = T.Fill(frame, "HIGHLIGHT", 0, { 1, 0.9, 0.6 }, 0.10)
    glow:SetAllPoints()

    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetMovable(true)
    frame:SetScript("OnDragStart", function()
        if not moving then return end
        dragging = true
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", drop)
    frame:SetScript("OnClick", function(_, mouse)
        if moving then
            if mouse == "RightButton" then Banner.Move(false) end
            return
        end
        local entry = current
        if not entry then return end
        finish()
        if mouse ~= "RightButton" and board.Window and entry.info.key then
            board.Window.Open("bounties", entry.info.key)
        end
    end)
    frame:SetScript("OnEnter", function() paused = true end)
    frame:SetScript("OnLeave", function() paused = false end)
    frame:SetScript("OnUpdate", update)
end

pump = function()
    if not frame then build() end
    if current or moving then return end
    local entry = table.remove(queue, 1)
    if not entry then return end
    current, age, paused = entry, 0, false
    place()
    paint()
    frame:SetAlpha(0)
    frame:Show()
    log("Hunt", "Banner: %s", entry.kind)
end

-- Shows a banner of `kind` (claim, owed or nearby) with what Hunt.Notify was given.
function Banner.Show(kind, info)
    if not TITLES[kind] then return end
    if current and current.kind == kind and current.info.key == info.key then return end
    for i, other in ipairs(queue) do
        if other.kind == kind and other.info.key == info.key then table.remove(queue, i) break end
    end
    if #queue >= MAX_WAITING then table.remove(queue, 1) end
    queue[#queue + 1] = { kind = kind, info = info }
    pump()
end
if board.Hunt then board.Hunt.Banner = Banner.Show end

-- Moving it: a stand-in shows until the player is done; banners wait meanwhile.
function Banner.Moving() return moving == true end
function Banner.Move(on)
    on = on and true or false
    if on == Banner.Moving() then return end
    if not frame then build() end
    moving = on
    if on then
        if current then
            table.insert(queue, 1, current)
            current = nil
        end
        place()
        frame.portrait:Set(nil, false)
        frame.title:SetText("BOUNTY BANNER")
        frame.name:SetText("Drag me into place")
        frame.note:SetText("Bounty banners will appear here, at this size.")
        frame.hint:SetText("Drag to move  ·  Right-click when done")
        frame:SetFrameStrata("FULLSCREEN_DIALOG")   -- over the options window
        frame:RegisterForDrag("LeftButton")
        frame:SetAlpha(1)
        frame:Show()
    else
        drop()
        frame:RegisterForDrag()
        frame:SetFrameStrata("DIALOG")
        frame:Hide()
        C_Timer.After(GAP, function() pump() end)
    end
    log("Hunt", on and "Moving the bounty banner" or "Bounty banner moved")
    changed()
end
function Banner.Reset()
    if board.Options then
        board.Options.Set("bountyBanner", nil)
        board.Options.Set("bountyScale", nil)
        board.Options.Set("bountyHold", nil)
    end
    if frame then
        if dragging then
            dragging = false
            frame:StopMovingOrSizing()
        end
        place()
    end
    changed()
end
-- Each banner as it looks (/bgs banner, and the options' Preview).
function Banner.Preview()
    local foe = { key = "preview", name = "Mordrek Ironhide", class = "Rogue", race = "Orc", level = 60 }
    Banner.Show("nearby", { foe = foe, copper = 850000, posters = { board.Owner() or "You" }, mode = "kos", count = 1 })
    Banner.Show("claim", { foe = foe, copper = 850000, posters = { "Brannoc Ashford", "Tobias Greaves" } })
    Banner.Show("owed", { killer = "Tobias Greaves", claim = { t = "Mordrek Ironhide", c = 500000, cl = "Rogue" } })
end
