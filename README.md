# ProgressionToast

Minimal, native-looking popups for skill-ups and reputation changes in **WoW: Forever**.
Weapon skills, Defense, professions, secondary skills and reputations get a small popup that
appears and fades instead of only a chat line, drawn with the game's own art.

![Skill bar and Cast bar styles](previews/bar_styles.png)

## Features
- **10 styles**, from a bare bar to ones built from Forever's own Professions and XP bar art,
  chosen separately for weapon skills, professions and reputation
- **Reputation** gains (and optional losses) with standing names and colours from the game;
  quest turn-ins that touch several factions unfold as one nested popup under their header
- **Hover tooltips** with the skill's description, Blizzard's weapon-skill and Defense numbers,
  faction progress and your session totals
- **Edit Mode** support: move, resize and snap like Blizzard's own UI elements, per layout
- Options panel (Esc > Options > AddOns) and slash commands

![Styles built from WoW: Forever's Professions and XP bar art](previews/forever_styles.png)

![Hover tooltip for Defense](previews/tooltip_defense.png)

## Install
Copy the `ProgressionToast` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
In game, `/progressiontoast` (or `/ptoast`) opens the options and `/progressiontoast test` shows samples.

Formerly called SkillToast: if you have it installed, delete the old `SkillToast` folder.

Full docs (commands, how it's built, adding a style): [ProgressionToast/README.md](ProgressionToast/README.md)

## Tests
The suite drives the addon against a mock of the WoW API with Lua 5.1:
```
pip install lupa
python tests/run.py
```
