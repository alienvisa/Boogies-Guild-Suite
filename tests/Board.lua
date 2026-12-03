-- Run with Lua 5.1 from the repository root. The Bounty Board page.
local function noop() end
local widgets, methods = {}, {}
local function widget(kind)
    local w = setmetatable({ kind = kind, scripts = {}, shown = true, text = "" },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and k ~= "Text" and noop) or nil end })
    if kind == "CheckButton" then w.Text = widget("FontString") end
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:SetText(t) self.text = t end
function methods:GetText() return self.text end
function methods:GetNumber() return tonumber(self.text) or 0 end
function methods:SetEnabled(v) self.enabled = v end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v end
function methods:GetStringHeight() return 10 end
function methods:CreateFontString() local f = widget("FontString"); f.parent = self; return f end
CreateFrame = function(kind, _, parent) local w = widget(kind); w.parent = parent; return w end
GameTooltip = setmetatable({ SetText = function(self, t) self.title = t end }, { __index = function() return noop end })
UnitFactionGroup = function() return "Horde" end
GetGuildInfo = function() return "Lemons" end
local records, others, posted, withdrawn, mayShare = {}, {}, nil, nil, true
local board = { modes = { kos = "Kill on sight" }, Owner = function() return "Anna Lemon" end, Records = function() return records end,
    MatchName = noop, ReadUnit = noop, MayShare = function() return mayShare end, Network = { Bounties = function() return others end } }
function board:Post(...) posted = { ... } end
function board:Withdraw(p) withdrawn = p end
assert(loadfile("BoogiesGuildSuite/Board.lua"))("BoogiesGuildSuite", board)
local page = widget("Frame")
board.Build(page)
local function find(caption)
    for _, w in ipairs(widgets) do if rawget(w, "Text") and w.Text.text == caption then return w end end
    for _, w in ipairs(widgets) do if w.text == caption then return w end end
end
-- What each row says, in order.
local function rows()
    local out = {}
    for _, w in ipairs(widgets) do
        if w.meta and w.shown then out[#out + 1] = w end
    end
    return out
end
local function post(target, time) return { target = target, faction = "Alliance", class = "", mode = "kos", reward = "1g", reason = "", time = time } end

page:List()
assert(#rows() == 0 and find("No open bounties.").shown)
records = { ["Anna Lemon"] = { posts = { post("Mine", 30) } }, ["Bob Lemon"] = { posts = { post("Bobs", 10) } } }
others = { { author = "Dan Lime", guild = "Limes", post = post("Dans", 20), index = 1 },
    { author = "Anna Lemon", guild = "Limes", post = post("Old guild", 5), index = 1 } }
page:Refresh()
local r = rows()
assert(#r == 4 and r[1].title.text:find("Mine") and r[2].title.text:find("Dans") and r[3].title.text:find("Bobs"))
-- Each says who posted it and for which guild; only one's own here can be withdrawn.
assert(r[1].meta.text:find("Posted by Anna Lemon  |cff40ff40<Lemons>|r", 1, true) and r[1].withdraw.shown)
assert(r[2].meta.text:find("Posted by Dan Lime  |cff40ff40<Limes>|r", 1, true) and not r[2].withdraw.shown)
assert(r[3].meta.text:find("<Lemons>") and not r[3].withdraw.shown and not r[4].withdraw.shown)
r[1].withdraw.scripts.OnClick()
assert(withdrawn.target == "Mine")
-- This guild's only, and back.
local filter = find("All guilds")
filter.scripts.OnEnter(filter)
assert(GameTooltip.title == "Showing every guild's bounties")
filter.scripts.OnClick()
assert(filter.text == "My guild" and #rows() == 2)
filter.scripts.OnEnter(filter)
assert(GameTooltip.title == "Showing my guild's bounties")
filter.scripts.OnClick()
assert(filter.text == "All guilds" and #rows() == 4)
-- Two guilds with a poster of the same name keep one order.
others = { { author = "Dan Lime", guild = "Zs", post = post("Z", 20), index = 1 }, { author = "Dan Lime", guild = "As", post = post("A", 20), index = 1 } }
page:Refresh()
r = rows()
assert(r[2].title.text:find("^A ") and r[3].title.text:find("^Z "))
-- A guild whose name is not loaded yet, and no network.
GetGuildInfo, board.Network = noop, nil
page:Refresh()
r = rows()
assert(#r == 2 and r[1].meta.text:find("Posted by Anna Lemon$"))

-- Posting: shared with other guilds unless unticked.
page:Compose()
local share, go = find("Share with other guilds"), find("Post bounty")
assert(share.checked == true)
go.scripts.OnClick()
assert(posted[7] == false)
page:Compose()
share.checked = false
go.scripts.OnClick()
assert(posted[7] == true)
page:Compose()
assert(share.checked == true and share.enabled == true)
-- With the exchange switched off it can only stay in the guild.
mayShare = false
page:Compose()
assert(share.checked == false and share.enabled == false)
go.scripts.OnClick()
assert(posted[7] == true)
mayShare = true
page:Compose()
assert(share.checked == true and share.enabled == true)
print("Board: rows, guild names, the guild filter, withdrawing and sharing passed.")
