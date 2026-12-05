-- Run the guild communication regressions in separate Lua states.
-- The release workflow invokes this file with Lua 5.1 on Ubuntu.
for _, test in ipairs({"AreaRepair", "Board", "Bounties", "CommLimits", "Crafting", "CraftingPage", "DebugLog", "DeliveryBar", "GuildBank", "GuildPrivacy", "Hunt", "LateGuild", "LoginEvents", "MemberGear", "Migrate", "NativeBountyTab", "Options", "OrderBanner", "OrderDelivery", "OrderRepair", "Progress", "SelfModel", "SyncConvergence", "SyncFormats", "VersionReminder"}) do
    assert(os.execute("lua5.1 tests/" .. test .. ".lua") == 0, test .. " failed")
end
