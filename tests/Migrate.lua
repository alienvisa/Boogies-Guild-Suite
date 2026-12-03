-- Run with Lua 5.1 from the repository root. Taking over the data of the addons this one replaces.
local function start(world)
    world.events = {}
    local frame = { RegisterEvent = function() end, UnregisterEvent = function() world.unregistered = true end,
        SetScript = function(_, _, fn) world.fire = fn end }
    world.disabled, world.printed, world.loads = {}, {}, {}
    local env = setmetatable({
        CreateFrame = function() return frame end, SlashCmdList = world.slash or {},
        print = function(t) world.printed[#world.printed + 1] = t end,
        C_AddOns = {
            IsAddOnLoaded = function(name) return world.loaded and world.loaded[name] or false end,
            LoadAddOn = function(name)
                world.loads[#world.loads + 1] = name
                if world.stub and world.stub[name] then world.stub[name](world.env) return true end
                return false, "MISSING"
            end,
            DisableAddOn = function(name) world.disabled[#world.disabled + 1] = name end,
        },
    }, { __index = _G })
    env._G = env
    for k, v in pairs(world.saved or {}) do env[k] = v end
    world.env = env
    setfenv(assert(loadfile("BoogiesGuildSuite/Migrate.lua")), env)("BoogiesGuildSuite", {})
    world.fire(frame, "ADDON_LOADED", "SomethingElse")
    assert(not world.unregistered and #world.loads == 0, "waits for its own saved data")
    world.fire(frame, "ADDON_LOADED", "BoogiesGuildSuite")
    assert(world.unregistered)
    return env
end

-- A new player: nothing to take over.
local w = {}
local env = start(w)
assert(#w.loads == 2 and #w.printed == 0 and #w.disabled == 0 and not env.BoogiesGuildSuiteBounties)

-- From EVIL Rises: the empty addon in its place is loaded for its saved data.
local bounties, orders = { authors = { a = 1 } }, { craftOrders = { 1 } }
w = { stub = { EVILRises = function(e)
    e.EVILRisesDB = { options = { banner = { x = 1 } } }
    e.EVILRisesBounties = { ["7"] = bounties }
    e.EVILRisesCrafting = { ["7"] = orders }
end } }
env = start(w)
assert(env.BoogiesGuildSuiteBounties["7"] == bounties and env.BoogiesGuildSuiteCrafting["7"] == orders)
assert(env.BoogiesGuildSuiteDB.options.banner.x == 1 and env.BoogiesGuildSuiteDB.imported.EVILRises)
assert(not env.BoogiesGuildSuiteDB.imported.ZugAndTheZugs and #w.disabled == 0)

-- Once: what is here now stays, and the old addon is not loaded again.
w = { saved = { BoogiesGuildSuiteDB = { imported = { EVILRises = true } }, EVILRisesBounties = { ["9"] = {} } } }
env = start(w)
assert(not env.BoogiesGuildSuiteBounties and #w.loads == 1 and w.loads[1] == "ZugAndTheZugs")

-- Both still running: what is already here comes first, then EVIL Rises, then the other, and both
-- are switched off.
w = { loaded = { EVILRises = true, ZugAndTheZugs = true }, slash = { EVILRISES = 1, ZUGANDTHEZUGS = 1 }, saved = {
    BoogiesGuildSuiteBounties = { ["1"] = "mine" }, BoogiesGuildSuiteDB = "broken",
    EVILRisesBounties = { ["1"] = "evil", ["2"] = "evil" }, ZugAndTheZugsBounties = { ["2"] = "zug", ["3"] = "zug" },
    ZugAndTheZugsDB = "broken", EVILRisesCrafting = "broken" } }
env = start(w)
local b = env.BoogiesGuildSuiteBounties
assert(b["1"] == "mine" and b["2"] == "evil" and b["3"] == "zug" and #w.loads == 0)
assert(#w.disabled == 2 and w.disabled[1] == "EVILRises" and w.disabled[2] == "ZugAndTheZugs")
assert(#w.printed == 2 and w.printed[1]:find("EVIL Rises") and w.printed[2]:find("/reload"))
assert(env.BoogiesGuildSuiteDB.imported.ZugAndTheZugs)
print("Migrate: new players, the old saved data, once only, and switching the old addons off passed.")
