<p align="center">
  <img src="art/bgs-wordmark.png" alt="BGS: Boogie's Guild Suite" width="520">
</p>

# 

A guild addon for WoW Forever, for any guild. It adds a Leaderboard of dungeons, raids and PvP, a Bounty Board, an Orders board for crafting orders and odd jobs, a Guild Bank you can browse from anywhere, and member profiles to the standard Guild & Communities window. You can move, size and reorder the window to suit you, and every board opens in combat too.

## Leaderboard

Select the dragon's head below the built-in tabs on the right of the guild window, or type `/bgs leaderboard` (or `/bgs dungeons`). The board has the same two parchment panels as the Bounty Board, with **Leaderboard**, **PvP**, **Dungeons** and **Raids** on the left and **Records** on the right. `/bgs pvp` opens it on **PvP**. Each dungeon, raid and battleground has its own emblem.

A dungeon or raid counts as cleared when you kill its end boss. The counts come from the game's own statistics, so nothing has to be switched on: your kills before you installed the addon count too. Each tab shows **All time** or **This week**; the week starts again on Monday at 00:00 UTC.

- **Leaderboard** has three rankings, chosen above the list:
  - **Dungeons & Raids** ranks guildmates by the dungeons they cleared, then the raids, then their end-boss kills, with their deaths in dungeons and raids. Select a member to see their totals and every dungeon and raid, ticked off as they cleared it and with how many times.
  - **World PvP** ranks them by their honorable kills outside battlegrounds, then their killing blows on enemy players (not creatures), then the fewest deaths to the other faction. Select a member for their kills per death, duels won and lost, all their PvP kills, and the bounties they fulfilled.
  - **Battlegrounds** ranks them by their victories, then their honorable kills and killing blows there. Select a member for their win rate and each battleground: battles won and played, kills, and the flags, bases and towers they took or held.
- **PvP** lists the open world and each battleground, with how many guildmates fought there and the guild's honorable kills. Select one for the guild's totals there (kills and duels in the open world; victories, win rate, and flags, bases and towers in a battleground) and who fought there, best first. Select a name to open them on the leaderboard.
- **Dungeons** and **Raids** list every instance in level order, with how many guildmates cleared it and how often its end boss died. Select one for its end bosses and who in the guild cleared it, most kills first.
- **Records** shows the guild's totals and its six titles, each held by whoever has the most: **Dungeon Veteran** (dungeons cleared), **Boss Hunter** (end bosses slain), **Raider** (raid bosses slain), **Regular** (dungeons entered), **Cannon Fodder** (deaths), and **Unbroken**, for the fewest deaths per dungeon among those who entered at least ten.

Only guildmates running the addon appear, since the game shows another player's statistics only to someone inspecting them up close. Members who left the guild or haven't been online for 60 days are left off.

## Bounty Board

Select the skull icon below the Leaderboard tab on the right of the guild window, or type `/bgs`. The board has two parchment panels, a list on the left and the chosen entry on the right, with tabs below: **Bounties**, **Leaderboard** and **Memory** on the left, **Shame** and **Kudos** on the right, and an options cog between them.

Everything on the board stays inside your guild.

### Bounties

Choose **Post a bounty** and enter a character name, use your current target, or right-click a player portrait and choose **Create bounty**. Choose a faction, select **Kill on sight**, **Camp**, or both, and set the gold, silver, and copper reward. Add a reason if you want to tell the story. Filter the list to **Open** bounties, your own (**Mine**), or **Fulfilled** ones. Open bounties run out seven days after posting, and posters can withdraw their own.

Each bounty shows as a wanted poster: the reward, who posted it, who added gold to it, where its target was last seen, and your own record against them.

- **Add gold** puts some of your gold toward a guildmate's open bounty. **Take back** withdraws it while the bounty is still open.
- **Last seen** shows where a guildmate last spotted the target. **Map** puts a waypoint there and opens the map.
- **Whisper** opens a whisper to the poster.

A bounty is fulfilled by itself when a guildmate gets the killing blow on its target in world PvP. The poster is crossed out, and banners tell the killer whom to collect from and tell the poster and each backer what they owe. **Payments** lists who has paid: payers choose **Mark paid**, and the killer confirms with **Got it**. At a mailbox you're reminded of anything you still owe for bounties fulfilled in the last two weeks. Gold changes hands in the game as usual: the addon only keeps track.

### Leaderboard and Memory

**Leaderboard** ranks guildmates by the bounties they fulfilled and the gold those earned them, this week or all time, with their world PvP kills and deaths. Select a member for their record and recent bounties.

**Memory** is your own world PvP record: every enemy player you met in a fight, and how often each side won. Filter it to those who killed you or those you killed, see your totals, nemesis and latest fights, or select an enemy for your record against them and a button to post a bounty on them.

### Shame and Kudos

The guild's lists of players of your own faction: shamed for something bad, or given kudos for something good, each with the reason and who said it. When you group with someone on either list, a chat message tells you.

### Bounty banners

A wanted-poster banner shows when you fulfill a bounty, when a guildmate fulfills one of yours, and when an enemy player with a bounty comes into sight. Left-click it to open that bounty, or right-click to dismiss it. In **Options > AddOns > Boogie's Guild Suite** you can move the banner and set its size and how long it stays on screen, and choose whether to share where you spot wanted players. What each banner says, and whether it also tells you in chat, is set under **Notifications** (see [Making it your own](#making-it-your-own)).

## Orders

Select the crate beneath the Bounty Board, or type `/bgs orders`. Orders is a board like the Bounty Board, with **Recipes**, **Crafters**, **Orders** and **Odd Jobs** tabs below it: a list on the left, and the one you choose on the right. **Recipes** opens on the recipes someone in the guild knows; **All** and **Nobody knows** show the rest. Search by name or profession, and sort **By skill**, **By name** or by **Most crafters**. A recipe shows its reagents, its source and who can craft it. Under **Crafters**, choose a member to browse what they know and order from them. To order a recipe that produces an item, choose **Place an order**, then a quantity, who supplies the materials, an optional tip, and either a specific crafter or the whole guild. Sent to a specific crafter, the note becomes a **Message to crafter** that shows on the banner they get.

Under **Orders**, switch between your orders, orders for you to craft, open orders you can craft, and every running order in the guild. An order shows its steps and whose turn it is. Accept or decline a request, record materials, mark delivery complete, or change or withdraw an order of your own.

A banner at the top of the screen tells you when a guildmate asks you to craft something, and when an order of yours is completed, with a reminder of the tip you promised. Left-click it to open the order or right-click to dismiss it. Chat messages about orders carry a **[View order]** link. Type `/bgs banner` to preview the banners. To move them, open **Options > AddOns > Boogie's Guild Suite** (or type `/bgs options`) and choose **Move banner**.

### Odd Jobs

Ask the guild for a hand with anything: farming mobs for materials, a dungeon run for a quest or an item, an escort. Under **Odd Jobs** (or `/bgs jobs`), choose **Post a job**. Give its kind (grinding, dungeon carry, quest help, escort or other), what it is, where, how many helpers you need (up to five), and what it pays: gold for each helper, paid on trust like a tip, and a reward in words, such as "you keep the drops".

Guildmates see it at once and **Sign up**, first come first. Once it has the helpers it needs, those who sign up after them wait, and move up if someone leaves or you take them off. On your own job, **Invite helpers** invites those who are online to your group. When it's finished, **Mark done** names who helped, or **Withdraw** it. The lists show the open jobs, your own, those you signed up for, and the finished ones, and you can show one kind of job alone. An open job runs out after seven days, and a finished one stays listed for three.

A banner tells you when someone signs up for your job, and when a job you helped with is marked done, with its reward. Chat messages about jobs carry a **[View job]** link.

## Guild Bank

Select the bag beneath Orders, or type `/bgs bank`, to browse the guild bank from anywhere. Whenever a guildmate running the addon opens a guild vault, what it holds is shared with the guild, so the page shows each tab as it was last seen, with who saw it and when, and the bank's gold.

You see only the tabs your character may open at the vault, so open the guild vault once on each character first. Search by item name to highlight matches on the tab shown and count them on the other tabs. Hover over an item for its tooltip, shift-click to link it in chat, or ctrl-click to try it on.

## Member profiles

Left-click a guildmate in the member list to open their native details card and attached gear flyout. Hover over an equipped slot for its item tooltip or drag the model to rotate it. A visible character uses their live appearance. Profession ranks appear when available. Each character's carried gold, silver, and copper is shared with guildmates running the addon, and the flyout shows the last shared balance while they are offline. To keep yours private, open **Options > AddOns > Boogie's Guild Suite** and untick **Share carried gold with guildmates**; guildmates who are online drop the old balance at once, others the next time they sync. Use **Hide gear & professions** beneath the card to collapse the flyout.

## Making it your own

- **Tabs:** drag any side tab of the guild window, built-in or the addon's, up or down the column to reorder them. The order is kept for every character.
- **Window:** drag the guild window by its edge to move it, and by the grip in its bottom right corner to size it. The boards stretch to fill it. The window stays where you put it until you reset it.
- **Notifications:** for each banner (a crafting request, a completed order, a sign-up for your odd job, an odd job you helped with done, a fulfilled bounty, a bounty of yours fulfilled, a wanted player nearby), choose whether it shows, plays a sound and tells you in chat, and write its title, its two lines and its chat line in your own words. A word in braces is filled in when it shows, for example `{name} asks for {item}`, and the page lists the ones each notification knows. **Preview** shows the banner, and **Reset this notification** puts its words back.
- **Dark boards and banners:** the boards and banners in darker parchment with light ink. It takes effect at once, and `/bgs dark` and `/bgs light` switch it too.

All of these are in **Options > AddOns > Boogie's Guild Suite**, with **Reset window** and **Reset tab order** to undo the first two.

## Sync

Guildmates running the addon sync automatically at login, every 60 seconds, and when they open the guild window. If you missed something while offline, your copy catches up from the guildmates online, who pass on the records of members who are away: their bounties, ledger, dungeon progress, professions and recipes, and gear. Guildmates still on EVIL Rises keep syncing until they update.

Sync keeps to what the game allows: whispers stay well under the server's limit and move to the guild channel when there are many to send, long messages go compressed to guildmates whose copy reads them, and large batches are handled a few at a time and wait until you're out of combat.

Nothing leaves your guild. Messages go out on guild chat's addon channel or by whisper to a guildmate on the current roster, and anything from outside the guild is ignored. Each guild's records are kept apart: someone who leaves gets nothing more, and when you change guilds only your own character's data is shared with the new one.

If a guildmate runs a newer version than you, a reminder to update appears in your chat window, then again every 30 minutes until you update. Only you see it.

## What's New

After an update that brings new features, a **What's New** window opens a few seconds after you log in. It lists what changed since the version you had, newest release first, and **Show me** opens the board a feature is on. Updates that only fix things don't show it. Untick **Show this after an update** to stop it, and open it again any time with `/bgs news` or the **What's new** button in the addon's options.

## Commands

- `/bgs` or `/boogie` opens the guild window on the Bounty Board. In combat it opens too.
- `/bgs leaderboard` or `/bgs dungeons` opens the Leaderboard, `/bgs raids` its Raids page, and `/bgs pvp` (or `/bgs battlegrounds`) its PvP page.
- `/bgs orders` or `/bgs crafting` opens the Orders board, and `/bgs jobs` its Odd Jobs.
- `/bgs bank` opens the Guild Bank.
- `/bgs version` shows the installed addon version.
- `/bgs news` opens the What's New window.
- `/bgs options` opens the addon's page in the game's options.
- `/bgs banner` previews the crafting banners.
- `/bgs dark` and `/bgs light` switch the boards and banners between dark and light.
- `/bgs debug` opens or closes the debug log. It lists the addon's last 500 events since login: sync messages sent and received, messages it ignored and why, and actions such as posting a bounty or accepting a craft order. Tick **Sync only** to see just the sync traffic, choose **Copy log** and press Ctrl+C to copy it into a bug report, or choose **Pause** to stop recording. It also keeps Lua errors that come from this addon, and actions the game blocks because of it, even while paused. **Copy log** puts them at the top with their stack and local values. Other addons' errors are left out.

## Download and install

[Download the ZIP from GitHub Releases](https://github.com/alienvisa/Boogies-Guild-Suite/releases/latest). With the game closed, unzip it into `World of Warcraft/_forever_/Interface/AddOns/`, replacing what is there. Enable **Boogie's Guild Suite** in the character screen's AddOns list. If you used EVIL Rises or Zug and The Zugs, leave it installed for one login so its data can be taken over; it is switched off then.

Found a bug or have an idea? [Open an issue on GitHub](https://github.com/alienvisa/Boogies-Guild-Suite/issues), or choose **Report an issue** in the addon's options for the address to copy.

## Contributing and releases

Use a Conventional Commit PR title, such as `feat(roster): add filters` or
`fix: repair guild sync`, to choose the release bump. Prefer squash merging with
the PR title as the commit subject. GitHub's default merge commit also carries
the PR title on the first line of its body. PR CI previews the bump from the
title and checks Lua 5.1 syntax, guild sync, bounty expiry, versioning, release recovery, and
the install ZIP.

In GitHub, enable squash merging, set the default squash commit message to
**Pull request title and description**, and disable merge commits and rebase
merging. Protect `main` by restricting updates to the maintainers. Put any
`BREAKING CHANGE:` footer in the PR description so it carries through to the
squash commit.

Merging to `main` publishes nothing. To publish, open **Actions → Publish release
→ Run workflow** on `main` and choose a channel:

| Channel | Tag | GitHub | CurseForge |
|---|---|---|---|
| release | `v0.23.0` | Latest release | Release file |
| beta | `v0.23.0-beta.1` | Prerelease | Beta file |
| alpha | `v0.23.0-alpha.1` | Prerelease | Alpha file |

The workflow runs the tests, then builds and validates a versioned ZIP with
BigWigs, stages it on a draft GitHub release and publishes the draft after
checking the ZIP against its `release.json`. CurseForge's webhook packages the
new tag itself, as a file of the type the tag names.

The latest stable tag sets the version baseline. A Conventional Commit with `!`
or a `BREAKING CHANGE:` footer selects a major bump. A `feat` title selects a
minor bump. Other messages, including ordinary commit titles, default to patch.
The largest bump since the last release applies. Betas and alphas count up
toward that next release (`-beta.1`, `-beta.2`, …), and the release itself ends
them.

The source TOC's version is `@project-version@`. CurseForge's packager replaces
it with the tag, and the GitHub build writes the version into the TOC inside its
ZIP. The in-game update reminder only points players to releases.

### CurseForge

The repository's CurseForge webhook (**Settings → Webhooks**) sends every push
to CurseForge, which packages only tags. Keep CurseForge from packaging untagged
commits as alphas, so that only the tags published here become files.

### Recovering a release

Rerun the failed run, or run **Publish release** again with the same channel. It
finishes the unfinished release from its original tag, reusing the staged ZIP,
before allocating another version. If staging never finished, it rebuilds from
that tagged commit. The run's **release-files** artifact keeps the ZIP and
`release.json` either way. A run on another channel stops until the unfinished
release is published, or its draft release and tag are deleted.

## License

Copyright (c) 2026 Boogie and contributors, all rights reserved: see [LICENSE.txt](LICENSE.txt). Third-party work in the addon stays under its own licenses, listed in [THIRD-PARTY.txt](BoogiesGuildSuite/THIRD-PARTY.txt).
