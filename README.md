# HammerCore

The shared foundation for Consecrated Hammer's World of Warcraft addons:
Salve, CheckMark, Speedster, HammerLink, Buffsmith, Loreforge, Barforge and
Dovetail. It gives each addon the same settings window, theme, commands, chat style, startup message,
minimap button and reference pages, so they feel like one family.

HammerCore is **not** an addon and is **not** installed by players. Each
addon vendors a pinned copy under `Libs/HammerCore/` and loads it into its
own private namespace, with no LibStub and only one small global, for the
shared What's new window. Every addon can each run a different HammerCore
version without affecting one another.

## Starting a new addon

```sh
python3 tools/new_addon.py Anvilwise --command anvil
```

The scaffold contains:

- Retail and Forever TOCs;
- HammerCore vendored and wired in;
- one example page and one command;
- a test, Lint and a guarded Release workflow;
- `.pkgmeta`, a changelog and the GPL licence.

Add `Textures/Anvilwise.tga`, run the test, commit, then create the GitHub
repository.

## Using it in an addon

List the library first in both TOCs:

```
Libs\HammerCore\HammerCore.xml
Core.lua
```

Declare the addon, add its pages and commands, then start HammerCore once
saved variables are loaded:

```lua
local addonName, ns = ...
local HC, UI = ns.HammerCore, ns.HammerCore.UI

HC:Init({
    name = "Anvilwise", command = "anvil", aliases = { "aw" },
    savedVariable = "AnvilwiseDB",
    db = function() return ns.db end,
    icon = "Interface\\AddOns\\Anvilwise\\Textures\\Anvilwise",
    legacy = { startupMessage = "showStartupMessage" },  -- old keys to adopt
    diagnostics = function() return "report text" end,
    status = function() return "status text" end,
    about = { note = "NOTE", tips = { "..." }, credit = "..." },
    minimap = { rightClick = fn, rightClickLabel = "lock" },
    -- Optional leftClick / leftClickLabel override the default settings click.
    -- page (a name or function) picks the settings page the button opens.
    toggle = { help = "Show or hide the frame", run = fn },
    resetPosition = fn,
    railButton = { label = fn, run = fn, active = fn },  -- optional rail action
    hideInCombat = true,                                  -- optional
    whatsNew = {                                          -- optional
        { version = "1.4.0", items = {
            { text = "Anvils now shine.", page = "General" },  -- page adds a button
        } },
    },
})

HC.Commands:Add({ name = "scan", section = "Bags", help = "Rescan bags", run = fn })
HC.Settings:NewPage({ name = "General" }, function(panel, y)
    _, y = UI.Check(panel, "Enabled", "Hint.", y, get, set)
    return y
end)

-- in ADDON_LOADED, after ns.db exists:
HC:Start()
```

Minimap collectors may reparent the button into their own tray. HammerCore
keeps reporting intended visibility through Show/Hide, but leaves positioning
to the collector until the button is parented back to the minimap.

### What every addon gets

| Area | Standard |
|---|---|
| Chat | `Name:` prefix in `|cffd4af37`; `HC.Print(message)` |
| Login | `Name v1.2.3 loaded - type /cmd for settings, /cmd help for commands` |
| Core commands | `/cmd`, `help`, `version`, `about`, `debug`, `startup [on\|off]`, `minimap [on\|off]`, `reset position`, `reset settings`, `quiz`, plus `whatsnew [reset\|sound]` with `spec.whatsNew` and `setup` with a welcome window (hidden: `theme`, `quiz timer`) |
| Shared verbs | `toggle`, `lock`, `unlock`, present only when the addon supplies them |
| Settings rail | Addon pages under CORE, a divider, then REFERENCE: addon reference pages, Commands, Troubleshooting, About (Theme is withheld for now) |
| Visibility | "Show startup message", "Show minimap button", "Minimap right-click" (Menu or Settings) and "Settings search", plus `spec.visibility(panel, y)`. The page goes last in CORE unless placed with `HC.Settings:AddVisibility()` |

With `spec.whatsNew`, the first login after an update opens a short list of
the highlights for every release newer than the one the player last saw. A
fresh install records the version silently, releases without highlights never
open it, combat delays it, and `-devN` counts as its base version. An existing
profile with no record (an update from before What's new) sees only the
current release. A highlight added to a release the player has already seen
shows on its own, so dev builds pick up each new highlight. Highlights that
open the same page share one button.
Players get `whatsnew`, a Visibility toggle and an About button, which show
only that addon.

After an update, every Consecrated Hammer addon with news shares one window,
"What's new in Consecrated Hammer addons", with a section per addon. It's the
one place HammerCore copies share anything: each copy leaves its unseen
highlights in the `ConsecratedHammerWhatsNew` global at login, the first timer
to fire draws them all with the newest renderer loaded, and each addon still
records what it has seen in its own saved variables. Keep the highlight shape
stable, since an older copy may draw a newer addon's entries.

The same highlights fill a **What's new** page at the top of REFERENCE, newest
first, each release in its own card, with a quest-style "!" on its rail button until the player opens it after an update
(**Show unread marker** on Visibility). A release can add
`date = "2026-11-08"` and `history = true`. History entries are highlights
written after the fact: the page lists them under Earlier releases, the popup
never shows them, and `whatsnew_check.py` doesn't require entries for every
patch around them.

**Minimap menu.** Right-clicking the minimap button opens a menu: "<Name>
settings", "Profiles" when the addon uses profiles, then a line and the
addon's own items from `minimap.menu` (a function or a table of `HC.Menu`
items). `HC.Minimap:OpenMenu(anchor)` opens the same menu from another frame.
"Minimap right-click" on Visibility switches it to opening settings. An addon
that still passes `minimap.rightClick` keeps its own behaviour, and the
setting is hidden.

**Data bars.** `spec.broker = {}` adds a launcher to Titan Panel and anything
else that reads LibDataBroker. With `text = true` it's a data source, and
`HC.Broker:SetText(text)` changes what it says. `tooltip(tooltip)` adds lines
on hover, and `leftClick` replaces the minimap button's. HammerCore uses the
library the bar brings and never embeds it, so with no bar nothing happens.

**Settings search.** A search box at the bottom right of the settings header
finds any setting by page, tab, label or tooltip and jumps to it with
`Settings:Focus`. `HC.Settings:Search(query)` returns `{ page, tab, label,
text }` matches, with the tab name in the displayed result on multi-tab pages.
A section hidden by a parent setting can set `section.hcParentRow` to that
setting's row frame. Its indexed children remain searchable; focusing one
pulses the nearest visible parent setting. Sections must forward
`hcHeaderOwner` from their parent so their rows join the page index.
Every new setting must register through `UI.Row` (including the standard
controls) or `UI.RegisterRow(parent, row, label)` for custom controls. Labels
must be unique within each page body or tab, since the index uses labels as
keys. Add relevant synonyms to the row hint so players can search using
familiar terms. Test that new labels and key synonyms return the intended
control, and that gated children focus their visible parent.
"Settings search" on Visibility hides it.

**Profile scope.** Main pages show the active profile by default. A page can
set `spec.profileScope = false` for shared settings, or provide a function of
the selected tab returning false when that tab has no per-profile settings.

**Welcome window.** `HC.Welcome:Register(spec)` before `HC:Start` gives the
addon a small setup window: a banner, a tagline, a short intro, then one row
of choice buttons per setting. The current value is highlighted and a click
applies it straight away. Defaults are already in place, so Done, Esc or
closing keeps them. A new install sees every row; an update sees only rows
whose `since` is newer than the last welcome, and nothing at all if none are.
It opens a few seconds after login, never in combat, and replaces that
login's What's new popup (the release stays on the What's new page). Welcome
windows from several addons queue, and the shared What's new waits for them.
Players get `setup`, plus "Setup on new features" and **Run setup again** on
Visibility. See the top of `src/Welcome.lua` for the spec.

HammerCore keeps its state in `db.hammerCore`, and on first run adopts the
keys named in `spec.legacy`. `reset settings` clears `spec.savedVariable`
and reloads, unless the addon supplies `spec.resetSettings`.

### When to show

`UI.ShowWhen(panel, label, hint, y, spec)` is the one menu for when a bar,
button or window shows. It has Always, Never, match all or any, and a Show and
a Hide tick for each condition. The addon saves one rules table, kept tidy with
`HC.ShowWhen.Clean`. `ShowWhen.Driver(rules)` gives the state driver for a
protected frame, and `ShowWhen.Matches(rules)` answers for any other frame.
Call `ShowWhen.Watch(fn)` once and rebuild drivers from it: places, leading
and flights can't be read by a driver. `spec.without` leaves out conditions
that make no sense for the addon. See the top of `src/ShowWhen.lua`.

### Controls

`HC.UI` provides `Check`, `Switch`, `Link`, `CellAction`, `Slider`, `Dropdown`, `MultiSelect`,
`SearchPicker`, `TextInput`, `Button`,
`SelectButton`, `Header`, `SectionLabel`, `Text`, `Card`, `PageLink`,
`AttachHint` and `ShowColourPicker`. Each builder takes `(panel, ..., y)`
and returns the control and the next `y`. `CompactSelect` and `Stepper`
take `(parent, label, hint, x, y, ...)` instead, for cards and
multi-column rows: a small title above a select, or a number with `-` and
`+` (shift-click steps by 5).

The window has a rail (brand, pages, version), a header band with the page
title, description, Window scale (0.7 to 1.3) and close button, and a footer
with Reload UI, support links and Close. Pages can split into tabs across
the header with `spec.tabs = {{ name = "...", build = fn, columns = 2 }}`,
and `spec.pinned = { height, build(frame) }` adds an area above every tab,
such as a live preview the tabs share. Settings pages lay rows out two to a
line in alternating stripes; reference pages stay single column, and
`spec.columns = 1` (or `UI.Columns(panel, 1, y)`) opts a page or section
out. `UI.Flush(panel, y)` closes a half-filled row;
headers, text and cards flush for you. `Check` draws a `UI.Switch` toggle
(Classic keeps the checkbox), `UI.CellAction(row, text, width, hint)` adds a
small button inside a switch row, `UI.ActionButton(panel, y, text, onClick)`
puts a page action on its own line in line with the page reset, and `UI.Link(parent, text, onClick)` is an
underlined text link.

Support links come from `HC.Settings.LINKS` (Discord and Buy me a coffee), led
by the addon's CurseForge page when its TOC has `## X-CurseForge: <url>`.
`spec.links` replaces them and `false` hides them; players can hide them with
**Show support links** on Visibility. Clicking one opens `HC.Dialog:Link`, a
read-only box with the URL selected for Ctrl+C.

A page can add `headerAction = { text = string or fn, onClick, hint }` for its
own button in the header, and `HC.spec.onSettingsShown` runs when settings
open. `UI.CloseButton(parent, onClick, size)` is the header's X.
`UI.ClearButton(box, onClear)` puts a small x in a search box while it has text;
call it after setting the box's scripts.

`HC.Bindings.Page(panel, y, spec)` is the shared Key Bindings page: bound
items on the left with their key and a remove button, the pool on the right
as sections of tiles. The spec supplies `pool()` (sections of
`{ title, items, empty? }`, items `{ id, name, icon, detail? }`), `bound()`
(`{ id, name, icon, key }`), `bind(item, key)` (return `false, message` to
refuse, or `false, message, replace` to also offer a **Replace** button that
calls `replace()`), `unbind(id)`, and optionally `clearAll`, `inputs`
(`{ keys, mouse, wheel }`), `label`, `tooltip`, `empty`, `poolTitle` and
`poolHint`. `HC.Bindings.Capture:Start(spec)` is the "press a key" prompt on
its own, and `HC.Bindings.Label(key)` turns `SHIFT-BUTTON4` into
"Shift+Mouse 4".

Items can carry their own `inputs`, overriding the page's.
`HC.Bindings.BindCommand(command, key, replace?)` binds a game key to a
command from the addon's `Bindings.xml` and saves it. It returns `true`, or
`false, message` plus `"conflict"` when the key belongs to something else
and passing `replace` would take it. `ClearCommand(command)`,
`CommandKey(command)` and `CommandLabel(command)` round it out. All refuse
in combat.

`UI.SetScope(panel, "profile")` marks subsequently built settings with a small
profile glyph, including settings in child sections. Use `"shared"` to override
an inherited scope. Add one `UI.ScopeLegend(panel, y)` near the top of a visible
page or tab. These helpers describe storage; they do not change profile keys.
Rows keep their original search labels. Shared settings are unmarked by default.

`UI.PageReset(panel, y, reset, label, scope)` confirms before applying a reset.
The optional scope names exactly what will reset; otherwise it comes from the
`Reset ...` label. A profile switch cancels the pending reset.

`spec.previewDock = true` adds **Snap preview to settings** on Visibility.
Register a plain preview with `HC.Settings:PreviewDock(frame, opts)` and route
its drag handlers to the returned controller's `BeginDrag`/`EndDrag` methods.
Call `Restore` on show and `Refresh` after resizing. Nearby edges snap with an
8-unit gap; dragging away detaches. Attached previews follow settings movement
and scale, flip sides when there is room at the opposite screen edge, and keep
their last independent position. Opening a free preview never auto-attaches it.
`opts.getPoint`/`setPoint` preserve addon-specific free-position keys; optional
`canDrag` and `isActive` callbacks keep combat or on-screen preview modes apart.
The frames remain parented to UIParent and never become secure action frames.
Each addon registers one preview controller; its dock state is private to that
addon's HammerCore instance.

`spec.profileColumns = 2` uses paired controls on the shared Profiles tabs.
Profile-management buttons and the rule editor retain full-width rows.

`HC.Dialog:Confirm(spec)` and `HC.Dialog:Prompt(spec)` are themed yes/no
and one-line text dialogs. They're plain frames rather than StaticPopups,
work in combat, and close with Escape (which counts as cancel). A prompt's
`onAccept(text)` can return a string to keep it open and show that error.
`HC.Menu:Open(items, anchor?)` opens a small click menu at the cursor or
under a frame; items are `{ text, checked?, disabled?, title?, func? }` or
`{ separator = true }`.

### Profiles

`HC.Profiles:Setup(spec)` gives an addon named profiles for groups of its
settings, plus optional auto-switching by group and instance. The addon
keeps reading its own flat keys: the values there always belong to the
loaded profile, and a switch captures them back before loading the next
one, then calls `spec.apply(name, reason)` so the addon can redraw.

```lua
HC.Profiles:Setup({
    groups = { { key = "position", label = "Position", keys = { "point" }, default = true } },
    defaults = function() return ns.defaults end,
    seed = { { name = "Party", values = { previewUnits = 5 } } }, active = "Party",
    rules = { { profile = "Party", min = 1, max = 5 } },   -- starter auto-switch rules
    apply = function(name, reason) redraw() end,
    unsafe = function() return InCombatLockdown() end,     -- switches wait while true
})
```

- Call `HC.Profiles:Ready()` once saved variables exist (in `ADDON_LOADED`,
  before `HC:Start()`). It repairs the saved shape, seeds the starter
  profiles the first time and loads this character's profile.
- Every group is saved per profile; players don't choose. Say what a
  profile saves in the page's `extra` rows.
- `HC.Profiles:NewPage({ extra = fn })` adds the standard Profiles page:
  management, the addon's `extra` rows, then
  Auto-switch with editable rule cards. `HC.Profiles:Selector(panel, y)` is
  the Profile dropdown and Save as new button for the top of another page.
- `HC.Profiles:MenuItems()` returns menu items for quick switching, and
  Setup registers `/<cmd> profile [name]`.
- Auto-switch (off by default) is Off, Automatic or Ask first, with
  first-match rules on group type, size, instance type and whether size
  comes from the instance or the group. Which events trigger it, what a
  declined prompt does, prompting in combat and how long a manual pick
  holds are all settings. Everything lives in `db.hcProfiles`.

Every colour goes through `HC.Theme` roles (`T.Surface`, `T.Fill`,
`T.Text`, `T.Code`), never literal values. Settings text is one line and
does not wrap.

### Lore quiz

`src/QuizData.lua` initialises and decodes the shared question library. Each decoded entry is
`{ "Question", "Correct", "Wrong", "Wrong", "Wrong", era = ?, class = ?, race = ? }`,
with the correct answer always second. `era` is `"both"` (the default),
`"classic"` (WoW Forever) or `"retail"`. `class` and `race` take client
tokens such as `PALADIN` or `Draenei`. The client's era comes from
`spec.clientLabel` (anything containing "Forever" is Classic), or from
`spec.era`. `tests/test_quiz.lua` validates every entry.

The pool is split into generated `src/Quiz_<category>.lua` files, loaded
after `QuizData.lua` initialises the shared table. Curated source rows live in
`data/quiz/*.jsonl`; run `python3 tools/generate_quiz.py` after editing them,
or `--check` to verify the generated files are current. Each added row keeps
a stable ID, source URL, explicit client tag, difficulty and one or more
category tags. An entry appears once even when several categories match.

**Question IDs never change.** Loreforge picks its daily question from the
IDs, so `data/quiz/ids.txt` records every ID that has shipped. The generator
adds new IDs to it, and `--check` fails if a shipped ID has gone missing or
a new one isn't recorded yet. Fixing a typo or a wrong answer keeps the ID; a
different question gets a new one. To drop a bad question, set
`"retired": true` on its row: it leaves the bank but its ID stays reserved.
`classic` specifically means WoW Forever, not every Classic-derived client.

Generated category files use lightweight seeded byte obfuscation to discourage
casual peeking at questions and answers. They decode when the library loads,
without a bit library or external dependency. This is not secure encryption;
the decoder and data are both present on the client. Readable JSONL is maintainer
source and is excluded from client staging. `tests/test_quiz_roundtrip.py`
compares every decoded field with that source under Lua 5.1.

Loreforge uses these tags for hosted games without filtering by the host's
class or race. The solo quiz still uses the character filters. It now has six
result lines per score, chosen once when a run ends; repeating a score avoids
the previous line for that score during the current login session.

### Flights

`HC.Flights` tracks flight paths for any addon that asks. Pass
`flights = true` to `HC:Init`; addons without it hook nothing.

- `HC.Flights:Current()` returns the flight in progress, or nil:
  `from`, `to`, `elapsed`, `seconds`, `remaining`, `source` (`learned`,
  `libtaxidata` or `unknown`), `early` and `resumed`. `seconds` and
  `remaining` are nil when the time is unknown.
- `HC.Flights:Estimate(slot)` gives a destination's time while the flight
  map is open: seconds, source and the route.
- `HC.Flights:OnTakeoff(fn)` and `HC.Flights:OnLanding(fn)` call back with
  the same table. Landing adds `learned`, and `early` after an early
  landing. A reload mid-flight comes back as a `resumed` flight with no
  route or time.

Times come from a learned time for the route first, then LibTaxiData's leg
lengths (`LibTaxiData_API`) at 30.4 yards a second, sped up 20% by Frequent
Flier, then unknown. Normal landings of 10 seconds or more are learned;
early landings aren't.

Learned times are shared by every flights addon through the
`ConsecratedHammerFlights` global. Each addon still saves them in its own
HammerCore state, merged at start, so removing one addon loses nothing.
They're stored at normal speed, so one entry serves both speeds.

HammerCore never needs LibTaxiData, but an addon that turns flights on must
declare it in every TOC (`## Dependencies` or `## OptionalDeps`) and in
`.pkgmeta` (`required-dependencies` or `optional-dependencies`). `check.py`
fails otherwise. Required makes the CurseForge app install it; optional only
offers it. Choose optional while LibTaxiData lacks a build for a client the
addon supports, or the game won't load the addon there.
An addon that only needs takeoff and landing passes
`flights = { estimates = false }`: no flight times, nothing saved, and no
LibTaxiData declaration needed.
Diagnostics gain a Flights section, and Troubleshooting gains a Flight
times section: whether LibTaxiData is installed, routes learned, and a
**Get LibTaxiData** button with its CurseForge link.

### Themes

**The Theme page and `theme` command are withdrawn for now**, and Classic is
switched off (`available = false`) until it is reworked. Tests switch it on
to keep it building. When enabled, the two themes are chosen per addon on the
Theme page and applied after a reload:

- **Modern**, the flat slate look Salve introduced.
- **Classic**, Blizzard's look circa 2004: dialog-framed windows,
  tooltip-bordered cards, red panel buttons, the classic checkbox and
  slider, and gold headings.

A theme is a colour table plus optional `surfaces`: framed backdrops keyed
by background role, used for bordered panels. `UI.Button`,
`UI.CheckButton` and `UI.Slider` switch to Blizzard templates and art under
Classic. Everything else follows from the colour roles.

### Painted themes

An addon opts in with `skins = { default = "ivy" }` in its spec. Its settings
window then gets a **Themes** page (`src/Gallery.lua`), last in the side menu. It
has a card for every theme, in the groups `Skin.GROUPS` lists, then Seasonal,
with a tab for each. Random cards fade through the themes they draw from, unless
**Theme effects** is off. A card's picture is the theme's `Thumb.blp`, which
`build_skins.py` cuts from its art, so a new theme gets a card by itself.
WoW Forever adds Match race first and starts there. `Skin.RACES` has a theme for every race
on Forever. Retail has more races than there are themes, so it starts on the
addon's `default`. A pick is for every character, is saved as
`hammerCore.skin` and shows straight away. Random draws a
different painted theme each time settings opens, never Plain, never a holiday
theme and never the same one twice running. **Random general** and
**Random race** draw from their own group, and General's includes Plain. Addons that don't opt in look the
same as before and don't ship the art, which adds about 21 MB on disk.

A holiday can bring its own theme. `Skin.SEASONS` lists them with their first
and last days, by the realm's calendar: Winter Veil runs from 15 December to
2 January. It takes over the next time settings opens and never touches the
player's pick, so that's back by itself afterwards. Picking another theme sets
the holiday aside until next year, and **Seasonal themes** turns them all off.

- `T.Surface` paints panels, fields and buttons by background role. Pass
  `"flat"` for anything on the game screen itself, such as a floating button.
- Each theme has its own settings window and pop-ups, built when it's first
  picked and kept for next time (`src/SkinSwap.lua`). Page builds therefore run
  once per theme. A page that keeps handles on what it built in locals sets
  `panel.hcRestore` to pick them up again when its window returns.
- An addon's own windows join in with `HC.Skin.Own`: name the fields Create fills
  in, and how to tell it's open, hide it and show it. Call
  `HC.Skin.CatchUp(owner)` at the top of Create. A window that says it's `busy`
  keeps its look until it next opens. `src/SkinSwap.lua` has an example.
- `T.Header` draws the title strip on such a window, and `T.Opacity` fades a
  painted window's board without fading its frame or words. It returns false on
  a plain window, where the addon fades its own fill.
- `src/SkinLife.lua` adds the movement: glows, flames and leaves that bend, and
  drifting sparks. `LIFE` in `tools/build_skins.py` says what moves and where.
  It runs only while the window is open, and **Theme effects** turns it off.
- `Visitor.lua` puts something small from the theme beside More addons until the
  player has opened that page, and again when the list gains an addon. Its pictures
  are in `Textures/Visitors.blp`, built from `art/visitors.webp` by
  `tools/build_visitors.py`. A new theme needs a picture there and an entry in `KINDS`.
- `src/SkinScene.lua` runs what builds up at the foot of the menu: the timing,
  clicking and shuffling every theme shares, and drawing for the painted scenes.
- `src/SkinScenes.lua` has the Moonwell, Forge, Crypt, Totem, Tusk, Voodoo and Winter Veil scenes, and
  `src/SkinScenes2.lua` has Stable, Castle, Cog and Zephyr. Add a function to a
  theme's `endings` and it joins the rotation. Their sprites are `scene` in
  `LIFE` in `tools/build_skins.py`.
- `src/SkinHeap.lua` is Ivy's falling leaves: they hang, drop, pile up and get
  cleared. Add another way to clear them to `CLEARING` and it joins the rotation.
- The masters are in `art/skins`, made with OpenAI's image generator. Run
  `tools/build_skins.py` after changing one (it needs Pillow and NumPy). It
  writes `skins/` and `src/SkinArt.lua`, and fails if words would drop below
  4.5:1 contrast.
- `tools/sync.py` copies the art to `Libs/HammerCore/Skins`.

## Tools

| Tool | Purpose |
|---|---|
| `tools/sync.py <addon>` | Vendor `src/` into `<addon>/Libs/HammerCore`, pinned to HEAD (commit first) |
| `tools/build_skins.py` | Cut the painted themes from their masters and check that words stay readable on them |
| `tools/check.py <addon>` | Fail if the vendored copy differs from its pinned commit, or a flights addon doesn't declare LibTaxiData (required or optional) |
| `tools/toc_check.py <addon>` | Fail if a TOC does not load exactly the addon's Lua files, following XML |
| `tools/stage.py <addon>` | Stage a `-devN` build for every client the addon supports: Mythic over SFTP, Kevin's MacBook when it's awake, and Bianca where the addon is already installed. `--everywhere` adds it for Bianca, `--mythic-only` leaves the other computers alone, `--client` picks one client, `--mirror` goes through Syncthing when Mythic is off, `--discord [--note TEXT]` posts the zip too |
| `tools/mythic.py versions [Addon ...]` | Read-only: which version of each addon is installed on Mythic and in Bianca's shares |
| `tools/mythic.py check [Addon ...]` | Read-only: whether anything, usually a CurseForge update, has replaced a build `stage.py` installed. Exits 1 if so |
| `tools/mythic.py settings <Addon>` | Read-only: an addon's saved settings from Mythic. `--character NAME` shows what's saved for one character, `--find TEXT` shows matching lines, `--output DIR` keeps the files |
| `tools/mythic.py errors <Addon>` | Read-only: the Lua errors and blocked actions BugGrabber has saved for an addon, with dates |
| `tools/client_check.py <addon>` | Run the addon in a simulated Retail and Forever client, as every class, and list Lua errors, blocked actions, missing APIs and settings problems. See [Simulated client](#simulated-client) |
| `tools/spell_check.py <addon>` | Compare the addon's spell lists with the game's own tables for each client: missing IDs, wrong names, wrong classes, missing ranks, and dispels or long buffs it doesn't list |
| `tools/locale_check.py <addon> [...]` | Find code that only works in English: matching English words in item names, types or tooltips, and English fallbacks for globals neither client has. `--offline` skips the globals |
| `tools/release.py <addon> --version X` | Check that a release is ready: clean, pushed `main`, unused tag, `release_check.py` and Lint. `--publish` then tags it, waits for the build and checks the zip and the CurseForge upload. `--verify` checks a release that's already out |
| `tools/blizzard_ui.py <pattern>` | Search Blizzard's interface code for Retail and Forever, from local copies that update daily. `--client`, `--path GLOB` and `-l` narrow it |
| `tools/discord_dev.py <addon>` | Zip the staged dev build and post it to the Discord dev-builds channel (`DEV_BUILDS_WEBHOOK_URL` in the host automation env). `--dry-run DIR` builds without posting |
| `tools/rank_addons.py` | Rank the addons in `data/addons.json` by CurseForge downloads per day since launch, with pinned ones on top. `--write` saves the order and rebuilds the More addons page. Run it before syncing HammerCore for an addon release |
| `tools/generate_addons.py` | Build the More addons page's list and logos from `data/addons.json` and `data/logos/`. `--check` fails if they're out of date |
| `tools/new_addon.py <Name>` | Scaffold a new addon |
| `tools/release_check.py <addon> --version X` | Run every release check (TOCs, TOC version, What's new, vendored HammerCore, Lua and Python tests, CHANGELOG heading, clean tree) and print one PASS or FAIL. `--allow-dirty` warns instead, `--skip-tests` skips tests, `--lua PATH` uses a local Lua instead of Docker |
| `tools/status.py` | Show what's parked in every addon repo: uncommitted files, unpushed commits, vendored HammerCore, staged dev builds, `[Unreleased]` notes and CurseForge descriptions waiting to be pasted. `--write` updates the wiki's Addon status page |
| `tools/cf_description.py <Addon>` | Compare each live CurseForge description with its wiki file and fill the editor when they differ, with a screenshot. `--all` does every addon; `--save` saves and checks the result. Drives the `cf-browser` container's logged-in Chromium (see `/mnt/docker/infra/docs/cf-browser.md`) |

`stage.py` uploads each build to `.<Name>.new` beside the installed addon and
compares every file. Only when every copy matches does it rename the build into
place, and then it deletes the old copy. To go back, stage an older commit.
The MacBook goes last and on its own: if it's asleep, away or missing its
external drive, `stage.py` says it was skipped and the other copies still land.
It gets the build with `--mirror` too. Set `enabled` under `macbook` in the
targets file to turn it on or off.
The dev number is one above the highest found on Mythic, on the MacBook, in
Bianca's shares and in the local Syncthing folders. The addresses, logins and folders are
in `/mnt/docker/infra/config/wow-addons/stage-targets.json`, outside this
public repository.

Staging also refreshes the AKW code index with CUDA. If that fails it prints a
warning, and the build is still staged. `--output DIR` skips the refresh.

Run `python3 tests/test_tools.py` for the scaffold checks,
`tests/test_stage_targets.py` for staging and `tests/test_release.py` for
releases; the last two use stand-ins for SFTP and GitHub. `test_tools.py` uses Lua 5.1 on PATH when available and otherwise uses the same Docker
runtime as the release checker.

Never edit an addon's `Libs/HammerCore` directly. Change HammerCore, test,
commit, then run `sync.py`. Addon CI runs `check.py`.

`whatsnew_check.py <addon> [--version X]` fails if a dated CHANGELOG release,
from the addon's first What's new entry onwards, has no `spec.whatsNew`
entry. With `--version` (the release tag) the version being released needs
one too. Every CurseForge release gets an entry, fixes included, so release
workflows run this before packaging.

## Tests

```sh
docker run --rm -v "$PWD:/r" -w /r nickblah/lua:5.1-alpine lua tests/test_core.lua
docker run --rm -v "$PWD:/r" -w /r nickblah/lua:5.1-alpine lua tests/test_profiles.lua
docker run --rm -v "$PWD:/r" -w /r nickblah/lua:5.1-alpine lua tests/test_flights.lua
python3 -m unittest discover -s tests -p 'test_*check*.py'
python3 tests/test_tools.py   # needs lua5.1 and a committed checkout
```

`tests/wow.lua` is a small headless WoW API. It is vendored into each addon
as `tests/hammercore/wow.lua` for its own tests.

### Simulated client

`tests/client.lua` builds on `wow.lua` to act more like the game. Values
Blizzard's docs mark as secret raise an error when they're compared, protected
frames refuse changes in combat, and only the APIs and events of the chosen
client exist. `tools/client_check.py <addon>` logs in, opens every window and
settings page, flips every switch, then goes through zoning, a dungeon, combat,
death, flying, form and talent changes, logout and a reload. It takes about
seven seconds an addon and needs `lua5.1` and Blizzard's code, which
`blizzard_ui.py` downloads.

- `--client`, `--class` and `--quick` narrow the run. `--unrun` lists functions
  that never ran, because a clean result says nothing about those.
- `fit` findings are estimates of text width and don't fail the check.
- It can't notice `if secret then`, or a secret compared with an ordinary value.
- `<addon>/tests/client_setup.lua` can add stand-ins, such as another addon.
- Settled findings go in `<addon>/tests/client_check_ignore.txt`, and in
  `spell_check_ignore.txt` for `spell_check.py` or `locale_check_ignore.txt` for
  `locale_check.py`.

## Licence

GPL v3. See [LICENSE.txt](LICENSE.txt).

### Editable slider values

`UI.Slider` supplies an editable numeric field beside its track. Enter or focus
loss commits; Escape restores the prior value. Input is clamped and snapped
to the slider range and step. Half-column cells use a shorter track. Optional
last argument `inputScale` keeps display units consistent while editing: use
`100` for a percentage formatter backed by a 0..1 value. Existing callers
remain compatible and default to raw numeric units.

### Stable-version update reminders

Visibility > Updates > **Update reminders** shares the installed stable version
with party/raid/guild peers and prints one chat line per login if a newer release
is heard. It defaults on, uses each addon's existing settings scope, and is
independent of startup chat and What's new. Turning it off stops both version
sharing and reminders. Development/alpha/beta/test builds never participate.
Recent newer versions are remembered for up to 72 hours; updating clears the
reminder. See [the protocol and lifecycle](docs/update-reminders.md).
