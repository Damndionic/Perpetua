# Blizzard-native, less is more (mock-up)

This is a picture of a possible new look, not working code. Open `index.html` in a browser, or look at `shot.png`.
The page needs internet: it loads one font from Google Fonts, and the talent art and icons from Wowhead's image
server. Hover a talent or an item to see its tooltip.

The window is built from the game's own frame kit: a portrait with the guild crest, metal trim, a red close button,
the game font (Friz Quadrata; the mock uses Quattrocento, a close web lookalike), tabs under the window, and blue for
the selected row like the quest log.

## Pages

- **Tabs**: Guild, Hit List, Calendar, Loot, Character, Attunements, Professions.
  - **Guild Chat** shows only when the cog's "Use as the guild window" is on.
  - **Export** moved into the cog menu.
- **Cog menu** (settings, top right): Use as the guild window, Window size, Export my profile, Open perpetua.gg
  link, Save & reload.
- **Guild**: online dot, level, name, rank, spec.
  - Last online, zone, item level, professions and notes are gone.
  - Show offline starts off.
  - Clicking a member shows their name, level, race, class and rank, plus Whisper / Invite / Rank.
- **Hit List**: small tabs for Open world, Duels, Most wanted and Shit List.
  - The ledger shows #, name, kills and deaths.
  - The selected member shows their kills and deaths, their nemesis, who they killed most and who killed them most.
- **Calendar**: one line per raid.
  - The selected raid shows the time, the note and your answer.
  - Tanks, healers and damage are listed with spec, and tentative sign-ups fit on one line.
- **Character**: Gear and Talents tabs.
  - **Talents** shows the three trees side by side, using the game's tree art and icons.
    - Ranks on each icon: gold when maxed, green when partly spent, grey when not taken.
    - Arrows show prerequisites.
    - The tooltip is the game's: rank, requirements, and the next rank.
    - The trees, icons and rank text are Forever's real mage trees (Wowhead's Forever talent calculator, 2026-12-17).
      The build itself is made up.
  - **Gear** is a paper doll with names in quality colours and stats in the middle; hover an item for its Forever
    tooltip.

In game, all of this uses textures and tooltips the client already has: `Interface\TalentFrame\<Class><Tree>-*` art,
the talent and item icons, `GameTooltip:SetTalent` / `SetHyperlink`. Nothing new ships with the addon.

The guild data and enemy names are made up. Made 2026-12-17.
