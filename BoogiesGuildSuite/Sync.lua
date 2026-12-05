local _, board = ...
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
local AREA = "bounty"
-- The shared repair loop (Repair.lua): every member announces its sheet's revision each minute;
-- a guildmate holding an older one asks the author, again each minute while still behind and
-- ASK_TIMES times at most per revision, and the author answers everyone who asked within
-- GATHER seconds at once: by whisper to one, or to the whole guild for several.
local ASK_TIMES, GATHER = 5, 3
-- Version 2 passes on the sheets of guildmates who are away (Repair.Relay).
local VERSION = 2
-- A message as the debug log names it.
local function describe(kind, payload)
    if kind == "hello" then return "hello (asks for revisions)" end
    if kind == "digest" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.r) == "table" and payload.r or {}) do n = n + 1 end
        return "digest of " .. n .. " sheets"
    end
    if kind == "fetch" and type(payload) == "table" then return "fetch " .. #payload .. " sheets" end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s sheet" end
    if kind == "revision" then return "revision " .. tostring(payload) end
    if kind == "get" then return "get sheet of " .. tostring(payload) end
    if kind == "sheet" and type(payload) == "table" then
        return string.format("sheet rev %s, %d posts", tostring(payload.rev),
            type(payload.posts) == "table" and #payload.posts or 0)
    end
    return tostring(kind)
end
local function send(kind, payload, target)
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Bounty", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end
local function ownSheet()
    local data = board.Records()
    return data and data[board.Owner()]
end
function board.SendSheet(sheet)
    send("sheet", sheet)
end
local function announce()
    local sheet = ownSheet()
    if sheet then send("revision", sheet.rev) end
end
local scheduled = {}
local function once(kind, fn)
    local guild = board.GuildID()
    if not guild or scheduled[kind] == guild then return end
    scheduled[kind] = guild
    C_Timer.After(0.5 + math.random(), function()
        if scheduled[kind] ~= guild then return end
        scheduled[kind] = nil
        if board.GuildID() == guild then fn() end
    end)
end
function board.Request()
    once("hello", function() send("hello", false) end)
end
local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = ownSheet()
    if sheet then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return board.Records() end,
    import = function(author, sheet) return board.Import({ authors = board.Records() }, author, sheet) end,
    stored = function(author, from)
        log("Bounty", "Stored %s's sheet, passed on by %s", author, from)
        board.Update()
    end,
    reissue = function(rev)
        local sheet = ownSheet()
        if not sheet then return end
        sheet.rev = math.max(math.floor(GetServerTime()), rev + 1)
        log("Bounty", "Own sheet put out again above revision %d heard of it", rev)
        send("sheet", sheet)
    end })
-- Comm has checked the channel, the guild and the size, and that the sender is a guildmate.
local function receive(kind, payload, sender, info)
    local author = board.Owner(sender)
    logSync("in", "Bounty", "%s from %s  ·  %d bytes", describe(kind, payload), sender, info.bytes)
    local data = board.Records()
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (data[author] and data[author].rev or 0)
        and asker:Want(author, "sheet", payload) then
        once("get:" .. author, function()
            if not data[author] or data[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == board.Owner() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if board.Import({authors=data}, author, payload) then
            log("Bounty", "Stored %s's sheet", author)
            board.Update()
        else
            log("Bounty", "Ignored %s's sheet: older than the one held, or invalid", author)
        end
    end
end
board.Comm:Register(AREA, { label = "Bounty", priority = "NORMAL", maxBytes = 32000, legacy = "bounty", version = VERSION,
    handle = receive })
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function()
    board.Update()
    board.Request()
end)
C_Timer.NewTicker(60, function() board.Update(); announce() end)
