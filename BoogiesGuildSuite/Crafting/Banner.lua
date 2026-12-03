local _, addon = ...
local craft = addon.Crafting
local O, Compat = craft.CraftOrders, craft.Compat
local log = addon.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - Craft order banners
--
-- A banner at the top of the screen when a guildmate asks me to craft something ("request"), and
-- when an order of mine is completed ("done", with a reminder of the promised tip). It stays HOLD
-- seconds and fades; the pointer over it holds it. Left-click opens the order, right-click
-- dismisses it. One at a time; none in combat, when the guild window cannot open: they wait.
-- The options page moves it: a stand-in is dragged to its place, kept in the "banner" setting as
-- the offset of its center from the screen's.
--
-- Colors and textures are the guild's approved theme (0.2.11): brass rim, bronze layer, charcoal
-- rock, gold title on the dark strip.
----------------------------------------------------------------------
local HOLD, FADE_IN, FADE_OUT = 5, 0.25, 1
local LINGER = 1.5      -- seconds it stays after the pointer leaves
local SETTLE = 1        -- seconds before it shows: the item's name and a traded tip arrive meanwhile
local GAP = 0.4         -- seconds between two banners
local MAX_WAITING = 5
local WIDTH, HEIGHT = 370, 104
local THEME = {
    brass = { 0.67, 0.48, 0.23 }, bronze = { 0.42, 0.32, 0.19 }, window = { 0.135, 0.132, 0.106 },
    strip = { 0.045, 0.035, 0.025 }, rim = { 0.86, 0.72, 0.48 }, gold = { 0.94, 0.78, 0.39 },
}
local GOLD, GRAY, GREEN = "ffffd100", "ff9d9d9d", "ff5fe05f"

local frame, current, age, paused, moving, dragging
local HINT = "Left-click to open the order  ·  Right-click to dismiss"
local queue = {}
local function color(hex, s) return "|c" .. hex .. s .. "|r" end
local function fill(parent, layer, level, inset, c)
    local t = parent:CreateTexture(nil, layer, nil, level)
    t:SetPoint("TOPLEFT", inset, -inset)
    t:SetPoint("BOTTOMRIGHT", -inset, inset)
    t:SetColorTexture(c[1], c[2], c[3], 1)
    return t
end
local function label(font, x, y)
    local f = frame:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, y)
    f:SetPoint("TOPRIGHT", -14, y)
    f:SetJustifyH("LEFT")
    f:SetWordWrap(false)
    return f
end

-- What the banner says about its order.
local function paint()
    local o = current.o
    local done = current.kind == "done"
    frame.hint:SetText(HINT)
    frame.title:SetText(done and "Crafting Order Completed" or "Crafting Request")
    local name, _, quality, _, _, _, _, _, _, icon = Compat.GetItemInfo(o.item)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    name = name or O.ItemName(o.item)
    frame.icon:SetTexture(icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(o.item)) or 134400)
    frame.item:SetText((c and c.hex and (c.hex .. name .. "|r") or name) .. (o.n > 1 and color(GRAY, "  x" .. o.n) or ""))
    local tip = (o.tip or 0) > 0 and Compat.Coins(o.tip)
    if done then
        frame.who:SetText(o.cr and (O.NameText(o.cr) .. " finished your order.") or "Your order is finished.")
        frame.note:SetText(not tip and color(GRAY, "No tip was promised.")
            or o.paid and color(GREEN, "Tip paid: " .. tip)
            or color(GOLD, "Remember to pay your promised tip: " .. tip))
    else
        frame.who:SetText(O.NameText(o.who) .. (o.mode == "own" and " asks for this, with your materials."
            or " asks for this, and brings the materials."))
        frame.note:SetText(tip and color(GOLD, "Tip: " .. tip) or color(GRAY, "No tip"))
    end
end

-- Whether what it says still holds: an order may be withdrawn or taken while the banner waits.
local function holds(entry)
    if entry.preview then return true end
    local o = O:Get(entry.id)
    if not o then return false end
    local state = O.StateOf(o)
    if entry.kind == "done" then return state == "done" end
    return state == "open" and o.to == O:MyKey()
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
    if paused then
        age = math.min(age, FADE_IN + HOLD - LINGER)
        frame:SetAlpha(1)
        return
    end
    age = age + elapsed
    if age < FADE_IN then
        frame:SetAlpha(age / FADE_IN)
    elseif age < FADE_IN + HOLD then
        frame:SetAlpha(1)
    elseif age < FADE_IN + HOLD + FADE_OUT then
        frame:SetAlpha(1 - (age - FADE_IN - HOLD) / FADE_OUT)
    else
        finish()
    end
end

local function changed()
    if craft.bannerChanged then craft.bannerChanged() end
end
-- Where it was put, else the top of the screen.
local function position()
    local pos = addon.Options and addon.Options.Get("banner")
    local x, y
    if type(pos) == "table" then x, y = craft.Finite(pos.x), craft.Finite(pos.y) end
    frame:ClearAllPoints()
    if x and y then
        frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -110)
    end
end
local function drop()
    if not dragging then return end
    dragging = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local midX, midY = UIParent:GetCenter()
    if x and midX and not Compat.IsSecret(x, y, midX, midY) and addon.Options then
        addon.Options.Set("banner", { x = math.floor(x - midX + 0.5), y = math.floor(y - midY + 0.5) })
    end
    position()
    changed()
end

local function build()
    frame = CreateFrame("Button", nil, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    position()
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:Hide()
    fill(frame, "BACKGROUND", -8, 0, THEME.brass)
    fill(frame, "BACKGROUND", -7, 1, THEME.bronze)
    fill(frame, "BACKGROUND", -6, 3, THEME.window)
    local grain = fill(frame, "BACKGROUND", -5, 3, THEME.window)
    grain:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
    grain:SetHorizTile(true)
    grain:SetVertTile(true)
    grain:SetVertexColor(0.87, 0.81, 0.72, 0.88)
    local ok, rim = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if ok and rim and rim.SetBackdrop then
        rim:SetFrameLevel(frame:GetFrameLevel())
        rim:SetPoint("TOPLEFT", 1, -1)
        rim:SetPoint("BOTTOMRIGHT", -1, 1)
        rim:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 14 })
        rim:SetBackdropBorderColor(THEME.rim[1], THEME.rim[2], THEME.rim[3], 1)
    end

    -- The dark title strip with a bronze rule beneath it.
    local strip = frame:CreateTexture(nil, "BORDER")
    strip:SetPoint("TOPLEFT", 5, -5)
    strip:SetPoint("TOPRIGHT", -5, -5)
    strip:SetHeight(21)
    strip:SetColorTexture(THEME.strip[1], THEME.strip[2], THEME.strip[3], 0.85)
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", strip, "BOTTOMLEFT")
    rule:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT")
    rule:SetHeight(1)
    rule:SetColorTexture(THEME.bronze[1], THEME.bronze[2], THEME.bronze[3], 1)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("CENTER", strip, "CENTER")
    frame.title:SetTextColor(THEME.gold[1], THEME.gold[2], THEME.gold[3])

    local edge = frame:CreateTexture(nil, "ARTWORK")
    edge:SetSize(46, 46)
    edge:SetPoint("TOPLEFT", 13, -34)
    edge:SetColorTexture(THEME.brass[1], THEME.brass[2], THEME.brass[3], 1)
    frame.icon = frame:CreateTexture(nil, "OVERLAY")
    frame.icon:SetSize(44, 44)
    frame.icon:SetPoint("CENTER", edge, "CENTER")
    frame.item = label("GameFontHighlightLarge", 70, -33)
    frame.who = label("GameFontHighlight", 70, -51)
    frame.note = label("GameFontNormal", 70, -66)
    frame.hint = label("GameFontDisableSmall", 14, -86)
    frame.hint:SetJustifyH("CENTER")
    local glow = frame:CreateTexture(nil, "HIGHLIGHT")
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    glow:SetColorTexture(1, 0.83, 0.49, 0.10)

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
            if mouse == "RightButton" then craft.MoveBanner(false) end
            return
        end
        local entry = current
        if not entry then return end
        finish()
        if mouse ~= "RightButton" and addon.ShowOrder then addon.ShowOrder(entry.o.id) end
    end)
    frame:SetScript("OnEnter", function() paused = true end)
    frame:SetScript("OnLeave", function() paused = false end)
    frame:SetScript("OnUpdate", update)
    -- The item's name may arrive while the banner shows.
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then pump() elseif current then paint() end
    end)
end

-- Shows the next banner waiting, unless one shows or I am in combat.
pump = function()
    if not frame then build() end
    if current or moving or (InCombatLockdown and InCombatLockdown()) then return end
    local at = GetTime()
    for i, entry in ipairs(queue) do
        if entry.ready <= at then
            table.remove(queue, i)
            if holds(entry) then
                current, age, paused = entry, 0, false
                paint()
                frame:SetAlpha(0)
                frame:Show()
                log("Orders", "Banner: %s, order %s", entry.kind, entry.id)
                return
            end
            return pump()
        end
    end
end

local function add(entry)
    for i, other in ipairs(queue) do
        if other.id == entry.id and other.kind == entry.kind then table.remove(queue, i) break end
    end
    if #queue >= MAX_WAITING then table.remove(queue, 1) end
    entry.ready = GetTime() + SETTLE
    queue[#queue + 1] = entry
    C_Timer.After(SETTLE + 0.05, function() pump() end)
end

-- kind "request" (someone asks me to craft o) or "done" (my order o is completed).
O.uiBanner = function(kind, o)
    if current and current.id == o.id and current.kind == kind then return end
    add({ kind = kind, id = o.id, o = o })
end

-- Moving it: a stand-in shows until the player is done; banners wait meanwhile.
function craft.BannerMoving() return moving == true end
function craft.MoveBanner(on)
    on = on and true or false
    if on == craft.BannerMoving() then return end
    if not frame then build() end
    moving = on
    if on then
        if current then
            table.insert(queue, 1, current)
            current = nil
        end
        frame.title:SetText("Crafting Banner")
        frame.icon:SetTexture(132763)
        frame.item:SetText("Drag me into place")
        frame.who:SetText("Crafting banners will appear here.")
        frame.note:SetText("")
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
    log("Orders", on and "Moving the banner" or "Banner moved")
    changed()
end
function craft.ResetBanner()
    if addon.Options then addon.Options.Set("banner", nil) end
    if frame then
        if dragging then
            dragging = false
            frame:StopMovingOrSizing()
        end
        position()
    end
    changed()
end

-- Both banners as they look (/bgs banner), from the newest order this client knows.
function craft.PreviewBanners()
    local o = O:Rows("mine")[1] or O:Rows("guild")[1]
    local sample = { id = o and o.id or "preview", item = o and o.item or 2454, n = o and o.n or 1, mode = "mats", tip = 10000,
        who = O:MyKey(), cr = O:MyKey() }
    add({ kind = "request", id = sample.id, o = sample, preview = true })
    add({ kind = "done", id = sample.id, o = sample, preview = true })
end
