local ADDON, addon = ...
local log = function(...) if addon.Log then addon.Log(...) end end
----------------------------------------------------------------------
-- Boogie's Guild Suite - data from the addons it replaces
--
-- EVIL Rises and Zug and The Zugs became this addon. Their saved bounties, crafting data and
-- options are taken over once each, when this addon first loads: an old copy that is still
-- installed is loaded here for its saved data. A copy of either that still runs would do
-- everything twice, so it is switched off.
----------------------------------------------------------------------
local OLD = {
    { name = "EVILRises", title = "EVIL Rises", slash = "EVILRISES" },
    { name = "ZugAndTheZugs", title = "Zug and The Zugs", slash = "ZUGANDTHEZUGS" },
}

-- Copies the entries of `from` that `to` lacks.
local function fill(to, from)
    if type(from) ~= "table" then return to end
    to = type(to) == "table" and to or {}
    for key, value in pairs(from) do
        if to[key] == nil then to[key] = value end
    end
    return to
end

local function take(old)
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local db = BoogiesGuildSuiteDB
    if type(db.imported) ~= "table" then db.imported = {} end
    if db.imported[old.name] then return end
    local settings, bounties, crafting = _G[old.name .. "DB"], _G[old.name .. "Bounties"], _G[old.name .. "Crafting"]
    if settings == nil and bounties == nil and crafting == nil then return end
    BoogiesGuildSuiteBounties = fill(BoogiesGuildSuiteBounties, bounties)
    BoogiesGuildSuiteCrafting = fill(BoogiesGuildSuiteCrafting, crafting)
    db.options = fill(db.options, type(settings) == "table" and settings.options or nil)
    db.imported[old.name] = true
    log("Addon", "Took over the saved data of %s", old.title)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    -- No saved data at all: a new install (WhatsNew.lua shows it no news).
    addon.FreshInstall = BoogiesGuildSuiteDB == nil and BoogiesGuildSuiteBounties == nil and BoogiesGuildSuiteCrafting == nil
    local api = C_AddOns or {}
    for _, old in ipairs(OLD) do
        local done = type(BoogiesGuildSuiteDB) == "table" and type(BoogiesGuildSuiteDB.imported) == "table"
            and BoogiesGuildSuiteDB.imported[old.name]
        if not done and api.LoadAddOn and api.IsAddOnLoaded and not api.IsAddOnLoaded(old.name) then
            pcall(api.LoadAddOn, old.name)
        end
        take(old)
        if SlashCmdList and SlashCmdList[old.slash] and api.DisableAddOn then
            pcall(api.DisableAddOn, old.name)
            log("Addon", "%s is still running: switched off from the next reload", old.title)
            print("|cffc2d65e[Boogie's Guild Suite]|r This addon replaces " .. old.title
                .. ", which is now switched off. Type /reload to finish.")
        end
    end
end)
