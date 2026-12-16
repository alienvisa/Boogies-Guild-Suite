local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - what the notifications say, and whether they show
--
-- Each notification is a banner (Crafting/Banner.lua, Bounty/Banner.lua) with a title and two
-- lines under it, and a line in the chat. The player may turn each part off, have it play a sound,
-- and write its words in their own, with placeholders the notification fills in: "{name} asks
-- for this" puts the guildmate's name in place of {name}. A placeholder the notification does not
-- know stays as it is written.
--
-- Settings (Options.lua): "notify" = { [kind] = { show, sound, chat, title, line1, line2, text } },
-- only what differs from the defaults below. Before these, "bountyChat" = false turned the bounty
-- lines in the chat off: it still sets their default.
----------------------------------------------------------------------
local Notify = {}
board.Notify = Notify

-- The notifications, in the order the options list them. Each has its defaults and its
-- placeholders ({ key, what it stands for }).
local KINDS = {
    { key = "request", label = "Crafting request", group = "crafting",
        about = "A guildmate sends an order to you.",
        title = "Crafting Request", line1 = "{name} asks for this, {materials}.", line2 = "{tip}",
        text = "{name} asks you to craft {item}.", sound = true,
        fields = { { "name", "who sent it" }, { "item", "the item" }, { "count", "how many" },
            { "materials", "\"and brings the materials\" or \"with your materials\"" }, { "tip", "the tip, or \"No tip\"" },
            { "message", "their message to you" } } },
    { key = "done", label = "Crafting order completed", group = "crafting",
        about = "A crafter finishes an order of yours.",
        title = "Crafting Order Completed", line1 = "{crafter} finished your order.", line2 = "{tip}",
        text = "{crafter} finished your order for {item}.", sound = true,
        fields = { { "crafter", "who crafted it" }, { "item", "the item" }, { "count", "how many" },
            { "tip", "the tip you promised, and whether it is paid" } } },
    { key = "ready", label = "Ready to enchant", group = "crafting",
        about = "Your enchanter, or the guildmate whose item you enchant, is ready to meet.",
        title = "Ready to Meet", line1 = "{name} is ready for the enchant.", line2 = "{where}",
        text = "{name} is ready to meet for {item}{where}.", sound = true,
        fields = { { "name", "who is ready" }, { "item", "the enchant" },
            { "where", "\" in <zone>\", when the guild roster says" } } },
    { key = "signup", label = "Odd job sign-up", group = "jobs",
        about = "A guildmate signs up for an odd job you posted.",
        title = "Odd Job Sign-up", line1 = "{name} signs up to help.", line2 = "{helpers}",
        text = "{name} signed up for your odd job: {job}.", sound = true,
        fields = { { "name", "who signed up" }, { "job", "the job" }, { "helpers", "\"2 of 3 helpers\"" },
            { "kind", "the kind of job" } } },
    { key = "jobdone", label = "Odd job done", group = "jobs",
        about = "A guildmate marks an odd job you helped with done.",
        title = "Odd Job Done", line1 = "{poster} marked it done. Thanks for the help!", line2 = "{reward}",
        text = "{poster} marked {job} done.", sound = false,
        fields = { { "poster", "who posted it" }, { "job", "the job" }, { "reward", "the reward they offered" },
            { "kind", "the kind of job" } } },
    { key = "challenge", label = "Game challenge", group = "games",
        about = "A guildmate challenges you to a game.",
        title = "Game Challenge", line1 = "{name} challenges you.", line2 = "Open it to accept or decline.",
        text = "{name} challenges you to {game}.", sound = true,
        fields = { { "name", "who challenges you" }, { "game", "the game" } } },
    { key = "turn", label = "Your move", group = "games",
        about = "A guildmate makes their move in a game with you.",
        title = "Your Move", line1 = "{name} made their move.", line2 = "",
        text = "{name} moved in {game}. Your turn.", sound = true,
        fields = { { "name", "who moved" }, { "game", "the game" } } },
    { key = "employee", label = "Employee of the Month", group = "guild",
        about = "A new month brings a new Employee of the Month.",
        title = "Employee of the Month", line1 = "{name}, with {votes} in {voted}.", line2 = "Congratulations!",
        text = "{name} is Employee of the Month for {month}, with {votes} in {voted}.", sound = true,
        fields = { { "name", "the employee (\"You\" when it is you)" }, { "month", "the month they are employee of" },
            { "votes", "\"12 votes\"" }, { "voted", "the month of the votes" } } },
    { key = "claim", label = "Bounty fulfilled", group = "bounty",
        about = "You kill a player with a bounty on them.",
        title = "Bounty Fulfilled", line1 = "You killed {target}", line2 = "Collect {gold} from {posters}",
        text = "You killed {target} and fulfilled {bounties}. Collect {gold} from {posters}.", sound = false,
        fields = { { "target", "who you killed" }, { "gold", "what you collect" }, { "posters", "who pays" },
            { "bounties", "\"a bounty\" or \"3 bounties\"" } } },
    { key = "owed", label = "Your bounty was fulfilled", group = "bounty",
        about = "A guildmate fulfills a bounty you posted or added to.",
        title = "Your Bounty Was Fulfilled", line1 = "{killer} killed {target}", line2 = "You owe them {gold}",
        text = "{killer} fulfilled {whose} bounty on {target}{where}. You owe them {gold}{part}.", sound = false,
        fields = { { "killer", "who killed them" }, { "target", "who was killed" }, { "gold", "what you owe" },
            { "whose", "\"your\" or \"the\"" }, { "where", "\" in <zone>\", when known" },
            { "part", "\", your part of it\" when you added to it" } } },
    { key = "nearby", label = "Wanted nearby", group = "bounty",
        about = "A player with a bounty comes into sight.",
        title = "Wanted Nearby", line1 = "{target}  {about}", line2 = "{gold}  ·  {detail}",
        text = "Wanted nearby: {target}{class}, {gold} from {posters}.", sound = false,
        fields = { { "target", "the wanted player" }, { "about", "their level, race and class" },
            { "class", "\" (<class>)\", when known" }, { "gold", "the reward" }, { "posters", "who posted it" },
            { "detail", "the kind of bounty and who posted it, or how many bounties" } } },
}
local BY = {}
for _, def in ipairs(KINDS) do BY[def.key] = def end
Notify.KINDS = KINDS
-- What the player may write, and how long.
Notify.TEXTS = { "title", "line1", "line2", "text" }
Notify.MAX = 160

local function options() return board.Options end
local function settings()
    local o = options()
    local all = o and o.Get("notify")
    if type(all) ~= "table" then return {} end
    return all
end
local function own(kind)
    local s = settings()[kind]
    return type(s) == "table" and s or nil
end

function Notify.Def(kind) return BY[kind] end

-- What `field` of `kind` is until the player changes it.
local function default(def, field)
    if field == "show" then return true end
    if field == "chat" then
        if def.group == "bounty" then return not (options() and options().Get("bountyChat") == false) end
        return true
    end
    return def[field]
end
-- The setting `field` of `kind`: the player's, else its default.
function Notify.Get(kind, field)
    local def = BY[kind]
    if not def then return nil end
    local s = own(kind)
    local v = s and s[field]
    if v ~= nil then return v end
    return default(def, field)
end
-- Sets it; nil, or the default, forgets the player's.
function Notify.Set(kind, field, value)
    local o = options()
    if not (o and BY[kind]) then return end
    if type(value) == "string" then value = value:sub(1, Notify.MAX) end
    if value == default(BY[kind], field) then value = nil end
    local all = o.Get("notify")
    if type(all) ~= "table" then all = {} end
    local s = type(all[kind]) == "table" and all[kind] or {}
    s[field] = value
    all[kind] = next(s) and s or nil
    o.Set("notify", next(all) and all or nil)
end
-- Puts `kind` back as it came.
function Notify.Reset(kind)
    local o = options()
    local all = o and o.Get("notify")
    if type(all) ~= "table" then return end
    all[kind] = nil
    o.Set("notify", next(all) and all or nil)
end
-- Whether the player changed anything of `kind`.
function Notify.Changed(kind) return own(kind) ~= nil end

function Notify.Shows(kind) return Notify.Get(kind, "show") ~= false end
function Notify.Chats(kind) return Notify.Get(kind, "chat") ~= false end
function Notify.Sounds(kind) return Notify.Get(kind, "sound") == true end
-- Plays the notification's sound, when it has one.
function Notify.Sound(kind)
    if Notify.Sounds(kind) and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
end

-- The text `field` ("title", "line1", "line2" or "text") of `kind`, its placeholders filled from
-- `values` ({ [key] = text }). The player's words are kept as written: a "|" of theirs cannot start
-- a color or a link. `paint(words)`, when given, colors each run of their words (not what fills the
-- placeholders, which keeps its own colors).
function Notify.Text(kind, field, values, paint)
    local template = tostring(Notify.Get(kind, field) or "")
    local out, pos = {}, 1
    local function words(s)
        if s == "" then return end
        s = s:gsub("|", "||")
        out[#out + 1] = paint and paint(s) or s
    end
    while true do
        local a, b, key = template:find("{(%w+)}", pos)
        if not a then break end
        local v = values and values[key]
        if v == nil then
            words(template:sub(pos, b))
        else
            words(template:sub(pos, a - 1))
            out[#out + 1] = tostring(v)
        end
        pos = b + 1
    end
    words(template:sub(pos))
    -- A placeholder with nothing to say leaves no spaces at either end.
    return (table.concat(out):gsub("^%s+", ""):gsub("%s+$", ""))
end
