local _, addon = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite update reminder
--
-- Every sync message carries the sender's addon version. When a guildmate runs a newer
-- version than this copy, the player sees a reminder in their chat frame FIRST_DELAY seconds
-- later, then every REMIND_EVERY seconds while this copy stays out of date. The short wait lets
-- a login hear everyone, so the first reminder names the newest version. Only this player sees
-- it; nothing is sent to anyone.
----------------------------------------------------------------------
local FIRST_DELAY, REMIND_EVERY = 10, 30 * 60
local log = addon.Log or function() end

-- { major, minor, patch, pre = true for a beta or alpha } for a version such as "0.8.1" or
-- "0.9.0-beta.2", or nil. Each number is at most three digits, so a guildmate cannot claim a
-- version that keeps everyone else out of date for good.
local function parse(v)
    if type(v) ~= "string" then return nil end
    local a, b, c, rest = v:match("^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)(.*)$")
    if not a then return nil end
    local pre = rest ~= "" or nil
    if pre and not (rest:match("^%-beta%.%d%d?%d?$") or rest:match("^%-alpha%.%d%d?%d?$")) then return nil end
    return { tonumber(a), tonumber(b), tonumber(c), pre = pre }
end

-- A release is newer than the betas and alphas that led to it.
local function newer(x, y)
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] > y[i] end
    end
    return y.pre == true and not x.pre
end

-- The version the release wrote here, as it writes it into the TOC (scripts/package_release.py).
-- The client reads the TOC only when the game starts: after an update and a /reload, the TOC still
-- says the version before, while this file, run again, says the new one.
addon.STAMPED = "@project-version@"

-- A version as written, without the tag's "v", or nil when there is none (the packager's token).
local function written(v)
    if type(v) ~= "string" or v == "" or v:find("@", 1, true) then return nil end
    return (v:gsub("^v(%d)", "%1"))
end
-- The version in the TOC, as the client read it when the game started.
function addon.TocVersion()
    return written(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("BoogiesGuildSuite", "Version"))
end
-- This copy's version: the one stamped in this file, else the TOC's; nil when the copy was not
-- packaged.
function addon.Version()
    return written(addon.STAMPED) or addon.TocVersion()
end
-- Whether the addon was updated while the game ran: the client still has the TOC from before, so
-- files the update added are not loaded until the game restarts.
function addon.NeedsRestart()
    local stamped, toc = written(addon.STAMPED), addon.TocVersion()
    return stamped ~= nil and toc ~= nil and stamped ~= toc
end

local latest, started
local function remind()
    local mine, seen = parse(addon.Version()), parse(latest)
    if not (mine and seen and newer(seen, mine)) then return end
    print(string.format("|cffffd100Boogie's Guild Suite:|r version %s is out, and you have %s. Update to get the latest features and fixes.",
        latest, addon.Version()))
    log("Version", "Reminded the player: %s is out, this copy is %s", latest, addon.Version())
end

-- A guildmate's message said which version they run.
function addon.NoteVersion(sender, version)
    local seen, mine = parse(version), parse(addon.Version())
    -- Betas and alphas are opt-in: only a release is worth a reminder.
    if not (seen and mine and not seen.pre and newer(seen, mine)) then return end
    if latest and not newer(seen, parse(latest)) then return end
    latest = version
    log("Version", "%s runs Boogie's Guild Suite %s, newer than this copy (%s)", tostring(sender), version, addon.Version())
    if not started then
        started = true
        C_Timer.After(FIRST_DELAY, function()
            remind()
            C_Timer.NewTicker(REMIND_EVERY, remind)
        end)
    end
end
