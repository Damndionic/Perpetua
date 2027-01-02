# Changelog

## Unreleased

- **Enchants on the Character page**: each enchanted item shows its enchant in green under the slot name, for you and your guildmates.

## 2.35.0

- **Defensive stats on the Character page**: defense skill, dodge, parry and block, next to armor. Guildmates' numbers show up once they have this version too.
- **Fixed an error when signing up for a raid**: in 2.34.0, signing up in game for a raid the site didn't have you on yet gave a Lua error and the raid page didn't finish drawing. The sign-up itself was saved.

## 2.34.0

- **Raid sign-ups show up in seconds**: when someone with this version signs up in game, everyone online with this version sees it right away, even if they're in combat or in a raid. It used to take up to 10 or 20 minutes for some people.
- **Faster catching up**: when you log in, guildmates send you what you missed within seconds instead of within 10 minutes. If part of it gets lost on the way, the addon asks for it again.
- **Sign-ups no longer disappear**: someone who signed up in game could drop off the list when a newer calendar arrived from the site before their sign-up had reached it.
- **No doubles**: a name written with different capitals on the site and in game counts as one person.

## 2.33.1

- **Shaman names are shaman blue again**: they had turned a light blue that looked like mage on the new look.

## 2.33.0

- **A new look, like a window Blizzard made**: the game's own font, gold labels and white text, a dark panel with a metal trim and the guild crest in a round portrait, red buttons, lists in dark wells, blue for the selected row, and the tabs under the window. The window is smaller (800 x 600). Dark mode is gone: the new look is already dark.
- **Perpetua is the guild window by default**: the guild key (J) and the guild button open Perpetua. Hold Shift for Blizzard's, or untick "Use as the guild window" in the cog menu (or Options > AddOns > Perpetua) to go back to Blizzard's for good. If you turned it off before, it stays off.
- **Settings menu** (the cog next to the close button): Use as the guild window, window size (a slider, 70% to 150%, the window resizing as you drag), Export my profile, the perpetua.gg address, Save & reload. Export is no longer a tab.
- **Guild chat is on the Guild page**, like Blizzard's Communities window: when Perpetua is your guild window, the Guild page opens on **Chat**, with the guild chat (Guild and Officer) on the left and the list of who's online down the right. Click a name to open their panel in **Roster**, the full list; right-click for the member menu. New chat lines count on the Guild tab. A- / A+ beside Older messages change the chat's text size (kept for all your characters). There's no separate Guild Chat tab any more.
- **Guild**: five columns: a green dot for who's online, level, name, rank and spec. Always sorted by level, highest first (the column headings don't sort). A filled crown beside the Guild Master's name and an outlined crown beside officers', like the old guild list. Last online, item level, professions and notes are gone from the list (notes are still in the tooltip and the member's panel). Show offline now starts off. Classes are picked from an "All classes" menu instead of the colour bar. Invite, Guild Control and Blizzard UI sit under the list.
- **Hit List**: small tabs for Open world, Duels, Most wanted and the Shit List. The ledger is name, kills and deaths; the selected player shows their totals, their nemesis, who they killed most and who killed them most.
- **Calendar**: a real month calendar. Every raid sits in its day with its time, several to a day (more than fit show as "+2 more"), with a coloured bar for your answer. Step through the months or jump back to Today. Click a raid for its page: the time, the raid leader's note and your answer at the top, then tanks and healers beside damage; Back to the month returns.
- **Attunements**: only for officers and up. The columns are evenly spaced and Runes no longer sits under the scroll bar.
- **Professions**: each profession is a recipe book grouped by slot, like the game's window (Head, Shoulder, Chest... then Potion, Elixir, Bags...); click a heading to fold it. Recipe names are in their item's quality colour. The picked recipe shows its reagents (have/need), who can make it, and Whisper. Click a crafter to open their profession as if they'd linked it in chat: the game's profession window with their recipes, once their addon has shared the link (they open their profession window once with this version). Their book shows in Perpetua either way.
- **Character**: two views. **Gear** is a paper doll: your items down the sides and weapons along the bottom (hover for the tooltip), with stats, resistances and professions in the middle. **Talents** shows all three trees side by side on the game's tree art, every talent with its icon and rank, arrows for what needs what, and the talent's tooltip with the next rank. Works for guildmates too, from their profile.
- **Loot** is grouped like a raid log: by raid night (newest open, older nights fold up), then by raid, then by boss, with each boss's items under it, and trash drops last. The addon notes which boss each drop came from (the last boss killed in that zone, if the drop came within 10 minutes), and passes it on with the drop. Drops from before this version are listed as trash and other drops. Search finds bosses and raids too. Only guild members' loot is kept: drops that go to anyone outside the guild aren't logged, shown or sent to the site, and ones already in the log are cleared out. Officers can right-click a drop to correct how it went (Rolled, Loot council, Given out, Not recorded); the correction goes to everyone online. The loot master's window has a **Hand out** button for items given without a roll or the council, so they're no longer recorded as council calls.
- **Pre-raid lists removed**: the Pre-raid page, the gear list tooltips and the loot roll line are gone.
## 2.32.0

- **Gear lists**: refreshed list data, and a spec switch on lists that cover two specs.

## 2.31.0

- **A new look**: the pages are tabs across the top of the window instead of a sidebar, so every page gets more room. Buttons are simpler: one gold button for the main action, the rest plain text, and choices like Coming / Tentative / Can't make it side by side.
- **Easier to read**: numbers now line up and are easier to read (a 1 no longer looks like an I), rare item names are a lighter blue, and anything cut short with "…" shows in full when you hover the row.
- **Guild**: professions show as icons with their skill, so both always fit; hover for the names. Ranks are plain text, with a gold diamond for officers. With a member's panel open the list keeps its columns instead of cutting them off.
- **Character**: professions sit under the header, and item levels and talent ranks line up in their own column.
- **Calendar**: on raid nights the top of the window shows tonight's raid, the pull time, how many are coming, any missing tanks or healers, and your answer. A diamond on the Calendar tab means a raid this week is waiting for your answer. Raid names no longer repeat the weekday, and "No tanks yet" stands out.
- **Professions**: one crafter and a count in each row, everyone who can make it in the tooltip.
- **Settings**: dark mode, the guild window, window size and Save & reload are in the cog menu at the top right.
- **Fix**: the number of raids on the Calendar button was always missing raids.

## 2.30.0

- **Gear lists**: two lists to switch between on the gear page, and refreshed list data.

## 2.29.2

- **Gear lists**: refreshed list data.

## 2.29.1

- **Shit List: players only**: right-clicking an NPC's portrait no longer offers **Add to the Shit List**.
- **Gear lists**: a check mark beside whoever already has an item, in tooltips and loot roll lines.

## 2.29.0

- **Gear lists**: a gear page for players with a gear list. Nothing changes for most players.

## 2.28.0

- **Gear lists in tooltips**: groundwork for showing pre-raid gear lists on item tooltips and loot rolls. Nothing changes for most players yet.

## 2.27.0

- **Pet killing blows count on the Hit List**: when your hunter or warlock pet lands the killing blow on an enemy player, it now counts as your kill. The game often doesn't report a pet's killing blow to addons, so the addon also notices when an enemy your pet was attacking dies and nobody else got the kill.

## 2.26.0

- **Reagents in recipe tooltips**: on the Professions page, hovering a recipe now shows the item and the materials needed to make it, as Enchanting recipes already did. Each reagent shows how many you have and how many it takes (bags and bank), in green once you have enough.

## 2.25.0

- **Class bar on the guild roster**: a coloured bar at the top of the Guild page shows how many of each class the guild has, like the roster on perpetua.gg. Each person counts once (tick **Alts separately** to count every character). Hover a class to see how many are online, and click it to show only that class in the list; click it again to show everyone.

## 2.24.0

- **Shit List: everyone can add**: anyone in the guild can now put a player on the Shit List, not just officers. Right-click their portrait or name and choose **Add to the Shit List**, use the button on the Shit List page, or type `/ppta shitlist add First Surname - reason`. It shows for the whole guild straight away, with your name as who added it.
- You can take off names you added (click them on the Shit List page, or right-click them). Officers can take off anyone, and a name an officer takes off stays off: only an officer can put it back.
- Each person can have up to 50 names on the list.

## 2.23.0

- **Dark mode**: a shadowier look for the Perpetua window. The navy background turns charcoal, the gold borders, headings and buttons turn a muted brass, and class colours, item colours and the rest of the text are toned down. Turn it on with the new **DARK** switch at the top of the window, in Options > AddOns > Perpetua, or with `/ppta dark`. Switching reloads your UI.

## 2.22.1

- **Shit List**: officers can mark enemy players. Right-click someone's portrait (or their name in chat, or in the group and raid lists) and choose **Add to the Shit List**; the name comes from them, so you only type the reason. They show up for everyone in the guild who has the addon:
  - **Tooltips**: mousing over them shows a big red SHIT LIST banner, the reason and who added them, and the tooltip border turns red.
  - **Group finder**: any group with someone from the list in it is marked in red, and the group's tooltip names who it is and why.
  - **Hit List page**: a new **Shit List** view lists everyone with their reasons. The list is on perpetua.gg/hit-list too.
- Who belongs on it: terrible attitudes, ninja looters, scammers, griefers, and anyone who's just bad to play with.
- The list is shared through guild sync, and only lists sent by an officer are accepted, so nobody else can add or remove names. Officers can also use `/ppta shitlist add First Surname - reason` and `/ppta shitlist remove First Surname`.

## 2.21.0

- **Hit list sync fixed**: everyone now sees the same hit list. Hit lists are passed along between guildmates, so your kills reach the whole guild and perpetua.gg even if you've never been online at the same time as an officer. Before, each person's Hit List (and the site) showed different people and different counts depending on who they'd synced with.
- Your hit list goes out as it stood at its last update (at most every 15 minutes), so every copy of it matches. You still see your own numbers update straight away.
- **Required updates**: when the guild needs everyone on a newer version (like this one), you get a popup at login until you update.

## 2.20.0

- **Hit List page**: the hit list has its own page in the sidebar, right under Guild. **The ledger** lists everyone in the guild with a record, with their killing blows, deaths and survival rate (the share of their fights that ended with the other player dead). Click anyone to see their hit list beside it: who they kill most, who kills them most, their **nemesis**, and any **blood feud** (an enemy you've both killed each other, as a score). **Most wanted** adds up the enemies who keep killing us, and shows whether anyone's paid them back yet; **Favourite targets** shows the enemies we've put down most. Same at perpetua.gg/hit-list.
- **Open world only**: battlegrounds and arenas no longer count toward the hit list. Open-world kills mean more. **Duels** stay, counted separately (wins, losses, win rate).
- The Character page now shows just your hit list totals, with a link to the Hit List page. `/ppta hits` opens the Hit List page.

## 2.19.0

- **Hit list**: the addon now keeps track of your PvP fights. The Character page shows the five enemy players you've killed most and the five who've killed you most, with your killing blows and deaths, kept apart for **world PvP** and **battlegrounds**. Guildmates see yours on your Character page, and it shows on your character's page on perpetua.gg. Only killing blows count (yours or your pet's); a death counts when the game's death recap names an enemy player (or, if it can't, when exactly one enemy had you targeted). `/ppta hits` shows your totals.
- **Duels on the hit list**: a third tab, **Duels**, with your wins and losses and the players you've beaten most and lost to most. Guildmates count. Fleeing a duel counts as a loss.

## 2.18.0

- **Raid sign-ups for hybrids**: tick every role you can take tonight (Tank, **Off Tank**, Healer, DPS; only the ones your class can play). Your spec's role is your main; officers see the others as roles you can switch to. The Calendar lists everyone under their main role and, dimmed, under the other roles they ticked ("can also", "off tank"). Same on perpetua.gg/raids.
- **Save & reload**: the Reload button works on the first click (it sometimes needed several).

## 2.17.0

- **Professions** (was Crafters): one profession at a time instead of one long list. Professions run down the left with their recipe counts, and under them the guildmates who have the chosen one, highest skill first, with a dot for who's online. Click a crafter to see only their recipes, click again for everyone's, right-click to whisper. Click a recipe to whisper someone online who can make it. A search that finds nothing in this profession jumps to the one with the most matches. `/ppta professions` (or `/ppta crafters`).
- **A new look to match perpetua.gg**: the sidebar is a column of pennants (the page you're on in solid gold), and each page opens with the site's section banner, crimson for Calendar and Loot.
- Calendar sign-ups show a tick, a wait or a cross with the word (Coming, Tentative, Can't make it; In, Bench), not colour alone.
- **How loot works** (Loot page, or `/ppta loot rules`): the guild's loot rules from perpetua.gg/rules. Main spec before off spec; legendaries and high-value items are decided by the officers; no gear-and-go.
- **For the loot master** (officers on master loot): each epic opens a small window. **Start roll** posts the roll to raid warning (main spec /roll 100, off spec /roll 99), collects the rolls and names the winner, and **Award** hands it over. **Council** tells the raid a high-value item goes to the officers, and records who got it. The Loot history shows how each item was decided.
- Setup leaves the sidebar once your character is linked on perpetua.gg (`/ppta setup` still opens it).
- Hide Olympus is gone (they moved to another ruleset), along with `/ppta olympus`.

## 2.16.0

- **Guild Chat** page (in the sidebar under Guild): the guild chat log Blizzard's guild window has, history from before you logged in included, with an **Officer** tab for officers. Names are clickable (click to whisper, right-click for the member menu), item links show their tooltip, and **Older messages** loads more history. Type in the box at the bottom and press Enter to send. If the game won't let the addon send from there, the message goes into your normal chat box with /g (or /o) in front, and Enter sends it.
- A count on Guild Chat in the sidebar shows new messages since you last looked.
- **Save & reload** works again: the game had started refusing the addon's reload ("Interface action failed because of an AddOn"). The Reload button now runs the game's own /reload. New raid's "Create & sync" and `/ppta sync` ask the same way.

## 2.15.0

- **Window size**: make the window bigger or smaller with Ctrl + mouse wheel on it, `/ppta scale 70`–`150`, or the slider in Options > AddOns > Perpetua. Its pop-ups follow.
- Officer tools are greyed out with the reason instead of disappearing: Invite and Guild Control on the Guild page, the member panel's Promote, Demote, Remove and Make leader, the right-click menu, Guild Info's Edit and Disband, and the calendar's Add. Members without officer powers don't see the officer tools at all.
- Easier to read: greyed-out things are less faint, the small labels are a size up, and the darkest grey text is lighter.
- Layout: a long rank name on Promote / Demote ends in "…" (the tooltip has it in full), Guild Info's bottom row no longer overlaps for a Guild Master, the page subtitle stops before the numbers beside it, and the member panel drops its item level badge when a long rank name leaves no room.
- The guild calendar puts raids at the right realm time across a clock change (US and EU change on different weekends), instead of an hour off.
- Former members' profiles are let go 30 days after they leave the guild roster.
- Faster with a big guild: lists only draw the rows on screen, each member's line is worked out once per profile, the Loot page finds each drop's rolls without scanning them all, and Crafters only unpacks recipes that changed.
- Smaller download: the text fonts are cut down to the letters the game uses (Latin and Cyrillic), and one font is no longer needed.

## 2.14.0

- Clicking a note (or "Blizzard's guild window") opens Blizzard's guild window again; 2.13.0 broke it.
- Character gear: the item level sits at the right of each line, so a long item name no longer hides it.
- **Save & reload** (was "Sync now") asks before reloading your UI and waits until you're out of combat.
- The sidebar's **Character** always opens your own character, not whoever you last looked at.
- Dialogs: one OK when there's nothing to confirm (Leave as Guild Master), and Disband stays greyed until you type DISBAND; pressing Enter where a click is needed says so.
- The guild calendar bar shows a plain message instead of a Lua error if something goes wrong.
- Hide Olympus's /who search uses the game's class names (every class, in your client's language).
- Reading reputations no longer triggers another read of itself.
- The CurseForge page describes what the addon does now.

## 2.13.0

### Fixes: guild officer tools work again
- Forever blocks addons from changing ranks, removing members, making a new leader, leaving or disbanding, and from changing notes, the message of the day and guild info ("blocked from an action only available to the Blizzard UI"). Those buttons now go through Blizzard's own secure guild commands (/gpromote, /gdemote, /gremove, /gleader, /gquit, /gdisband) on your click, exactly as if you typed them.
- **Promote** and **Demote** move one rank per click; the buttons name the rank they move to, and stay in place greyed out (with the reason on hover) when that move isn't possible. Profile is always on the member panel too, greyed out for members without the addon. The panel's buttons sit in fixed pairs (Whisper/Invite, Promote/Demote, Profile/Make leader), and Invite greys out for offline members instead of disappearing. In the right-click menu, "Change rank…" opens the member panel.
- Notes, the message of the day and guild information open **Blizzard's guild window**, where the game allows the edit; the Perpetua window steps aside while it's open.
- These need you out of combat (the game won't move its secure buttons in combat).

### More fixes from a review before release
- "Change rank…" in the right-click menu no longer errors.
- Buffs, food and flasks no longer make your profile re-send to the whole guild (in a raid that was constant traffic); new profiles are also held back during combat and in raid instances and go out afterwards.
- Guild sync waits out boss fights (when the game pauses addon messages) instead of dropping loot lines and profile pieces.
- A loading screen can't wipe your gear or professions from your profile.
- Promote twice in a row without moving the mouse; the hidden secure button is put away when combat starts or its window closes, so a stray click can't run an old command.
- Escape closes just the dialog or form you're in, not the whole Perpetua window.
- Officer-only things (posting the calendar) now go by officer rank: "Raid Leader", "Quartermaster" or "Loot Master" ranks no longer count.
- A calendar stamped in the future can't block newer ones; nothing received in the first moments after login lands in a stray "No guild" list.
- Profiles you already have aren't unpacked again when someone else asks for them; the window redraws less when nothing changed; a gear change isn't pushed back by looting.
- One guildmate's malformed profile can't blank the Guild, Attunements or Calendar pages.
- Setup stops greeting you as new once you've opened any other page.

### Lighter and faster
- Guildmates' full profiles and recipes are now kept compressed and only unpacked when you open their Character page or the Crafters page; the lists use a small summary. About a quarter of the memory per guildmate (32 KB down to 8 KB in testing), which adds up in a big guild. Saved data from older versions is converted once at login.
- Your own profile only re-reads what changed: a bag update checks attunement items, a talent change reads talents, and so on, instead of everything (talents and reputations were the slow parts). An unchanged profile isn't re-hashed or re-sent.
- Reading reputations no longer leaves your collapsed reputation headers expanded.
- Profession windows are read once things settle, and only fetch details for recipes it hasn't seen, instead of re-reading everything after every craft.
- Hide Olympus only listens for nameplates, mouseover and target while it's switched on, and does less work per chat line.
- The guild sync send loop only runs while there's something to send (it ticked five times a second all session).
- Loot history older than 60 days and /rolls older than 14 days are dropped (the Perpetua app has uploaded them to the site).
- Smaller allocations in hot helpers, so less garbage collection.

### New
- **Guild Control** button (Guild page and Guild Info, for officers): Blizzard's window for rank names and permissions, adding and removing ranks, and guild bank tabs.
- **Blizzard UI** button on the Guild page opens Blizzard's guild window.

## 2.12.0

### New: schedule raids in game (officers)
- Officers get **New raid** on the Calendar tab: raid, title, day, start time, length, players, weekly repeat and notes. The raid goes to perpetua.gg with guild sync (Create & sync sends it straight away), then to Discord and everyone's Calendar tab. Until the site has it, it shows in the list as "(to the site)"; click it to drop it.
- The raid list now has Forever's raids first: Barrow Deeps, Hyjal Summit and Onyxia's Lair.

### New: raids in the guild calendar
- The site's raids can go into Blizzard's calendar as guild sign-up events, so everyone in the guild sees them, addon or not. Officers see a bar on the Calendar tab ("2 raids aren't on the guild calendar") with one button: each click adds the next raid, or takes off an event for a raid the site moved or cancelled. A raid already on the calendar (same title and time, whoever added it) isn't added twice.

## 2.11.1

### Fixes
- Long rank names (Guild Master) no longer run into the Spec column on the Guild page; the Rank column is wider, and a rank too long for it ends in "…".
- The members, online and with the addon numbers at the top of the Guild page line up.

## 2.11.0

### A new look
- The window now looks like perpetua.gg: the site's card frame with its gold corners, a top bar with the crest and motto, the sidebar grouped into Guild, You and Reference (with a count of this week's raids on Calendar), and sync status, Hide Olympus and Sync now together in one card.
- Page titles sit over the site's gold rule; the Guild page shows members, online and with the addon as big numbers.
- The Guild list marks each player with their class colour and shows ranks as tags (gold for officers).
- The Character page opens with a header card in the class colour: the crest, the name large with the surname, race, spec and class under it, and Level, item level, role and rank as badges. Professions and reputation are progress bars.
- Shaman and Warlock names use the site's lighter blue and purple, which read better on navy.

### New: one Guild list
- The **Guild** page lists everyone in the guild, with or without the addon: level, rank, spec, item level, professions, note and when they were last online (online first). Hover a name for their zone, notes, raid attunements, how fresh their profile is and their alts. Search, show or hide offline members, see alts separately, and sort any column.
- Click a member for their panel: rank (pick a new one if your rank allows), public and officer notes (click to edit), and Whisper, Group invite, Profile, Make leader and Remove. Right-click a member for the same in a menu.
- **Invite** adds someone to the guild by name.
- New **Guild Info** page: the message of the day and guild information (with Edit if your rank can change them), the guild log, and Leave guild (and Disband for the Guild Master).

### Try it: the new guild window
- Switch on **New guild window** at the top of the Perpetua window (or in Options > AddOns > Perpetua, or `/ppta guildui`) and the guild key (J) and the guild button on the menu bar open Perpetua instead of Blizzard's guild window. Hold **Shift** for Blizzard's. It's off until you turn it on.
- The officer tools come with it: the member panel and right-click menu, Invite and the Guild Info page. With it off, the Guild list works as before (click a name for their profile).

### Fixes
- Search box hints no longer run past the edge of the box.

## 2.10.0

### New: recipe totals
- Track two or more recipes and the **Profession** list in the objective tracker gets one more block at the bottom, under a thin gold line, **Totals: All Tracked Recipes**: every reagent they need between them, with how many you have, ticked off like the rest once you've got enough.

### Levels on perpetua.gg stay current
- The addon now saves the guild roster too (everyone's level and class, and when they were last online), and the Perpetua app takes it to the site. A character who levelled while nobody else with the addon was on now shows their new level on the site anyway, and in the addon window too.

## 2.9.1

### Fixes
- Hide Olympus didn't hide any chat in 2.9.0: it learned Olympus players but its chat filters never took effect. They're now set up at login through the current chat API, as other addons on this client do.

### Changes
- The Hide Olympus page shows running totals under the number of Olympus players known: messages hidden, invites turned down and trades cancelled. They're kept between sessions.
- Olympus players are saved in a much smaller form, and the list is capped at 5,000: past that, the ones seen longest ago make room.
- `/ppta olympus debug` shows what the chat filters have seen since login.

## 2.9.0

### New: Hide Olympus
- A **Hide Olympus** switch above **Sync now** hides players in any guild with "Olympus" in its name. It starts off.
- Click the words **Hide Olympus** to choose what it does. All of these are on until you untick them:
  - Hide their chat: say, yell, emotes, every channel, and party and raid chat.
    - Hide any chat that says "Olympus", from anyone (like trade asking for an Olympus layer).
  - Hide their whispers, plus any whisper that says "Olympus", from anyone.
  - Turn down their guild invites, and Olympus guild charters.
  - Turn down their group invites.
  - Cancel trades with them.
  - Turn down their duels.
- Optionally, a line in chat whenever an invite, trade or duel is turned away.
- Nothing goes on your ignore list and they can't tell. Switch it off and everything shows again.
- The game only shows someone's guild when you see them (nameplates, mouseover, target, your group, trades, invites and /who), so the addon remembers each Olympus player it spots. A whisper from an Olympus player standing nearby is hidden too, and so is anyone who whispers you about Olympus, from then on. Other chat from someone it hasn't seen yet still shows. **Look them up** on the Hide Olympus page runs a /who for Olympus players, 50 per click.
- `/ppta olympus` opens the page; `/ppta olympus on` and `/ppta olympus off` flip the switch.

### Update notice
- When a guildmate has a newer version of the addon, you'll see **Update available** in the window's sidebar and in the minimap button's tooltip, plus one line in chat per new version.
- The addon's version now shows under **Sync now**.

### Fixes
- Update notices never showed: versions 2.8.2 to 2.8.4 told guildmates they were 2.8.1. The addon now reads its version from its own files.

## 2.8.4

### Fixes
- Joining the guild while logged in now shares your character with guildmates straight away. Before, the addon could save your character before the game had the guild's name, file it in the wrong place, and then quietly send nothing until you restarted the game.

## 2.8.3

### Fixes
- The **Setup** page's three cards (What the addon does, Why link your characters, How to link) now always show their full text. They were coming out too short, so the text ran over the next card and past the bottom of the window. The text is also a little shorter so all three fit.
- The Setup page no longer mentions the guild forums, which are switched off for now.

## 2.8.2

### Fixes
- The **Welcome** page's three cards (Who we are, We're recruiting, About this addon) now always show their full text. They were coming out too short, so the text ran over the next card.

## 2.8.1

### Changes
- The **Forums** tab is switched off for now, along with `/ppta forums`. The addon no longer passes forum posts around the guild. The forums will come back when they open to members on perpetua.gg.

### Fixes
- The **Welcome** page (on characters outside the guild) no longer runs off the bottom of the window. The cards are shorter, and if they ever don't fit they scroll instead.

## 2.8.0

### Members only
- The addon now only works on characters in **<Perpetua>**. On any other character it opens a **Welcome** page instead of the usual tabs:
  - **Who we are:** an Alliance guild on the PvP ruleset for WoW Classic: Forever, and a community that has been gaming together for over eight years.
  - **We're recruiting:** how to apply, with the address for perpetua.gg/apply ready to copy.
  - **About this addon:** what it does for members, and why it needs you to be in the guild.
  - A status box showing which guild the character is in. Horde characters are told they'll need an Alliance character to join.
- Outside the guild the addon sends nothing, listens to nothing and records no loot or rolls.
- Characters outside the guild get one line in chat at login about the guild and `/ppta`.
- Joining the guild unlocks everything straight away, even with the window open, and takes new members to the Setup page.

### Fixes
- Removed a leftover test file from the download. The addon never loaded it.
