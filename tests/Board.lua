-- Run with Lua 5.1 from the repository root. The Bounty Board window, its pages and the bounty
-- banner, over the real board, ledger and PvP memory. Widgets are mocked: any method not listed
-- does nothing.
local function noop() end
local widgets, methods = {}, {}
local function widget(kind, parent)
    local w = setmetatable({ kind = kind, scripts = {}, shown = true, text = "", parent = parent },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:GetScript(k) return self.scripts[k] end
function methods:HookScript(k, fn) self.scripts[k] = fn end
function methods:SetText(t) self.text = t == nil and "" or tostring(t) end
function methods:GetText() return self.text end
function methods:GetNumber() return tonumber(self.text) or 0 end
function methods:SetEnabled(v) self.enabled = v end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v and true or false end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local w = self
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
function methods:SetTexture(t) self.texture, self.portrait = t, nil end
function methods:SetFont() return true end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetScale(s) self.scale = s end
function methods:SetHeight(h) self.height = h end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetHeight() return self.height or 14 end
function methods:GetStringWidth() return #self.text * 6 end
function methods:GetStringHeight() return 12 end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(v) self.level = v end
function methods:GetEffectiveScale() return 1 end
function methods:CreateFontString() return widget("FontString", self) end
function methods:CreateTexture() return widget("Texture", self) end
CreateFrame = function(kind, _, parent) return widget(kind, parent) end
UIParent = widget("Frame")
GameTooltip = setmetatable({ SetText = function(self, t) self.title = t end }, { __index = function() return noop end })
UISpecialFrames = {}
CLASS_ICON_TCOORDS = { ROGUE = { 0.5, 0.75, 0, 0.25 }, WARRIOR = { 0, 0.25, 0, 0.25 }, PRIEST = { 0.5, 0.75, 0.25, 0.5 } }
LOCALIZED_CLASS_NAMES_MALE = { ROGUE = "Rogue", WARRIOR = "Warrior", PRIEST = "Priest" }

local now, timers, chat, target = 2000000000, {}, {}, nil
GetServerTime = function() return now end
GetTime = function() return now end
C_Timer = { NewTicker = noop, After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end }
UnitFullName = function(unit)
    if unit == "player" then return "Anna", "Lemon" end
    if unit == "target" and target then return target.first, target.surname end
end
UnitExists = function(unit) return unit == "player" or (unit == "target" and target ~= nil) end
UnitIsPlayer = UnitExists
UnitIsEnemy = function(_, unit) return unit == "target" and target and target.enemy or false end
UnitIsUnit = function(a, b) return a == b end
UnitClass = function(unit)
    if unit == "target" and target then return target.class, target.class:upper() end
    return "Warrior", "WARRIOR"
end
UnitFactionGroup = function(unit) if unit == "target" and target then return target.faction end return "Alliance" end
UnitGUID = function() return "Player-Anna" end
UnitRace = function(unit)
    if unit == "target" and target then return target.race, target.race end
    if unit == "player" then return "Human", "Human" end
end
UnitSex = function(unit) return unit == "target" and target and target.sex or 2 end
SetPortraitTexture = function(tex, unit) tex.portrait, tex.texture = unit, nil end
local RACES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races"
GetNumGroupMembers = function() return 0 end
IsInGroup, IsInRaid, IsInInstance = function() return false end, function() return false end, function() return false, "none" end
IsInGuild = function() return true end
GetGuildInfo = function() return "Lemons" end
C_Club = { GetGuildClubId = function() return 7 end }
GetRealZoneText = function() return "Felwood" end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) chat[#chat + 1] = text end }

local options = {}
local board = { Options = { Get = function(k) return options[k] end, Set = function(k, v) options[k] = v end, Open = noop },
    SendSheet = noop, Crafting = { Compat = { IsSecret = function() return false end, Coins = function(c) return c .. "c" end } } }
for _, file in ipairs({ "Notify", "Repair", "Bounty", "Bounty/Ledger", "Bounty/PvP", "Bounty/Hunt", "Bounty/Theme", "Bounty/Banner",
    "Bounty/Window", "Bounty/BountiesPage", "Bounty/LeaderboardPage", "Bounty/MemoryPage", "Bounty/StandingPage" }) do
    assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))("BoogiesGuildSuite", board)
end
local W, L, me = board.Window, board.Ledger, "Anna Lemon"

local function shown(w) return w:IsVisible() end
-- The visible widget with this text, or any with it when `anywhere`.
local function find(caption, anywhere)
    for _, w in ipairs(widgets) do
        if w.text == caption and (anywhere or shown(w)) then return w end
    end
end
-- Clicks the visible control with this caption, or the one its caption belongs to.
local function click(caption, mouse)
    local w = assert(find(caption), "no visible " .. caption)
    while w and not w.scripts.OnClick do w = w.parent end
    assert(w, "nothing to click for " .. caption)
    w.scripts.OnClick(w, mouse or "LeftButton")
    return w
end
local function page() return W.pages[W.Current()] end
-- A visible portrait showing a unit's own 2D portrait, or this texture.
local function faceShown(what)
    for _, w in ipairs(widgets) do
        if w.kind == "Texture" and shown(w) and (w.portrait == what or w.texture == what) then return w end
    end
end
local function visibleRows()
    local list = page().list
    local out = {}
    if not list then
        for _, w in ipairs(widgets) do if w.item ~= nil and shown(w) then out[#out + 1] = w end end
        return out
    end
    for _, r in ipairs(list.rows) do if r.shown then out[#out + 1] = r end end
    return out
end

----------------------------------------------------------------------
-- The window and its tabs
----------------------------------------------------------------------
-- The board lives in the guild window: while that cannot show it, it does not open.
board.ShowBountyHost = function() return false end
W.Open()
assert(not W:IsVisible() and W.Current() == nil)
board.ShowBountyHost = nil
local host = CreateFrame("Frame", nil, UIParent)
host:Hide()
W.Attach(host)
W.Attach(CreateFrame("Frame", nil, UIParent))
assert(W.Frame() == host and not W:IsVisible())
W.Open()
assert(W:IsVisible() and W.Current() == "bounties")
for _, label in ipairs({ "Bounties", "Leaderboard", "Memory", "Shame", "Kudos" }) do assert(find(label), label) end
assert(find("No open bounties.") and find("Choose a bounty to see its poster."))

-- Posting from the form.
click("Post a bounty")
local p = page()
assert(find("Post a Bounty") and not find("Choose a bounty to see its poster."))
target = { first = "Mordrek", surname = "Ironhide", class = "Rogue", faction = "Horde", enemy = true, race = "Orc", sex = 2 }
board.MatchName = function() return nil end
click("Use target")
assert(p.target.text == "Mordrek Ironhide" and find("Horde"))
for _, w in ipairs(widgets) do
    if w.kind == "EditBox" and shown(w) and w ~= p.target and w.width == 70 then w.text = "50" end
end
click("Post bounty")
local post = board.Records()[me].posts[1]
assert(post and post.target == "Mordrek Ironhide" and post.copper == 500000 and post.faction == "Horde" and post.class == "Rogue")
-- The new bounty is chosen and its poster shows.
assert(find("Mordrek Ironhide") and find("WANTED") and find("Withdraw"))
-- Its portrait is a face of the target's race, in sight or not; never their 2D portrait.
assert(post.race == "Orc" and post.sex == 2 and faceShown(RACES) and not faceShown("target"))
local targeted = target
target = nil
W:Refresh()
assert(faceShown(RACES) and not faceShown("target"))
target = targeted
assert(#visibleRows() == 1)
-- An empty form says what is missing.
click("Post a bounty")
click("Post bounty")
assert(find("Enter a bounty target name."))
click("Cancel")

----------------------------------------------------------------------
-- A guildmate's kill fulfills it
----------------------------------------------------------------------
assert(L.Import("Tobias Greaves", { rev = now, claims = { { t = "Mordrek Ironhide", p = me, pt = post.time, c = 500000, at = now - 60,
    z = "Felwood", cl = "Rogue", m = "kos", r = "" } }, tot = { n = 1, c = 500000 }, pvp = { k = 3, d = 1, w = board.Week(now), wk = 3, wd = 1, s = 2 } }))
board.Hunt.Settle()
assert(#board.Records()[me].posts == 0 and chat[#chat]:find("You owe them"))
W:Refresh()
assert(find("No open bounties."))
click("FULFILLED")
local r = visibleRows()
assert(#r == 1 and r[1].sub.text:find("Fulfilled by Tobias Greaves"))
-- A banner's click opens that bounty on the board.
local key = L.BountyKey(me, post.time, "Mordrek Ironhide")
click("OPEN")
assert(page().filter == "open")
W.Close()
W.Open("bounties", key)
assert(page().filter == "done" and page().bounty.key == key and find("FULFILLED") and find("Whisper Tobias"))
assert(not find("Withdraw"))
-- Who has paid: the player marks their part sent, and it says so until the killer confirms it.
local function says(pattern)
    for _, w in ipairs(widgets) do
        if type(w.text) == "string" and shown(w) and w.text:find(pattern) then return w end
    end
end
assert(says("not paid") and find("Mark paid"))
click("Mark paid")
assert(says("sent, not yet confirmed") and not find("Mark paid"))
assert(L.Payments(L.Claimed()[key])[1].paid)

-- A guildmate's open bounty: the player adds gold to it, and takes it back.
board.Records()["Tobias Greaves"] = { rev = now, posts = { { target = "Grim Fang", time = now - 30, copper = 100000, reason = "",
    mode = "kos", faction = "Horde", class = "Warrior" } } }
local fang = L.BountyKey("Tobias Greaves", now - 30, "Grim Fang")
W.Open("bounties", fang)
assert(page().bounty and page().bounty.key == fang and find("Add gold") and not find("Take back") and not find("Withdraw"))
click("Add gold")
assert(find("Add") and not find("Add gold"))
local box
for _, w in ipairs(widgets) do if w.kind == "EditBox" and shown(w) and w.width == 50 then box = w end end
box.text = "25"
click("Add")
assert(L.MyBack(fang) == 250000, "backed")
assert(find("Take back"), "take back")
assert(find("Add gold"), "add gold")
assert(says(me), "pot")
-- Where it was last seen, with a button to the map.
L.Saw(fang, 1448, 250, 500, "Felwood")
W:Refresh()
assert(says("Felwood") and find("Map"))
-- The buttons along the bottom keep inside the poster: what does not fit goes on a row above.
assert(page().buttonRows == 1)
methods.GetWidth = function() return 250 end
W:Refresh()
assert(page().buttonRows == 2 and find("Map") and find("Whisper Tobias"))
methods.GetWidth = nil
W:Refresh()
assert(page().buttonRows == 1)
click("Take back")
assert(not L.MyBack(fang) and not find("Take back"))
board.Records()["Tobias Greaves"] = nil
W:Refresh()

-- Withdrawing one's own open bounty.
click("Post a bounty")
p.target.text = "Sable Rook"
for _, w in ipairs(widgets) do
    if w.kind == "EditBox" and shown(w) and w.width == 70 then w.text = "1" end
end
click("Post bounty")
assert(#board.Records()[me].posts == 1 and find("Withdraw"))
click("Withdraw")
assert(#board.Records()[me].posts == 0)

----------------------------------------------------------------------
-- The leaderboard
----------------------------------------------------------------------
click("Leaderboard")
assert(W.Current() == "leaderboard")
r = visibleRows()
assert(#r == 1 and r[1].name.text == "Tobias Greaves" and r[1].k.text == "3" and r[1].n.text == "1")
assert(find("#1 THIS WEEK") and find("2 kills without dying"))
click("ALL TIME")
assert(find("#1 ALL TIME"))

----------------------------------------------------------------------
-- Memory
----------------------------------------------------------------------
board.PvP.Record("kill", { key = "mordrek ironhide", name = "Mordrek Ironhide", class = "Rogue", race = "Orc", level = 60, faction = "Horde" })
board.PvP.Record("death", { key = "vex mora", name = "Vex Mora", class = "Priest" })
board.PvP.Record("death", { key = "vex mora", name = "Vex Mora", class = "Priest" })
click("Memory")
assert(find("YOUR RECORD") and find("Vex Mora") and #visibleRows() == 2)
click("KILLED ME")
r = visibleRows()
assert(#r == 1 and r[1].name.text == "Vex Mora" and r[1].d.text == "2")
r[1].scripts.OnClick(r[1])
assert(find("NEMESIS") and find("Post a bounty"))
click("Post a bounty")
assert(W.Current() == "bounties" and page().target.text == "Vex Mora" and find("Post a Bounty"))
click("Cancel")

----------------------------------------------------------------------
-- Shame and kudos
----------------------------------------------------------------------
click("Shame")
assert(find("Nobody is on the list."))
click("Shame a player")
local s = page()
target = { first = "Grim", surname = "Smith", class = "Warrior", faction = "Alliance", enemy = false, race = "Dwarf", sex = 3 }
click("Use target")
assert(s.target.text == "Grim Smith")
click("Add to shame list")
assert(find("Give a reason."))
s.reason.text = "Ninja looted the chest"
click("Add to shame list")
assert(#L.Notes("shame") == 1 and find("\"Ninja looted the chest\"") and find("Remove"))
assert(L.Notes("shame")[1].note.ra == "Dwarf" and L.Notes("shame")[1].note.sx == 3 and faceShown(RACES))
-- An enemy cannot be put to shame.
click("Shame a player")
target = { first = "Vex", surname = "Mora", class = "Priest", faction = "Horde", enemy = true }
click("Use target")
assert(find("Only players of your own faction."))
click("Cancel")
click("Remove")
assert(#L.Notes("shame") == 0)
click("Kudos")
click("Give kudos")
page().target.text = "Kind Healer"
page().reason.text = "Rezzed us all"
click("Add to kudos list")
assert(#L.Notes("kudos") == 1 and find("KUDOS"))

----------------------------------------------------------------------
-- The bounty banner
----------------------------------------------------------------------
local B = board.BountyBanner
assert(B.Hold() == 3 and B.Scale() == 1)
options.bountyHold = 0
assert(B.Hold() == 1 and B.HOLD_MIN == 1)
options.bountyHold, options.bountyScale = 100, 0.1
assert(B.Hold() == B.HOLD_MAX and B.Scale() == B.SCALE_MIN)
options.bountyHold, options.bountyScale = 5, 1.25
assert(B.Hold() == 5 and B.Scale() == 1.25)
W.Close()
-- The banner from when the bounty was fulfilled is still up: dismissed, the next one shows.
local first = assert(find("YOUR BOUNTY WAS FULFILLED")).parent
assert(find("Tobias Greaves killed Mordrek Ironhide"))
first.scripts.OnClick(first, "RightButton")
assert(not W:IsVisible())
board.Hunt.Notify("nearby", { foe = { key = "sable rook", name = "Sable Rook", class = "Hunter", level = 60 }, copper = 250000,
    posters = { "Tobias Greaves" }, key = key, mode = "camp", count = 1 })
local banner = find("WANTED NEARBY")
assert(banner and banner.parent.scale == 1.25 and chat[#chat]:find("Wanted nearby"))
banner.parent.scripts.OnClick(banner.parent, "RightButton")
assert(not W:IsVisible() and not find("WANTED NEARBY"))
board.Hunt.Notify("claim", { foe = { key = "x", name = "Sable Rook" }, copper = 100, posters = { "A", "B", "C" }, key = key })
local claim = find("BOUNTY FULFILLED")
assert(claim and find("Collect 100c") == nil and find("You killed Sable Rook"))
claim.parent.scripts.OnClick(claim.parent, "LeftButton")
assert(W:IsVisible() and page().bounty.key == key)
-- It holds while the pointer is over it, then fades.
board.Hunt.Notify("owed", { killer = "Tobias Greaves", claim = { t = "Sable Rook", c = 100 }, key = key })
local owed = find("YOUR BOUNTY WAS FULFILLED").parent
owed.scripts.OnEnter()
owed.scripts.OnUpdate(owed, 60)
assert(owed.shown)
owed.scripts.OnLeave()
owed.scripts.OnUpdate(owed, 60)
owed.scripts.OnUpdate(owed, 60)
assert(not owed.shown)
-- Moving it: a stand-in to drag; done with a right-click.
B.Move(true)
assert(B.Moving() and find("Drag me into place"))
find("Drag me into place").parent.scripts.OnClick(find("Drag me into place").parent, "RightButton")
assert(not B.Moving())
B.Reset()
assert(options.bountyHold == nil and options.bountyScale == nil and options.bountyBanner == nil)
-- Chat lines can be switched off.
local lines = #chat
options.bountyChat = false
board.Hunt.Chat("quiet")
assert(#chat == lines)
print("Board: the window, posting, fulfilled bounties, the leaderboard, memory, shame, kudos and the banner passed.")
