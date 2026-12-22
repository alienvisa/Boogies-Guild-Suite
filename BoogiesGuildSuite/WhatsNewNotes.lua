local _, addon = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - what each feature release brings, for the What's New window
--
-- A feat: PR adds its lines at the end, one entry per thing a player would notice. Fixes add none:
-- an update that only fixes things shows no window.
--   id       one more than the entry above it; never reused or renumbered.
--   version  the release it ships in, x.y.0: what `python -m scripts.release` prints once the PR
--            is merged (a feat after the last release makes the minor one higher, a "!" the major).
--   title    a few words; text: a sentence or two; open (optional): a /bgs word for "Show me".
-- Every entry starts on its own line as `{ id = N, version = "x.y.z",`: the release script reads
-- them that way, and refuses a feature release with no entries of its version.
----------------------------------------------------------------------
addon.WhatsNewNotes = {
    { id = 1, version = "1.3.0", title = "PvP on the Leaderboard", open = "pvp",
        text = "The Leaderboard ranks World PvP and Battlegrounds as well as dungeons and raids, and a new PvP tab shows how the guild fares in each battleground." },
    { id = 2, version = "1.3.0", title = "Odd Jobs", open = "jobs",
        text = "Ask the guild for a hand with anything: grinding, a dungeon carry, quest help or an escort. Guildmates sign up, and you can pay them gold for their help. Crafting Orders is now called Orders, and Odd Jobs is its new tab." },
    { id = 3, version = "1.3.0", title = "Make the guild window yours",
        text = "Drag the guild window by its edge to move it and by its bottom right corner to size it. Drag a side tab up or down to reorder the tabs." },
    { id = 4, version = "1.3.0", title = "Notifications your way", open = "options",
        text = "Choose whether each notification shows a banner, plays a sound or prints a chat line, and write what it says. In Options, under Notifications." },
    { id = 5, version = "1.3.0", title = "A dark look", open = "options",
        text = "Dim the boards and banners to old leather with cream ink, from Options or with /bgs dark." },
    { id = 6, version = "1.3.0", title = "Message to crafter",
        text = "An order sent to one crafter can carry a message, shown on its own line on their banner." },
    { id = 7, version = "1.3.0", title = "What's New",
        text = "This window. After each feature update it shows what changed since the version you had. Open it again with /bgs news or from Options." },
    { id = 8, version = "1.4.0", title = "Enchanting orders", open = "orders",
        text = "Order an enchant from the guild's enchanters: pick the recipe, choose which of your items it goes on, and say when you are ready to meet. In the trade, Fill trade puts your item in the Will not be traded slot, and the order completes once the enchant is on it." },
    { id = 9, version = "1.5.0", title = "Games", open = "games",
        text = "Play Chess, Mancala and Tic-Tac-Toe with guildmates from the new Games tab, Alliance against Horde, a move at a time. Challenge a guildmate even while they are offline: whoever is online passes it on." },
    { id = 10, version = "1.5.0", title = "Games leaderboard", open = "games",
        text = "Each game keeps every guildmate's wins, losses and draws. See who leads on the game's page, and sort by any column." },
    { id = 11, version = "1.5.0", title = "Employee of the Month", open = "employee",
        text = "Vote each day for the guildmate who did the most for the guild. Whoever has the most votes in a month is Employee of the Month for the next, on the Leaderboard with a hall of fame." },
    { id = 12, version = "1.6.0", title = "Better bug reports", open = "debug",
        text = "The debug log now keeps any Lua errors that come from this addon, and leaves out other addons' errors. If something breaks, type /bgs debug, choose Copy log and paste it into your report." },
}
