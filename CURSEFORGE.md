# Perpetua

**Your guild's gear, talents, professions, attunements and raid loot, shared automatically between everyone who has the addon.**

Perpetua is the guild companion for **<Perpetua>**, an Alliance guild on the PvP ruleset for WoW Classic: Forever. Log in, and within a few seconds you can see what every guildmate with the addon is wearing, how they've specced, what they can craft and which raids they're attuned to. They don't need to be online.

> **Members only.** The addon only works on characters in <Perpetua>. On any other character it shows a short welcome page about the guild and how to apply, and stays silent. Join the guild and it unlocks by itself. **We're recruiting:** apply at [perpetua.gg](https://perpetua.gg/apply).

Type **/ppta** (or **/perpetua**) or click the crest on your minimap.

---

## What you get

**Guild**
Everyone in the guild, with or without the addon: a green dot for who's online, level, name, rank and spec, highest level first, with a crown beside the Guild Master (filled) and officers (outlined). Hover a name for their zone, professions, notes, raid attunements and alts; search, pick a class, show offline members (hidden at first) and see alts separately.

**Guild window** *(on by default; untick "Use as the guild window" in the cog menu or Options > AddOns > Perpetua, or `/ppta guildui off`, for Blizzard's)*
Makes the guild key (J) and the guild button open Perpetua instead of Blizzard's guild window (hold Shift for Blizzard's). Click a member for their panel: whisper, invite, promote and demote one rank at a time, view their profile, make leader, remove. Notes, the message of the day and guild info open Blizzard's guild window, and **Guild Control** opens Blizzard's rank and permission settings: the game only lets its own UI change those, so the addon hands you straight to it. Guild actions work out of combat.

**Guild Chat** *(the Guild page's Chat view, with the guild window)*
The guild chat log from Blizzard's guild window, history included, with an Officer tab for officers and who's online down the side, like Blizzard's Communities window. Click a name to whisper, right-click for the member menu, type below to send, and A- / A+ for the text size.

**Guild Info** *(with the guild window)*
The message of the day, the guild information and the guild event log.

**Character**
Any guildmate's profile in two views. **Gear**: a paper doll with every item and its enchant (hover for its tooltip), stats, defense (armor, defense skill, dodge, parry, block), resistances and professions. **Talents**: all three trees side by side on the game's tree art, every talent with its icon and rank, and its tooltip.

**Hit list**
Its own page for the guild's open-world PvP: a ledger of everyone's killing blows and deaths, anyone's hit list a click away (who they kill most, who kills them most, their nemesis and blood feuds), the guild's Most wanted (the enemies who keep killing us, and whether anyone's answered) and favourite targets. Duels are counted separately: wins, losses, who you beat and lose to most. Battlegrounds don't count. The same at perpetua.gg/hit-list.

**Shit List**
Anyone in the guild can mark enemy players from the right-click menu, with a reason. Everyone in the guild then sees them flagged in red: a banner in their tooltip and a red border, and a red mark on any group in the group finder they're in. You can take off names you added; officers can take off anyone. The list is shared through guild sync and shows on the Hit List page and perpetua.gg.

**Attunements** *(officers and up)*
A guild-wide checklist for Onyxia, Molten Core, Blackwing Lair and Naxxramas. It also covers the dungeon keys: UBRS, Scholomance, Stratholme, Blackrock Depths and Dire Maul, plus Molten Core runes.

**Professions**
Who can make what, one profession at a time. Open your profession window once and your recipes are shared. Each profession is a recipe book grouped by slot like the game's window, names in their item's quality colour; pick a recipe for its reagents (with how many you have) and who can make it, and whisper them. Click a crafter for their recipes, and to open their profession in the game's window as if they'd linked it.

**Loot**
Guild members' epic and better drops in raids, grouped by raid night, raid and boss, with the /rolls for them and how each was decided, recorded by everyone with the addon and merged into one history. Officers can right-click a drop to correct how it went. **How loot works** has the guild's loot rules. The loot master gets a small window for each epic: post the main-spec / off-spec roll and award it, send a high-value item to the officers' loot council, or just hand it out.

**Calendar** *(raids from perpetua.gg)*
A month calendar with every raid in its day, and in-game sign-ups (coming, tentative, can't make it, and every role you can take: tank, off tank, healer, DPS). Officers can schedule a raid from the addon with **New raid**, and put the site's raids into Blizzard's in-game calendar as guild events with one click each, so everyone sees them, addon or not. On raid nights the top of the window shows tonight's raid: the pull time, how many are coming, any missing tanks or healers, and your own answer. A diamond on the Calendar tab means a raid this week is still waiting for your answer.

**Recipe totals**
With two or more recipes tracked, the objective tracker gets one more block adding up the reagents they need between them.

---

## How it works

- **Guild chat only.** Everything travels over the hidden guild addon channel, which only guild members can hear. The addon never connects to the internet, and it doesn't send or listen to anything at all on characters outside <Perpetua>.
- **You only ever send your own character.** A profile is only accepted if the name inside it matches the player who sent it, so nobody can post data under someone else's name.
- **Light on traffic.** Each character sends a short hello when you log in and every 10 minutes. Full profiles are only sent when something has changed (buffs and food don't count) and someone asks for it, are held back during combat and in raid instances, and are throttled the same way ChatThrottleLib is.
- **Light on memory.** Guildmates' full profiles are kept compressed and only unpacked when you open their page, and former members' are let go 30 days after they leave.
- **Hit list updates** ride along with your profile at most every 15 minutes, never mid-battleground.
- **Hit lists are passed along** by every guildmate, so the whole guild (and perpetua.gg) sees the same ledger, even for members who were never online together.
- **Required updates**: when the guild needs a newer version, a popup at login says so until you update.
- **Looks like the game**: the game's font, red buttons, inset lists and tabs under the window, so it sits with Blizzard's own windows. Settings and Export are in the cog menu next to the close button.
- **Never shared:** gold, bags and bank contents, chat and whispers, or anything about your Battle.net account.

---

## Commands

| Command | What it does |
|---|---|
| `/ppta` | Open or close the window |
| `/ppta me` | Your character |
| `/ppta hits` | The Hit List page, plus your totals in chat |
| `/ppta shitlist` | The Shit List (`add First Surname - reason`, `remove First Surname`) |
| `/ppta attune` | Attunements |
| `/ppta professions` | Who can make what (`/ppta crafters` works too) |
| `/ppta loot` | Loot and roll history |
| `/ppta loot rules` | How loot works |
| `/ppta raids` | The raid calendar |
| `/ppta guild` | The guild roster |
| `/ppta guildui` | Turn the guild window on or off (`on` / `off`) |
| `/ppta setup` | Link your characters to the guild website |
| `/ppta link CODE` | Save a link code from perpetua.gg |
| `/ppta export` | Your export for the site |
| `/ppta sync` | Save for the Perpetua app (reloads your UI) |
| `/ppta minimap` | Hide or show the minimap button |
| `/ppta scale 90` | Window size in percent, 70 to 150 (Ctrl + mouse wheel on the window, or Options > AddOns > Perpetua) |
| `/ppta help` | List all commands |

`/perpetua` and `/perp` work too.

---

## For Perpetua members

Link your characters to your Discord account on [perpetua.gg](https://perpetua.gg). Get a code from your member page, then paste it into the addon's Setup page or type `/ppta link CODE`. Your gear, talents, professions and attunements then appear on your profile page, and you can sign up for raids from inside the game.

---

## Notes

- Made for WoW Classic: Forever (Interface 16001). It uses Forever's First + Surname character names.
- Keep it up to date: very old versions may not be able to share with newer ones. When a guildmate has a newer version, the addon tells you once.
- Fonts: the game's own. Cinzel and Cormorant Garamond (SIL Open Font License, license files included) are still in the folder but no longer used.
