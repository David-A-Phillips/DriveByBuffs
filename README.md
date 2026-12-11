<p align="center">
  <img src="logo.png" alt="Drive-By Buffs logo: an orc in a golden hot rod tossing a glowing winged-heart buff to a tauren by the road" width="256">
</p>

# Drive-By Buffs Forever

A World of Warcraft: Forever addon for the buffs you give strangers just because. It counts the buffs you hand out to players outside your group, and the ones strangers hand you, then ranks you against other addon users nearby, in your guild and on your friends list.

It's for drive-by kindness, not routine party or raid buffing: anyone in your group or raid never counts.

## Screenshots

### Highlights

![Highlights: lifetime and 7-day totals, achievement points, buffs given and gotten, a 7-day chart, achievements up next and recent drive-bys](screenshots/highlights.png)

### Buffery and Achievements

| Buffery | Achievements |
| --- | --- |
| ![The Buffery: a grid of every kind of buff given to or gotten from strangers](screenshots/buffery.png) | ![Achievements with tiers, progress bars and dates earned](screenshots/achievements.png) |

### Leaderboards and About

| Leaderboards | About |
| --- | --- |
| ![Leaderboards: Everyone seen, Friends, Guild and Nearby, sortable by given, received and achievement points](screenshots/leaderboards.png) | ![About: what counts as a drive-by buff](screenshots/about.png) |

### Options and tooltip

| Options | Player tooltip |
| --- | --- |
| ![Options: display toggles, achievement popups, Buffery messages and emotes](screenshots/options.png) | ![Player tooltip with a Drive-By Buffs line](screenshots/tooltip.png) |

## What counts

A buff counts when it lands **fresh** on a player **outside your party or raid**:

- Refreshing a buff they already have doesn't count, and neither does swapping in a higher rank of one they already have.
- **Anti-abuse:** buffing the same player with the same buff only counts again after 90% of the buff's duration has passed. For example, Fortitude (30 min) counts again after 27 minutes, and a Blessing (5 min) after 4 minutes 30 seconds.
- Counted buffs: Fortitude, Divine Spirit, Shadow Protection, Fear Ward, Arcane Intellect, Amplify/Dampen Magic, Mark of the Wild, Thorns, single Blessings, Unending Breath, Detect Invisibility, Water Breathing/Walking, and **scrolls** (Stamina, Intellect, Spirit, Strength, Agility, Protection). Add more with `/dbb addbuff <name> [minutes]`.

Buffs you **receive** follow the same rules. Your own addon counts them, so the player who buffed you doesn't need the addon.

Everything is kept **per character** and is saved across sessions.

## The window (`/dbb` or the minimap button)

| Tab | What's on it |
|---|---|
| **Highlights** | Given and received, lifetime and last 7 days; each kind of buff you give and get (with its icon); players you've buffed, streaks, and the players who buff you the most with their favorite buff to give you |
| **Leaderboards** | Everyone seen, Friends, Guild and Nearby (addon users in your zone right now). Sort by any column, including achievement points (one per tier earned), or filter by class. Names are class-colored, with surnames. A green dot means the player was heard from or seen in the last 10 minutes; red shows when they were last seen |
| **Buffery** | Your collection: every kind of buff you've given to or gotten from a stranger, as a grid of icons (gold = given, blue = gotten, green = both). Any buff counts here, not just the ones on the counting list. Filter by Given, Gotten or Both |
| **Achievements** | Tiered stretch goals for giving (up to 100,000 buffs or different players), receiving, streaks, scrolls and buff variety. Class Mastery: buff a player of every level from 1 to 60 for each class, plus a meta achievement for all nine. Prime Time: buff the most different players within 60 seconds, with tiers at prime numbers. There's also a secret one. A popup appears when you earn one. Future tiers stay hidden until you reach them; hover to see the dates you earned past tiers |
| **About** | What drive-by buffs are and how counting works |

Right-click any player name to whisper or invite them.

Other addon users' numbers stay on your leaderboards for 30 days after you last heard from them. Their 7-day numbers keep rolling forward even while they're offline. Players drop off the Nearby tab after 20 minutes.

Numbers are self-reported, so someone who edits their saved file can fake them. Treat the boards as friendly competition.

## Tooltips and inspect

Hover any player you've buffed (or who buffed you) to see how many times on their tooltip; addon users also show their totals. When you inspect an addon user, a Drive-By Buffs button appears under the inspect window; click it to open a movable panel next to the inspect window with their numbers, achievement points, favorite buffs to give, Buffery size and earned achievements.

## Options

Esc > Options > AddOns > Drive-By Buffs Forever, `/dbb options`, or right-click the minimap button.

- Show or hide the minimap button, the tooltip line and the inspect panel.
- Achievement popups (click one to jump to it), and an optional chat line when a new buff joins your Buffery (off by default).
- **Emote on buff** (off by default): waves, kisses, cheers, bows... or a random emote at the player you buffed, at most once every 30 to 60 seconds.
- Reset this character's stats, or forget all other players. Both ask for confirmation.

## Install

1. Download `DriveByBuffs-vX.Y.Z.zip` from the [latest release](../../releases/latest).
2. Unzip it into:

   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```

   so you end up with `...\AddOns\DriveByBuffs\DriveByBuffs.toc`.
3. Restart the game. Type `/dbb` to open the window.

## Commands

- `/dbb` opens the window. `/dbb board`, `/dbb buffery`, `/dbb achievements` and `/dbb about` open a specific tab.
- `/dbb options` opens the options.
- `/dbb stats` shows your numbers; `/dbb recent` shows your last 10 drive-bys and why any didn't count.
- `/dbb addbuff <name> [minutes]` and `/dbb removebuff <name>` change which buffs count.
- `/dbb minimap` shows or hides the minimap button.
- `/dbb debug` prints every buff event and the counting decision; `/dbb names` shows how names are read (useful in bug reports).

## License

Drive-By Buffs Forever is free software, licensed under the [GNU General Public License v3.0](LICENSE).
