<img src="art/logo-512.png" alt="Boogie's Guild Suite logo" width="160">

# Boogie's Guild Suite

A guild addon for WoW Forever, for any guild. It adds a Bounty Board, Crafting Orders and member profiles to the standard Guild & Communities window.

It was called EVIL Rises, and also replaces Zug and The Zugs. Your saved bounties, orders and options are taken over when it first loads, and an old copy that still runs is switched off.

## Bounty Board

Select the skull icon below the built-in tabs on the right of the guild window, or type `/bgs`.

Choose **Post a bounty** and enter a character name, use your current target, or right-click a player portrait and choose **Create bounty**. Choose a faction, select **Kill on sight**, **Camp**, or both, and set the gold, silver, and copper reward. Add a reason if you want to tell the story.

Every bounty shows who posted it and for which guild. Whisper the poster to agree on completion and payment. Posters withdraw their own listings once settled. Open listings expire seven days after posting.

### Bounties of other guilds

Bounties are shared with the other guilds of your faction on your realm that run the addon, and theirs appear on your board. The **All guilds** button switches to your guild's only. Untick **Share with other guilds** when posting to keep a bounty inside your guild. Bounties posted before this version stay inside the guild.

The game gives addons no channel that reaches strangers, so guilds find each other by meeting: when members of two guilds come near each other or group up, they swap bounties by whisper and pass them on to their guildmates. From then on they keep in touch by whisper wherever they are. A bounty reaches a guild yours has not met yet once members of the two meet.

Only shared bounties cross between guilds: the target, faction, class, reward, reason, kind and time, with the poster's name and guild. Nothing crosses between factions. Each guild speaks for itself, but the game cannot prove which guild a stranger belongs to. The addon limits what that allows: a character speaks for one guild at a time, a character in sight must be in the guild they name, what a poster said themselves outranks any copy, and made-up guilds cannot push out those that several players speak for. A forged listing is still possible, so agree on payment with the poster before relying on a listing. To leave the exchange, open **Options > AddOns > Boogie's Guild Suite** and untick **Exchange bounties with other guilds**. Your new bounties then stay in your guild, and any you had shared are withdrawn from other guilds the next time they sync. Ticking it again does not share those again.

## Crafting Orders

Select the crate beneath the Bounty Board. Search **Recipes** by name or profession, filter by guild coverage, or select a member under **Crafters** to browse what they know. Open a recipe for its materials and source. For recipes that produce an item, choose a quantity, who supplies materials, an optional tip, and either a specific crafter or the whole guild.

Under **Orders**, switch between your requests, orders assigned to you, and open requests you can craft. Accept or decline a request, record materials, and mark delivery complete.

A banner at the top of the screen tells you when a guildmate asks you to craft something, and when an order of yours is completed, with a reminder of the tip you promised. Left-click it to open the order or right-click to dismiss it. Chat messages about orders carry a **[View order]** link. Type `/bgs banner` to preview the banners. To move them, open **Options > AddOns > Boogie's Guild Suite** (or type `/bgs options`) and choose **Move banner**.

## Member profiles

Left-click a guildmate in the member list to open their native details card and attached gear flyout. Hover over an equipped slot for its item tooltip or drag the model to rotate it. A visible character uses their live appearance. Profession ranks appear when available. Each character's carried gold, silver, and copper is shared with guildmates running the addon, and the flyout shows the last shared balance while they are offline. To keep yours private, open **Options > AddOns > Boogie's Guild Suite** and untick **Share carried gold with guildmates**; guildmates who are online drop the old balance at once, others the next time they sync. Use **Hide gear & professions** beneath the card to collapse the flyout.

## Sync

Guildmates running the addon sync automatically at login, every 60 seconds, and when they open the guild window. If you missed a bounty or its withdrawal while offline, your board can catch up when the author is back online. Guildmates still on EVIL Rises keep syncing until they update.

Guild data stays in your guild; only shared bounties go further, as above. Messages go out on guild chat's addon channel or by whisper to a guildmate on the current roster, and anything from outside the guild or meant for another guild is ignored. Each guild's records are kept apart: someone who leaves gets nothing more, and when you change guilds only your own character's data is shared with the new one.

If a guildmate runs a newer version than you, a reminder to update appears in your chat window, then again every 30 minutes until you update. Only you see it.

## Commands

- `/bgs` or `/boogie` opens the guild window on the Bounty Board.
- `/bgs version` shows the installed addon version.
- `/bgs options` opens the addon's page in the game's options.
- `/bgs banner` previews the crafting banners.
- `/bgs debug` opens or closes the debug log. It lists the addon's last 500 events since login: sync messages sent and received, messages it ignored and why, and actions such as posting a bounty or accepting a craft order. Tick **Sync only** to see just the sync traffic, choose **Copy log** and press Ctrl+C to copy it into a bug report, or choose **Pause** to stop recording.

## Download and install

[Download the ZIP from GitHub Releases](https://github.com/alienvisa/Boogies-Guild-Suite/releases/latest). With the game closed, unzip it into `World of Warcraft/_forever_/Interface/AddOns/`, replacing what is there. It holds two folders: `BoogiesGuildSuite`, the addon, and `EVILRises`, which only carries over the saved data of the old addon and can be deleted afterwards. Enable **Boogie's Guild Suite** in the character screen's AddOns list. If you used Zug and The Zugs, leave it enabled for one login so its data can be taken over.

Found a bug or have an idea? [Open an issue on GitHub](https://github.com/alienvisa/Boogies-Guild-Suite/issues).

## Contributing and releases

Use a Conventional Commit PR title, such as `feat(roster): add filters` or
`fix: repair guild sync`, to choose the release bump. Prefer squash merging with
the PR title as the commit subject. GitHub's default merge commit also carries
the PR title on the first line of its body. PR CI previews the bump from the
title and checks Lua 5.1 syntax, guild sync, bounty expiry, versioning, release recovery, and
the install ZIP.

In GitHub, enable squash merging, set the default squash commit message to
**Pull request title and description**, and disable merge commits and rebase
merging. Protect `main` by requiring a pull request and the **Tests** status check
from PR CI, without restricting updates to named users: the release workflow
merges its own version PR. Put any `BREAKING CHANGE:` footer in the PR description so it carries
through to the squash commit.

After CI passes on `main`, the workflow builds and validates a versioned ZIP with
BigWigs and stages it on a draft GitHub release. It uploads that exact ZIP to
CurseForge and publishes the GitHub draft after validating the upload receipt
and ZIP checksum. Set the `CF_PROJECT_ID` repository variable and the
`CF_API_TOKEN` secret before enabling publishing.

Pushes to `main` trigger publishing after CI passes. The latest stable Git tag
sets the version baseline. A Conventional Commit with `!` or a `BREAKING CHANGE:`
footer selects a major bump. A `feat` title selects a minor bump. Other messages,
including ordinary commit titles, default to patch. The largest bump applies if
several commits accumulated since the last release.

After publishing, GitHub Actions opens or updates a PR to sync the version in
`BoogiesGuildSuite/BoogiesGuildSuite.toc`. Enable **Allow GitHub Actions to create and approve pull
requests** in **Settings → Actions → General**. The same job then runs CI on the
PR and squash-merges it once CI passes; nobody needs to approve anything. If CI
fails, the PR stays open and the job fails. A merge that only syncs the TOC
version does not publish another release.

### Recovering a release

Rerun the original release job. It reuses the staged ZIP and any valid
`curseforge-upload.json` receipt. A push to `main` also resumes the pending
release from its original tag before allocating another version. If staging
never finished, the job rebuilds from that tagged commit.

If the job reports an unconfirmed CurseForge upload, inspect the project's
upload history, including pending files, and the run's **release-files** artifact:

- If the artifact contains `curseforge-upload.json`, attach it to the draft and
  rerun the job.
- If CurseForge accepted the exact staged ZIP and the receipt was lost, verify
  the file against the staged ZIP, add its numeric CurseForge file ID as `id`
  to a copy of the draft's `curseforge-attempt.json`, and attach that copy as
  `curseforge-upload.json`. Rerun the job.
- If you confirm CurseForge accepted no file, remove `curseforge-attempt.json`
  from the draft and rerun the job.

## License

Copyright (c) 2026 Boogie and contributors, all rights reserved: see [LICENSE.txt](LICENSE.txt). Third-party work in the addon stays under its own licenses, listed in [THIRD-PARTY.txt](BoogiesGuildSuite/THIRD-PARTY.txt).
