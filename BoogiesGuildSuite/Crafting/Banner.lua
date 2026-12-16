local _, addon = ...
local craft = addon.Crafting
local O, Compat = craft.CraftOrders, craft.Compat
local log = addon.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - Craft order banners
--
-- A banner at the top of the screen when a guildmate asks me to craft something ("request"), when
-- an order of mine is completed ("done", with a reminder of the promised tip), and when the other
-- side of an enchant is ready to meet ("ready", with where they are). It stays HOLD
-- seconds and fades; the pointer over it holds it. Left-click opens the order, right-click
-- dismisses it. One at a time; none in combat: they wait for it to end.
-- What it says is the player's to write (Notify.lua), and a request shows the message its author
-- left for me (the order's note), on a line of its own.
-- Odd jobs (Jobs/OddJobs.lua) use it too: "signup" when a guildmate signs up for a job of mine,
-- "jobdone" when a job I helped with is marked done. Those show the kind's icon and the job's
-- title, and a click opens the job.
-- Games (Games/Games.lua) too: "challenge" when a guildmate challenges me, "turn" when it is my move.
-- Those show the game's icon and name, and a click opens the match.
-- Anything else may show one through addon.CardBanner (kind, card): the card brings its icon, its
-- line under the title, what fills the kind's placeholders, its hint and what a click opens; the
-- Employee of the Month (Dungeons/Employee.lua) does, as "employee".
-- The options page moves it: a stand-in is dragged to its place, kept in the "banner" setting as
-- the offset of its center from the screen's.
--
-- It looks like the boards and the bounty banners (Bounty/Theme.lua): parchment in a brass rim,
-- the title in red Morpheus, ink text, and the item's icon framed in its quality's color. The
-- theme loads after this file; the banner is built when it first shows.
----------------------------------------------------------------------
local HOLD, FADE_IN, FADE_OUT = 5, 0.25, 1
local LINGER = 1.5      -- seconds it stays after the pointer leaves
local SETTLE = 1        -- seconds before it shows: the item's name and a traded tip arrive meanwhile
local GAP = 0.4         -- seconds between two banners
local MAX_WAITING = 5
local WIDTH, HEIGHT, MESSAGE_HEIGHT = 380, 104, 122

local T, frame, current, age, paused, moving, dragging
local HINT = "Left-click to open the order  ·  Right-click to dismiss"
local JOB_HINT = "Left-click to open the job  ·  Right-click to dismiss"
local GAME_HINT = "Left-click to open the game  ·  Right-click to dismiss"
local queue = {}
local function color(c, s) return T.Color(c, s) end
local function label(size, c, x, y)
    local f = T.Text(frame, size, c)
    f:SetPoint("TOPLEFT", x, y)
    f:SetPoint("RIGHT", -14, 0)
    return f
end
-- The icon's frame in the item's quality color, ink for common items.
local function rim(quality)
    local c = quality and quality >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    for _, edge in ipairs(frame.rim) do
        if c and c.r then edge:SetColorTexture(c.r, c.g, c.b, 1)
        else edge:SetColorTexture(T.INK[1], T.INK[2], T.INK[3], 0.9) end
    end
end

-- What fills the placeholders of `kind` ("request" or "done") about order `o`, its item named
-- `name`.
local function values(kind, o, name)
    local tip = (o.tip or 0) > 0 and Compat.Coins(o.tip)
    local v = { item = name, count = o.n }
    if kind == "ready" then
        -- The other side of the enchant: the enchanter of my order, or the author of theirs.
        local by = o.who == O:MyKey() and o.cr or o.who
        v.name = by and O.NameOf(by) or "Your guildmate"
        local where = by and O.Where(by) or ""
        v.where = where ~= "" and ("They are" .. where .. ".") or color(T.FADED, "Whisper them to meet up.")
    elseif kind == "done" then
        v.crafter = o.cr and O.NameOf(o.cr) or "The crafter"
        v.tip = not tip and color(T.FADED, "No tip was promised.")
            or o.paid and color(T.GREEN, "Tip paid: " .. tip)
            or color(T.AMBER, "Remember to pay your promised tip: " .. tip)
    else
        v.name = O.NameOf(o.who)
        v.materials = o.mode == "own" and "with your materials" or "and brings the materials"
        v.tip = tip and color(T.AMBER, "Tip: " .. tip) or color(T.FADED, "No tip")
        v.message = o.note or ""
    end
    return v
end

-- What the banner says about an odd job.
local function paintJob()
    local J, N, job, kind = addon.OddJobs, addon.Notify, current.job, current.kind
    frame.hint:SetText(JOB_HINT)
    frame.icon:SetTexture(J.Kind(job.k).icon)
    rim(nil)
    frame.item:SetText(job.t)
    local v = J.Values(kind, current.author, job, current.who)
    frame.title:SetText(N.Text(kind, "title", v):upper())
    frame.who:SetText(N.Text(kind, "line1", v))
    frame.note:SetText(N.Text(kind, "line2", v))
    frame.message:SetText("")
    frame.message:Hide()
    frame:SetHeight(HEIGHT)
end

-- What the banner says about a match.
local function paintGame()
    local G, N, o, kind = addon.Games, addon.Notify, current.match, current.kind
    local def = G.Def(o.g)
    frame.hint:SetText(GAME_HINT)
    frame.icon:SetTexture(def and def.icon or 134400)
    rim(nil)
    frame.item:SetText(def and def.name or o.g)
    local v = G.Values(kind, o)
    frame.title:SetText(N.Text(kind, "title", v):upper())
    frame.who:SetText(N.Text(kind, "line1", v))
    frame.note:SetText(N.Text(kind, "line2", v))
    frame.message:SetText("")
    frame.message:Hide()
    frame:SetHeight(HEIGHT)
end

-- What the banner says about a card.
local function paintCard()
    local N, card, kind = addon.Notify, current.card, current.kind
    frame.hint:SetText(card.hint or "Left-click to open  ·  Right-click to dismiss")
    frame.icon:SetTexture(card.icon or 134400)
    rim(nil)
    frame.item:SetText(card.item or "")
    local v = card.values or {}
    frame.title:SetText(N.Text(kind, "title", v):upper())
    frame.who:SetText(N.Text(kind, "line1", v))
    frame.note:SetText(N.Text(kind, "line2", v))
    frame.message:SetText("")
    frame.message:Hide()
    frame:SetHeight(HEIGHT)
end

-- What the banner says about its order.
local function paint()
    if current.card then return paintCard() end
    if current.job then return paintJob() end
    if current.match then return paintGame() end
    local o, kind = current.o, current.kind
    local N = addon.Notify
    frame.hint:SetText(HINT)
    local name, _, quality, _, _, _, _, _, _, icon = Compat.GetItemInfo(o.item)
    name = name or O.ItemName(o.item)
    local enchant = O.EnchantOf(o.item)
    if enchant then
        icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(enchant)
    elseif not icon then
        icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(o.item)
    end
    frame.icon:SetTexture(icon or 134400)
    rim(quality)
    frame.item:SetText(name .. (o.n > 1 and color(T.FADED, "  x" .. o.n) or ""))
    local v = values(kind, o, name)
    frame.title:SetText(N.Text(kind, "title", v):upper())
    frame.who:SetText(N.Text(kind, "line1", v))
    frame.note:SetText(N.Text(kind, "line2", v))
    -- The author's message to me, in their words.
    local message = kind == "request" and (o.note or ""):match("^%s*(.-)%s*$") or ""
    frame.message:SetText(message ~= "" and ("\"" .. message .. "\"") or "")
    frame.message:SetShown(message ~= "")
    frame:SetHeight(message ~= "" and MESSAGE_HEIGHT or HEIGHT)
end

-- Whether what it says still holds: an order may be withdrawn or taken while the banner waits.
local function holds(entry)
    if entry.preview then return true end
    if entry.card then return not entry.card.holds or entry.card.holds() end
    if entry.match then
        local o = addon.Games.Get(entry.id)
        if not o then return false end
        if entry.kind == "challenge" then return o.st == "invited" end
        return addon.Games.MyTurn(o)
    end
    if entry.job then
        if entry.kind ~= "signup" then return true end
        local _, job = addon.OddJobs.Find(entry.id)
        return job ~= nil and addon.OddJobs.IsOpen(job)
    end
    local o = O:Get(entry.id)
    if not o then return false end
    local state = O.StateOf(o)
    if entry.kind == "done" then return state == "done" end
    if entry.kind == "ready" then return state == "accepted" or state == "mats" end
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
    T = addon.Theme
    frame = CreateFrame("Button", nil, UIParent)
    T.OnLook(function() if current and frame:IsShown() then paint() end end)
    frame:SetSize(WIDTH, HEIGHT)
    position()
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:Hide()
    local back = T.Fill(frame, "BACKGROUND", -8, { 0.16, 0.10, 0.05 })
    back:SetAllPoints()
    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    paper:SetPoint("TOPLEFT", 2, -2)
    paper:SetPoint("BOTTOMRIGHT", -2, 2)
    T.Paper(paper)
    T.Brass(frame, 14)
    -- The crate of the guild window's tab, faint in the corner, as the bounty banner has its splat.
    local crate = frame:CreateTexture(nil, "BORDER")
    crate:SetTexture(132763)
    crate:SetSize(64, 64)
    crate:SetPoint("RIGHT", -10, 2)
    crate:SetDesaturated(true)
    crate:SetVertexColor(0.55, 0.42, 0.28, 0.22)

    local edge = CreateFrame("Frame", nil, frame)
    edge:SetSize(56, 56)
    edge:SetPoint("LEFT", 18, 4)
    frame.icon = edge:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("TOPLEFT", 1, -1)
    frame.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.rim = T.Rim(edge, T.INK, 0.9, "OVERLAY")
    frame.title = T.Text(frame, 15, T.RED, true)
    frame.title:SetPoint("TOPLEFT", 90, -12)
    frame.title:SetPoint("RIGHT", -14, 0)
    frame.item = label(14, T.INK, 90, -32)
    frame.who = label(12, T.INK, 90, -51)
    frame.note = label(12, T.INK, 90, -68)
    frame.message = label(12, T.FADED, 90, -86)
    frame.message:Hide()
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
            if mouse == "RightButton" then craft.MoveBanner(false) end
            return
        end
        local entry = current
        if not entry then return end
        finish()
        if mouse == "RightButton" then return end
        if entry.card then
            if entry.card.open and not entry.preview then entry.card.open() end
        elseif entry.job then
            if addon.ShowJob then addon.ShowJob(entry.id) end
        elseif entry.match then
            if addon.ShowGame and not entry.preview then addon.ShowGame(entry.id) end
        elseif addon.ShowOrder then
            addon.ShowOrder(entry.o.id)
        end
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
                log("Orders", "Banner: %s, %s %s", entry.kind, entry.card and "card" or entry.job and "job" or entry.match and "game" or "order", entry.id)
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

-- kind "request" (someone asks me to craft o), "done" (my order o is completed) or "ready" (the other
-- side of enchant o is ready to meet).
O.uiBanner = function(kind, o)
    if current and current.id == o.id and current.kind == kind then return end
    add({ kind = kind, id = o.id, o = o })
end

-- kind "signup" (`who` signed up for my job) or "jobdone" (a job of `author` I helped with is done).
function addon.JobBanner(kind, author, job, who)
    local key = addon.OddJobs.Key(author, job.id)
    if current and current.id == key and current.kind == kind then return end
    add({ kind = kind, id = key, job = job, author = author, who = who })
end

-- kind "challenge" (a guildmate challenges me to match o) or "turn" (it is my move in o).
function addon.GameBanner(kind, o)
    if current and current.id == o.id and current.kind == kind then return end
    add({ kind = kind, id = o.id, match = o })
end

-- A banner of `kind` about anything: card = { id, icon, item, values, hint, open(), holds() }.
function addon.CardBanner(kind, card)
    if current and current.id == card.id and current.kind == kind then return end
    add({ kind = kind, id = card.id, card = card })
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
        frame.title:SetText("CRAFTING BANNER")
        frame.icon:SetTexture(132763)
        rim(nil)
        frame.item:SetText("Drag me into place")
        frame.who:SetText("Crafting banners will appear here.")
        frame.note:SetText("")
        frame.message:Hide()
        frame:SetHeight(HEIGHT)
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
-- Shows a sample of each banner, or of `kind` alone; the request carries a message. An odd job's
-- kind shows a sample job.
function craft.PreviewBanners(kind)
    local J = addon.OddJobs
    if kind == "employee" and addon.Employee then
        local E = addon.Employee
        local month = E.Month()
        add({ kind = kind, id = "preview/employee", preview = true, card = { icon = "Interface\\Icons\\INV_Misc_Note_02",
            item = E.MonthName(month), values = E.Values({ key = O:MyKey(), votes = 12, month = month, voted = E.Prev(month) }),
            hint = "Left-click to open the Leaderboard  ·  Right-click to dismiss" } })
        return
    end
    if addon.Games and (kind == "challenge" or kind == "turn") then
        local o = { id = "preview/" .. kind, g = "ttt", a = O:MyKey(), b = O:MyKey(), by = O:MyKey(), st = "live", m = {} }
        add({ kind = kind, id = o.id, match = o, preview = true })
        return
    end
    if J and (kind == "signup" or kind == "jobdone") then
        local job = { id = 1, at = GetServerTime(), k = "carry", st = kind == "jobdone" and "done" or "open",
            t = "Carry me through the Deadmines", n = 3, g = 50000, r = "you keep the drops", x = {}, h = {} }
        add({ kind = kind, id = "preview/1", job = job, author = O:MyKey(), who = O:MyKey(), preview = true })
        return
    end
    local o = O:Rows("mine")[1] or O:Rows("guild")[1]
    local sample = { id = o and o.id or "preview", item = o and o.item or 2454, n = o and o.n or 1, mode = "mats", tip = 10000,
        who = O:MyKey(), cr = O:MyKey(), note = "Could you make it before the raid tonight? Thanks!" }
    if kind == "ready" then
        local enchant = { id = "preview/ready", item = -7418, n = 1, mode = "mats", who = O:MyKey(), cr = O:MyKey() }
        add({ kind = "ready", id = enchant.id, o = enchant, preview = true })
        return
    end
    if kind ~= "done" then add({ kind = "request", id = sample.id, o = sample, preview = true }) end
    if kind ~= "request" then add({ kind = "done", id = sample.id, o = sample, preview = true }) end
end
