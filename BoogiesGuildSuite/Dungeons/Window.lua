local _, board = ...
local T = board.Theme
----------------------------------------------------------------------
-- Boogie's Guild Suite - the Leaderboard board: dungeons, raids and PvP
--
-- The guild's progress through dungeons and raids (Progress.lua), on a board like the Bounty
-- Board (Bounty/Window.lua): Leaderboard, PvP, Dungeons, Raids and Employee of the Month
-- (Dungeons/Employee.lua) on the left, Records on the right.
-- It takes over the guild window from its own tab, above the Bounty Board's (GuildWindow.lua
-- hands it a page through Attach, and board.ShowDungeonHost brings that page up).
----------------------------------------------------------------------
local D = board.NewBoard({ name = "the Leaderboard", order = { "progress", "pvp", "dungeons", "raids", "employee", "records" },
    host = "ShowDungeonHost", unhost = "HideDungeonHost" })
board.Dungeons = D

-- The guild roster: name -> { level, class (as shown), classFile, online }.
function D.Roster()
    local out = {}
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return out end
    for i = 1, GetNumGuildMembers() or 0 do
        local full, _, _, level, class, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if type(full) == "string" then
            out[board.Owner(full)] = { level = level, class = class, classFile = classFile, online = online and true or false }
        end
    end
    return out
end

-- "Level 17 dungeon", "Raid".
function D.Kind(entry)
    if entry.raid then return "Raid" end
    return entry.level and ("Level " .. entry.level .. " dungeon") or "Dungeon"
end
-- "Edwin VanCleef", "Shade of the Archmage and Lyn the Ignored".
function D.Bosses(entry)
    local b = entry.bosses
    if #b <= 1 then return b[1] or "" end
    return table.concat(b, ", ", 1, #b - 1) .. " and " .. b[#b]
end

-- A dungeon's emblem in a brass ring, for the lists and cards: badge:Set(entry).
function D.Badge(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetTexture(T.RING)
    f.ring:SetAllPoints()
    f.ring:SetVertexColor(T.BRASS[1], T.BRASS[2], T.BRASS[3])
    function f:Set(entry)
        self.icon:SetTexture(entry.emblem)
    end
    return f
end
-- "Lv 17", "Raid".
function D.Level(entry)
    if entry.raid then return "Raid" end
    return entry.level and ("Lv " .. entry.level) or ""
end

-- What the pages show when the game keeps no statistics, or nobody shared any yet.
function D.EmptyText()
    if not board.Progress.Supported() then return "This client keeps no statistics, so there is nothing to count." end
    if not board.Progress.Sheets() then return "Join a guild to see its progress." end
    return "Nobody has shared their progress yet. It shows as guildmates log in with Boogie's Guild Suite."
end

-- Opening the board reads the player's own statistics, and asks the guild for theirs.
local open = D.Open
function D.Open(key, arg)
    board.Progress.Update()
    board.Progress.Request()
    return open(key, arg)
end
board.Progress.Listen(function() D:Refresh() end)
