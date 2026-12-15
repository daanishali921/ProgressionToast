# ProgressionToast

Minimal, native-looking popups for skill-ups and reputation changes in WoW: Forever.

## Install
Copy this `ProgressionToast` folder to `World of Warcraft\_forever_\Interface\AddOns\`.
In game: `/progressiontoast` (or `/ptoast`) opens the options, `/progressiontoast test` previews.

Formerly called SkillToast. If you had it, delete the old `SkillToast` folder so you don't get two of every popup;
settings start fresh under the new name.

## Commands
| Command | What it does |
|---|---|
| `/progressiontoast` | Open the options panel |
| `/progressiontoast test` | Play every kind of sample popup |
| `/progressiontoast test <weapon\|profession\|reputation\|standing\|turnin>` | Play one kind |
| `/progressiontoast style <key>` | Same style for every popup: `classic`, `line`, `strip`, `tag`, `skillbar`, `castbar`, `profbar`, `xpbar`, `gilded`, `card` |
| `/progressiontoast style <weapon\|profession\|reputation> <key>` | Style for one kind of popup |
| `/progressiontoast unlock` / `lock` | Move and resize outside Edit Mode |
| `/progressiontoast size <0.5-2>` | Set the size |
| `/progressiontoast resetpos` | Back to the default spot |
| `/progressiontoast sound` | Sound on every skill-up |
| `/progressiontoast reset` | Restore defaults |

## How it's built
```
ProgressionToast.lua   core: settings (ProgressionToastDB), event bus, style registry, shared helpers + media
Skills.lua       watches the skill list, fires SKILL_UP {name, id, cat, gain, rank, max}
Reputation.lua   watches C_Reputation, fires REP_CHANGE {kind="rep", ...} and REP_GROUP {name, head, children} for turn-ins
Widgets.lua      Forever-art helpers: profession bar (animated per-profession fill + flare), art lookups
Tooltip.lua      hover tooltips: game description, Blizzard's weapon-skill numbers, live Defense avoidance
Toasts.lua       style-agnostic manager: stacking, merging, max-on-screen, fades, sliding, bar easing
Styles\*.lua     one file per look; each calls ns:RegisterStyle(...)
UI.lua           widget kit shared by the options panel and the Edit Mode dialog
Snap.lua         Edit Mode-style snapping (port of Blizzard's magnetism rules), red guide lines
Mover.lua        move/resize: Edit Mode box, drag, corner grip, settings dialog, per-layout positions
Options.lua      settings panel + slash commands (style buttons are generated from the registry)
```
Modules only talk through `ns:On(event, fn)` / `ns:Fire(event, ...)`:
`INIT`, `SKILL_UP`, `REP_CHANGE`, `REP_GROUP`, `SETTINGS_CHANGED`.

## Previewing in game
The options panel (Esc > Options > AddOns > ProgressionToast) has a Preview button on each style row and a
Preview row with one button per moment: weapon skill, profession, reputation, standing up, quest turn-in, or
everything. Samples play where the popups really appear, at their real size, lifted above the settings window.

## Reputation window style
The default for reputation: each popup is a row of Forever's own Reputation window (C > Reputation),
the faction name in white and the window's bar in the standing colour with the standing inside it.
It uses Blizzard's ColoredProgressBarTemplate, the template the window itself uses, so it matches exactly.
It can be picked for skills too (the bar then shows rank / max).

## A style per kind of popup
Weapon skills (with Defense), professions and reputation each have their own style, picked in the options
panel or the Edit Mode dialog. Secondary skills (Fishing, Cooking, First Aid) go with professions; other skills
(languages, armor) go with weapons. The Edit Mode box is sized for the largest of the three.

## Adding a style
1. Create `Styles\MyStyle.lua`:
```lua
local ADDON, ns = ...
ns:RegisterStyle("mystyle", {
    name = "My style",                 -- shown in the options panel
    width = 200, height = 16, spacing = 4,
    Create  = function(f) end,         -- build textures once (frames are pooled and reused)
    Update  = function(f, d) end,      -- set text/colours; d = {name, icon, gain, rank, max, cat, ...}
    Animate = function(f, d, elapsed) end, -- optional, every frame: d.disp (eased rank), ns.Glow(d)
})
```
2. Add `Styles\MyStyle.lua` to `ProgressionToast.toc` (before `Options.lua`).

It appears in the options panel and in `/progressiontoast style` automatically.
Helpers for styles live in `ProgressionToast.lua`: `ns.MakeBar`, `ns.SetBarRange`, `ns.SetBarColor`,
`ns.MakeSpark`, `ns.PlaceSpark`, `ns.Gradient`, `ns.GainText`, `ns.ValueText`, `ns.IsCapped`, `ns.Glow`, `ns.Media`.

## Styles drawn from WoW: Forever's own art
- **profbar** — the rank bar from the Professions window (K): `Professions-skillbar-bg/frame`, the
  profession's animated `Skillbar_Fill_Flipbook_<Profession>` (2s loop) and `Skillbar_Flare_<Profession>`.
  Weapons and skills without their own art use `Skillbar_Fill_Flipbook_DefaultBlue`, like the window.
- **xpbar** — pieces of `Interface\HUD\UIExperienceBarCamelot` (Forever's XP bar).
- **gilded** — gold-swirl bar, segmented track and gems from `Interface\Professions\Professions12`.
- **card** — a band of `Interface\Professions\ProfessionBackgroundArt<Profession>` (the Professions window cards).

Named atlases are used when the client has them (`C_Texture.GetAtlasInfo`); otherwise the file + measured texcoords.

## Moving and resizing (Edit Mode)
Open Edit Mode (Esc > Edit Mode). ProgressionToast shows a box with Blizzard's Edit Mode highlight and
three sample popups held on screen. Drag the box to move them, drag its corner to resize, click it
for a small settings dialog (style, size, how many, time on screen, stack direction).
Each Edit Mode layout remembers its own position (turn off in options to share one position).
Outside Edit Mode, `/progressiontoast unlock` gives the same box.

Snapping works like Edit Mode's: within 8 pixels it snaps to the screen edges and centre lines, the
grid (when Edit Mode shows it), and the edges and corners of other Edit Mode elements. Red lines show
the snap while dragging; it applies on release. In Edit Mode it follows Edit Mode's own Snap checkbox;
hold Shift to place freely. Blizzard's frames are only read, never moved or changed.

ProgressionToast only listens to Edit Mode (`EventRegistry` "EditMode.Enter"/"EditMode.Exit",
`EDIT_MODE_LAYOUTS_UPDATED`, a `hooksecurefunc` on `SelectSystem`); it never calls into Edit Mode,
so it can't taint Blizzard's frames.

## Hover tooltips
Hover a popup to see the skill's details (hovering keeps it on screen; clicks still pass through):
- the game's own description of the skill (from `C_SkillInfo`), rank, and points gained this session
- weapon skills: hit/crit against same-level enemies and level-63 raid bosses, using the formula from
  Forever's own Skills tab (0.04% per point of difference), in the game's own wording where available
- Defense: your current dodge/parry/block, read live from the game (Forever doesn't publish per-point values)
- professions: rank tier (Apprentice/Journeyman/Expert/Artisan) and a trainer reminder at the cap

## Reputation
Reputation gains and losses pop up like skill-ups (losses in red; turn them off with "Also show reputation losses").
A faction you've never had reputation with gets its full bar too, once the game lists it. They don't count toward
"Most skill popups at once" and are never pushed off by it, so every faction that changed is shown. Read the way Forever's own
Reputation window reads them (`C_Reputation`, forever branch of Blizzard's UI code): standing names from the
game (`FACTION_STANDING_LABEL1-8`), colours from `FACTION_BAR_COLORS`, progress as "Friendly (1,250 / 6,000)".
Factions under collapsed headers are still tracked (looked up by ID); a never-seen faction falls back to the
reputation chat line. The Forever-art styles use Forever's own reputation fills (red, orange, yellow, green,
the same mapping as its watched-reputation bar). Hover for the faction's description, progress, how much is
left to the next standing, at-war status and your session total.

### Quest turn-ins (nested popups)
When several factions under the same header change together, for example a quest that gives
"Horde +25" and +25 to each Horde city, they arrive as one popup: the header line on top
(no bar, since headers like Horde have none) with each faction's bar unfolding underneath, one after another.
Factions are listed in the same order as your Reputation panel (remembered even while a header is collapsed),
and a faction that changes while the popup is up joins it in its place. Changes that land within 0.15 seconds
of each other count as one event. One faction on its own stays a
normal popup. Hover the header for the list, or a faction for its own tooltip; hovering any part keeps
the whole group on screen.
