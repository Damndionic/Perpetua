# Blizzard-native, less is more (mock-up)

A picture of a possible new look, not working code. Open `index.html` in a browser (it fetches one font from Google Fonts),
or look at `shot.png`.

The window is built from the game's own frame kit: portrait with the guild crest, metal trim, a red close button, the
game font (Friz Quadrata; the mock uses Quattrocento, a close web lookalike), tabs under the window, and blue for the
selected row like the quest log.

Less is more:
- **Guild roster** has six columns: online dot, level, name, rank, spec, zone. Last online, item level, professions
  and notes are gone (the Professions page covers who can make what).
- **Show offline** is off by default, so the list is the people online. A green dot marks them; alts grouped under
  their main show no dot.
- **The window** is about 780 px wide instead of 1000.
- **Clicking a member** shows only their name, level, race, class, rank, where they are, and Whisper / Invite / Rank.
- **Calendar**: raid list on the left. The selected raid shows the time, the officer's note, your status, the count,
  and tanks, healers and damage with level and spec.

Sample data only. Made 2026-12-17; the other four directions it was picked from are not in this repo.
