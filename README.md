# Drive-By Buffs Forever

A World of Warcraft: Forever addon for the buffs you give strangers just because.

You're running past someone who isn't in your group, and you throw them a Fortitude, an Arcane Intellect, a Mark of the Wild, a Blessing, or even a scroll. No reason. That's a drive-by. Drive-By Buffs counts them, along with the ones strangers give you. It ranks you against other addon users nearby, in your guild and on your friends list, and a buff queue lines up the next stranger who needs one, so you can keep the kindness going with a single key.

It's for drive-by kindness, not routine buff duty: anyone in your party or raid never counts.

![Out in the world: the buff queue lines up strangers missing your buff while an achievement pops](screenshots/in-the-world.png)

## What counts

A buff counts when it lands **fresh** on a player **outside your party or raid**:

- Refreshing a buff they already have doesn't count, and neither does swapping in a higher rank of one they already have.
- **No farming:** buffing the same player with the same buff only counts again after 90% of the buff's duration has passed. Fortitude (30 minutes) counts again after 27 minutes; a Blessing (5 minutes) after 4 minutes 30 seconds.
- Counted buffs: Fortitude, Divine Spirit, Shadow Protection, Fear Ward, Arcane Intellect, Amplify and Dampen Magic, Mark of the Wild, Thorns, single Blessings, Unending Breath, Detect Invisibility, Water Breathing and Water Walking, plus **scrolls** (Stamina, Intellect, Spirit, Strength, Agility, Protection). Add more with `/dbb addbuff <name> [minutes]`.

Buffs you **receive** follow the same rules. Your own addon counts them, so the player who buffed you doesn't need the addon.

Everything is kept **per character** and saved across sessions.

## The buff queue

A small panel lists strangers near you who are missing one of your buffs. Click it, or press its keybind, to buff the first player; keep pressing to work through the line.

![The buff queue: the next player with the keybind on the icon, four more below, and a count of the rest](screenshots/buff-queue.png)

- **Right rank for their level.** It casts the highest rank the player can take, so low-level players get a rank that lands instead of "target is too low level".
- **Only people who need it.** It skips anyone who already has the buff (group versions like Prayer of Fortitude count), anyone you buffed recently, players in your group, and PvP-flagged players when you aren't flagged.
- **Return the favor.** Players who buffed you in the last 30 minutes go to the front, tagged "buffed you!".
- **AFK players** are skipped, or listed last if you'd rather.
- **Stays out of your way.** It hides in combat (the game locks click-to-cast buttons then), and by default while mounted, eating or drinking, or below 20% mana. An optional mana reserve skips any buff that would leave you below a set amount.
- **Yours to arrange.** Choose which buffs to offer, how many waiting players to list (up to 10, or none for just a count), and whether it grows up or down. Drag it anywhere or lock it in place; it fades when your mouse isn't over it. The small icon in its corner opens Drive-By Buffs.

The queue sees your target, soft target, focus and players whose nameplates are showing, so turn on friendly nameplates to find more people.

## The window (`/dbb` or the minimap button)

### Highlights

Your portrait and name, your totals for lifetime and the last 7 days, achievement points, a 7-day chart, the buffs you give and get most, the achievements you're closest to finishing, your recent drive-bys and the players who buff you the most.

![Highlights: totals, a 7-day chart, favorite buffs, achievements up next and recent drive-bys](screenshots/highlights.png)

### Leaderboards

Everyone seen, Friends, Guild and Nearby (addon users in your zone right now). Sort by given, received or achievement points, lifetime or the last 7 days, and filter by class. Names are class-colored with surnames; a green dot means the player was seen in the last 10 minutes, and red shows when they were last seen. Right-click any name to whisper or invite them.

Other players' numbers stay on your boards for 30 days after you last heard from them, and their 7-day numbers keep rolling forward while they're offline. Numbers are self-reported, so treat the boards as friendly competition.

### Buffery

Your collection: every kind of buff you've given to or gotten from a stranger, as a grid of icons with their names. Gold is given, blue is gotten, green is both. Any buff counts here, not just the ones on the counting list.

![The Buffery: a grid of every kind of buff given to or gotten from strangers](screenshots/buffery.png)

### Achievements

Tiered stretch goals, with a popup when you earn one. Click the popup to jump straight to it. Future tiers stay hidden until you reach them, and hovering shows the dates you earned past tiers.

![Achievement popup: Friendly Stranger III, buff 50 different players, +1 point](screenshots/achievement-popup.png)

- **Giving:** buffs given (up to 100,000), different players buffed, streaks on one player and days in a row, busy weeks, Prime Time (the most players buffed within 60 seconds, with tiers at prime numbers), thank-yous and scrolls.
- **Receiving:** buffs received, different players who buffed you, and kinds of buff gotten.
- **Class Mastery:** buff a player of every level from 1 to 60 for a class, plus a meta achievement for all nine.
- **Explorer:** buff a stranger in every zone of Kalimdor, and of the Eastern Kingdoms, plus World Wide Buff for both. Hover to see the zones you still need.

Each tier is worth one achievement point.

![Achievements with tiers, progress bars and dates earned](screenshots/achievements.png)

## Thank-yous

When a player you just buffed thanks you within 5 minutes (a /thank, or "ty", "thx" or "thanks" in say or a whisper), it counts as a thank-you. Your total shows on Highlights and feeds the Beloved achievement. You can also thank strangers who buff you automatically.

## Tooltips and inspect

Hover any player you've buffed, or who buffed you, to see how many times on their tooltip; addon users also show their totals. When you inspect an addon user, a Drive-By Buffs button appears under the inspect window. Click it for a movable panel with their numbers, achievement points, favorite buffs to give, Buffery size and earned achievements.

## Options

Esc > Options > AddOns > Drive-By Buffs Forever, `/dbb options`, or right-click the minimap button.

| Display and fun | Buff queue |
| --- | --- |
| ![Options: display, fun and the start of the buff queue settings](screenshots/options-top.png) | ![Options: buff queue settings, buffs to offer and keybind](screenshots/options-queue.png) |

- **Display:** the minimap button, the tooltip line and the inspect panel.
- **Fun:** achievement popups, a chat line when a new buff joins your Buffery (off by default), an emote at players you buff (off by default; wave, kiss, cheer and more, or random, at most once every 30 to 60 seconds), and thanking strangers who buff you (off by default; at most once per player every 5 minutes).
- **Buff queue:** everything described above, plus its keybind (also under Key Bindings > AddOns).
- **Danger zone:** reset this character's stats, or forget all other players. Both ask for confirmation.

## Install

1. Download `DriveByBuffs-vX.Y.Z.zip` from the [latest release](../../releases/latest).
2. Unzip it into:

   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```

   so you end up with `...\AddOns\DriveByBuffs\DriveByBuffs.toc`.
3. Restart the game. A short welcome explains the minimap button, `/dbb` and the buff queue. After each update, one chat line says what's new, and the About tab lists the changes.

![The welcome window: what the addon does, the minimap button, /dbb and the buff queue](screenshots/welcome.png)

## Commands

- `/dbb` opens the window. `/dbb board`, `/dbb buffery`, `/dbb achievements` and `/dbb about` open a specific tab.
- `/dbb options` opens the options.
- `/dbb stats` shows your numbers; `/dbb recent` shows your last 10 drive-bys and why any didn't count.
- `/dbb addbuff <name> [minutes]` and `/dbb removebuff <name>` change which buffs count.
- `/dbb minimap` shows or hides the minimap button.
- `/dbb queue` shows what the buff queue sees and why it might be hidden.
- `/dbb welcome` shows the welcome window again.
- `/dbb debug` prints every buff event and counting decision; `/dbb names` shows how names are read. Both help with bug reports.

## License

Drive-By Buffs Forever is free software, licensed under the [GNU General Public License v3.0](LICENSE).
