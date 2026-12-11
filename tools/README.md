# Testing the addon without the game

Nothing here ships with the addon. The addon itself is the `Perpetua` folder next to this one.

## Set up on Windows

1. Install [Git](https://git-scm.com/download/win) and Python 3 (`winget install Python.Python.3.13`).
2. Press **Fork** on GitHub, then `git clone https://github.com/<you>/Perpetua`.
3. Double-click `tools\simulator.bat`. Your browser opens the simulator at http://127.0.0.1:8642/. Keep the black window open; close it to stop.

Keep up to date: press **Sync fork** on GitHub, then `git pull`.

## The simulator

It runs the addon's real Lua on a fake WoW client in the browser. Edit a file in `Perpetua`, press **F5** (or `/reload`), and your change is there.
The page has controls for rank, combat, instances, guild chat and loot.

If you have the addon in your own game, it starts from a copy of your saved data (nothing is written back). WoW somewhere else:
`simulator.bat --wow "D:\World of Warcraft"`. Otherwise it makes up a guild. Item icons come from Wowhead, so it needs the internet for those.

It's a copy, not the game: Blizzard's own frames, secure buttons and text wrapping still need a real check in game.

## The tests

Install Lua (`winget install DEVCOM.Lua`), then double-click `tools\tests.bat`. It should end with `ALL PASS`.
On Linux: `lua tools/harness/run.lua` and `tools/sim/run.sh`.

## Sending a change back

Commit on your fork, push, and open a pull request. Leave `## Version` in `Perpetua.toc` alone: a new version on `main` is a public release.
