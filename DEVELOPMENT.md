# Upstream: development notes

The player-facing description is in [README.md](README.md). This page covers
building, running, testing and tuning the game.

Upstream is built with **Godot 4** (GDScript, no
assets: all art and sound are generated in code).

The board has a light PlayStation 1 flavour: it renders at 480 lines (the PS1's
hi-res mode) with 15-bit colour and a subtle ordered dither, then scales up
smoothly.
The menu and the side panel use an industrial pump-station look (steel plates,
rivets, hazard stripes, a pressure gauge on the nameplate) and stay sharp so
they read well on phones. Buttons are chunky, rounded game buttons that stand
on a darker base and sink onto it when pressed (`_btn_box` in `ui.gd`). There
is no top bar in landscape: the side panel has the score (big digits beside
a star) and the pause button, and below them three matching buttons; on a
big screen the score sits large and centred in the space above the speed
gauge, the pause button at the top. On a phone (portrait) a dark bar runs
across the top of the screen, from its very top edge over the camera cutout
down to a row with the score at the left and the pause button (56 px) at the
right, below the cutout; the board starts under it (its rows slide in under
the bar), and the bar along the bottom holds just the three buttons (see
"Camera cutouts and the safe area"). The buttons
have no names on them: the speed gauge (orange), Flow-freeze (ice blue, a
snowflake) and Reveal (gold, an eye). Each icon sits in a round porthole like
the gauge's dial (an even shadow all round, so it reads as a circle), and the
charges left show in a badge in the top-right corner. So the board gets the
full height of the screen in landscape, and all of it between the two bars in
portrait.

## Deployment

Every push to `main` runs [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml):
it downloads Godot 4.7.2 and its web export templates, runs both test suites,
exports the "Web" preset and publishes it to GitHub Pages at
https://zzzteph.github.io/upstream/. A failing test stops the deploy, so the
live game stays on the last good build. You can also start it by hand from the
Actions tab (Run workflow).

One-time setup: in the repository's **Settings > Pages**, set **Source** to
**GitHub Actions**.

**Releases.** Every push to `main` also makes release `v<version>` (see
"Version" below) with three downloads, each added by its own workflow as soon
as it's built:

| File | Workflow | What it is |
|---|---|---|
| `upstream-v<version>-web.zip` | `deploy.yml` | the web build, for thenakedcat.games to host (after the tests pass) |
| `upstream-v<version>-android.apk` | `android.yml` | the signed release APK, real ads (needs the signing secrets) |
| `upstream-v<version>-windows.zip` | `windows.yml` | `Upstream.exe`, 64-bit, the game packed inside |

Whichever workflow finishes first creates the release; the others add their
file to it, and a re-run replaces its file. A newer push cancels an Android or
Windows build still running, so a release can miss those files when pushes
come quickly; run the workflow again by hand to fill it in.

**Windows.** [`.github/workflows/windows.yml`](.github/workflows/windows.yml)
exports the "Windows Desktop" preset: one `Upstream.exe` (about 110 MB, 35 MB
zipped) with the game packed in, the project's icon and the version in its
file details (made on Linux: Godot edits the exe itself, no rcedit or Wine).
Before zipping it, the workflow starts the packed game with the Linux engine
for a few seconds, to catch a broken pack. The exe isn't code-signed, so
Windows SmartScreen asks "Run anyway" the first time. The window opens at
1280 x 800 and can be resized or maximised; saves go to
`%APPDATA%\Godot\app_userdata\Upstream`.

## Run it

- **Editor:** open this folder in Godot 4.7 (tested with 4.7.2) and press F5.
- **Browser:** Project > Export > Web (the preset is included, single-threaded,
  so any static host works). Then serve the folder over HTTP, for example:

  ```bash
  cd build/web && python3 -m http.server 8000
  ```

  and open http://localhost:8000. A Godot web build can't be opened straight
  from disk with `file://`.
- **Phones and tablets:** the same web build works with touch. The layout
  switches to portrait (controls in a bar under the board) or a compact sideways layout,
  and text and buttons scale to the screen.

## Frame rate

Play runs at up to 60 frames a second, and the menu, pause and game-over
screens (slow animations only) at 30 (`_cap_frame_rate` in `main.gd`):
phones with 120 Hz screens would otherwise draw twice as often and burn the
battery. Headless runs (the tests) are never capped. The aim is that play
feels instant even on a cheap phone and a still screen costs next to nothing,
so every frame is kept small and nothing is drawn that didn't change:

- **A frame is only drawn when something on screen changed.** The game runs
  in Godot's low-processor mode (`_ready` in `main.gd`): the scripts still
  run at the frame cap, but if no node changed, the frame isn't drawn at all.
  The pause screen and the game-over screen (once the leak has played out,
  2 s) then draw nothing until you touch them. This only works while nothing
  touches a node every frame: a `queue_redraw()`, or a position, modulate or
  text set to a new value - even on a hidden node - redraws the whole screen.
  Redraw only on a real change (Valvy's pointer only moves in play; the NEW
  BEST! pulse only runs while it shows). `tools/perf/bench.sh` reports the
  share of frames drawn in each phase.
- **The board isn't drawn when it can't change:** behind the menu (it covers
  the whole screen), while paused and on a settled game-over screen it is
  drawn once more and its viewport stops updating. A notification that the
  app is back (after an ad, or from the background) draws it afresh.
- **The screen is kept on only while the water runs** (Valvy's runs too); on
  the menu, pause and game-over screens the phone dims and sleeps on its own
  timer (`DisplayServer.screen_set_keep_on`, phones only).
- **The menu's wall, pipes and floor are one texture:** they never move, so
  `title_backdrop.gd` draws them once per layout into a SubViewport (about
  800 draw calls), copies its pixels into a plain texture (a render target
  also keeps a depth buffer, twice the memory) and frees the SubViewport. The
  menu then takes about 380 draw calls a frame instead of 1,160, mostly the
  buttons, the nameplate and Valvy. The texture (8 MB at 1080 x 1920) is
  freed during a run. Only the water in the loops is redrawn each frame (and
  the floor strip over it, copied from the texture), and Valvy's speech bubble
  only while it fades.
- **Text is drawn from distance fields.** The font (Open Sans ExtraBold) is
  imported as a multichannel signed distance field (MSDF): one set of
  33 px glyphs serves every size and outline width, sharp at any scale. A
  normal font keeps a separate glyph texture for every size and outline width
  (4 MB each on a phone): about 40 MB for this game's text at the menu and
  pause screens, now about 6 MB for all of it. Making a glyph's distance field
  is slow (several ms each on a phone), so the importer makes all of them once
  and stores them in the imported font (`preload` in its `.import` file,
  written by `tools/fonts/preload_chars.py` from the game's strings):
  the game never makes one while it runs, so a letter showing up for the
  first time can't cause a hitch. Added text with a new character? Run that
  script and import again; `run_tests.gd` fails until you do. The range is
  26 px, enough for outlines up to 0.39 of the font size (the thickest is
  0.36). At 33 px (not 32) Godot packs the glyphs into 512 px textures
  instead of 256 px ones: six instead of 24, the most used letters first, so
  a line of text draws from fewer textures in fewer draw calls. Godot's own emboldening (`variation_embolden`) mustn't be used with
  it: emboldened outlines cross themselves at sharp corners, and distance
  fields show that as small arrows inside letters.
- **The sounds are made in about 40 ms at start** (`sfx.gd`): one tight loop
  per waveform, the envelope worked out every 32 samples, the result handed
  to Godot as a float WAV that it converts natively.
- Nothing is redone that hasn't changed: static art is rasterised once into
  sprite atlases; board rows are cached and only redrawn when they change,
  and scrolling moves one parent node instead of every row; the layout is
  only worked out when the window resizes; the side panel only reformats a
  number when it changes; the board renders at low resolution.
- The tile the water is in stamps its dry pipe from the atlas and draws only
  the water as vectors.
- Bubbles in full pipes are worked out once per row change, then only moved.
  Particles live in packed arrays, not a Dictionary each. Snow and spill
  spray spawn per second, not per frame, so 120 Hz doesn't double them.
- The frost of a Flow-freeze is drawn once, then moved and faded.
- The backdrop uses a table of random numbers and skips whatever is behind
  the board or panel. The full-screen flash layer only exists while flashing.
- About 180-290 draw calls a frame in play on a 1080 x 1920 phone screen.
- **Quality steps down by itself** (`quality` in `main.gd`): after 3 s of
  slow frames (under ~45 a second) while playing, the decorative motion goes
  (background bubbles and decorations, bubbles in pipes, particle glow);
  if it's still slow, the board renders at 3/4 resolution. Low-memory phones
  (2 GB or less) start at the lighter level. `?quality=0|1|2` forces it.
- The web page renders at most 2 device pixels per CSS pixel (1.5 on
  low-memory phones), so 3x phone screens don't push 2.25x the pixels.

`?prof` logs, every 2 s, how many microseconds each part of a frame takes
(game logic, each drawing layer, the panel) - in the browser too, where it
matters. About 0.25 ms of script a frame in play on a desktop CPU (about
3x that in the browser).

The solver plans on a snapshot of the visible rows in packed arrays (states
are ints, the heap is inlined): about 2-3 ms for a fresh plan on a desktop
CPU (most of it 3-4 search passes, when the route needs pipes the screen
doesn't have), 2-3 times a second while Valvy plays, and an unchanged board
reuses the last plan (40 us). It only runs in Valvy's runs, never in yours.

### Benchmark

```bash
tools/perf/bench.sh [out.json]
```

```bash
tools/perf/bench.sh --headless [out.json]
```

`tools/perf/bench.gd` plays the real game through every phase (menu,
language list, countdown, taps, Reveal, Valvy playing, holding, Freeze,
pause, the leak, game over, the second-chance panel, back to the menu) and
prints, per phase: the frame time (average, 95th percentile, worst), our own
script time by part (the `?prof` marks), draw calls, render time, the frame
cap, the share of frames drawn at all, and whether the board re-renders.
Then the cost of each action (a tap, a fresh solver plan, 40 new rows, a
language switch, starting a run...) and of the frame after it, memory after
four runs back to back (anything that grows is a leak) and during a long
run. The default run is rendered in a 1080 x 1920 window under xvfb with
Mesa's software OpenGL (its render times stand in for a slow GPU, so compare
them with each other, not with a phone); `--headless` measures the CPU alone.
It needs Godot 4.7 (`$GODOT`, default `godot`) and, rendered, xvfb-run.
`BENCH_LONG` sets the long run's seconds (default 120).

## Web page

**Loading screen.** `web/shell.html` is the page template the web export
uses (`html/custom_html_shell`; Godot's own shell with its loading screen
replaced). While the game downloads it shows the UPSTREAM nameplate from the
main menu, drawn as an SVG to the same measurements as `station_logo.gd`, on
the menu's colours: the blue rule under the name is the progress bar and the
gauge needle rises with it (a short sweep when the size isn't known yet). When
the game starts, the nameplate fades out over the menu's own.


`export_presets.cfg` adds a small script to the page head (`html/head_include`;
the same script is in the claude.ai artifact page). It caps the pixel ratio
(above), and makes sound work on phones: browsers only let audio start from
a tap, so it keeps the engine's AudioContext and resumes it on every touch
end, pointer up, mouse down, key and click (iPhones count touchend, not
touchstart), plays a one-sample silent buffer inside the tap (some iOS
versions need a sound to start there), resumes again when the page comes
back from the background, and on iPhone sets the audio session to playback
so the game is heard with the silent switch on.

## Menu and modes

The main menu shows the best score above the nameplate and a big NEW GAME
button. The nameplate's gauge is Valvy, the mascot: the same gauge with a
face as the speed gauge (`GameUI.draw_dial` draws both), big (nearly the
plate's height) in a bolted steel rim. Valvy is the pump: the menu's
background (`title_backdrop.gd`) is closed pipe loops through the nameplate.
Each leaves the plate through its top edge (the first right above the
gauge), winds round its side of the screen - in towards the middle, up to
the top, down the side, back along the bottom - and comes back into the
plate from below (right under the gauge); where there's room (a big
screen) a smaller loop runs inside each, like contour lines. They are laid
out on a grid with a column down each edge (the menu keeps the nameplate
and NEW GAME `TitleBackdrop.side_gap` in from the sides, so a loop fits past
them on a phone), by a seeded walk through waypoints that backs out of dead
ends. They keep clear of the text (best score, language, version: beside it
a loop may only pass straight by) and pass straight behind NEW GAME; on a
cramped screen where that leaves no way round, they may tuck behind it any
way. The menu hands the plate, the gauge and those rects over
(`layout_source`) and the loops are rebuilt when they move. The loops are
one circuit: the water goes round them one after another, first the loop
over the gauge, then across the plate (`TitleBackdrop.filled_cells`),
slowly (8 to 30 seconds for the lot), and the needle climbs with it
(`fill_level`): it reaches the red just as the water gets back from the
last loop, then eases back while they drain (no twitching). `scripts/mascot.gd`
is the tap target over it: tapping it starts a game the solver plays (see
below); a speech bubble ("WATCH ME PLAY!") says so every 30 seconds or so, and it
smiles wider while the mouse is over it and when the water tops out. The
loading screen's nameplate has the same face.
On a cramped screen it shrinks to stay below NEW GAME. At the bottom right a
globe button shows the language; it opens the list of languages (see
Languages below). There are no
difficulty levels: the water starts at one speed and rises evenly to 8x by row
800 (`SPEED_MAX`, `SPEED_MAX_ROW`: about +0.9% of the starting speed per row),
flat after that. The best score is stored under
`upstream_score_medium` (the key the old Medium level used, so that record
carries over). PLAY AGAIN, RESTART, R and Enter on the game-over screen repeat
the same kind of game.

The game plays in unlock mode; set `DEFAULT_MODE` in `scripts/tuning.gd` to
`"classic"` for the piece-queue game.

- **Unlock** (like BioShock's hacking): every tile starts as a closed steel
  hatch (light, raised, tread plate). Click or tap one to flip it open and see
  what's under it: a pipe, an empty slot (a dark recessed socket with corner
  marks) or a rock. Click a pipe to pick it up, then click an open spot or
  another pipe to swap them (click it again to put it back). Water that
  reaches a closed block spills, so open blocks ahead of it.
- **Classic**: the board is open and you place pieces from a queue of five.

**Powers:** every run starts with one **Flow-freeze** and one **Reveal**
(`START_POWERS`); every 25 rows adds a Flow-freeze (`FREEZE_AWARD_ROWS`) and
every 50 points a Reveal (`REVEAL_AWARD_POINTS`).
Flow-freeze stops the water for 8 seconds while every pipe frosts over. Reveal
opens every block on screen in one wave; rows above
the screen stay closed. They are buttons in the panel (ice blue with a
snowflake for Freeze, gold with an eye for Reveal) that stay for the whole run
and dim when empty (Q and E on a keyboard).

**The speed gauge** (the orange button) is a pressure gauge with a face, like the
one on the nameplate. Press and hold it to speed the water up; its needle shows
how fast the water runs (x1 near the start of the dial, x64 - the top speed with
the hold maxed - at the end of the red zone). The face grins while you hold it
and turns icy while the flow is frozen. Pressing the board never speeds
anything up, so a slow tap can't be mistaken for a hold.

**The first screen** of every run has two special pipes on the guaranteed path,
under hatches like everything else: an accumulator (a reservoir going straight
up, row 2) and a static brass one-way pipe (row 3). Accumulators can be picked
up and moved like any loose pipe (the item carries `Pieces.RESERVOIR_BIT`);
the brass one-way pipes stay where they are. The walkthrough's board
also hides a slow (narrow) pipe beside the accumulator; the walkthrough has
the player open all three and explains each.

**Narrow pipes** (thinner steel tubes with a ring in the middle) connect like
normal pipes but the water takes 2.5x as long to get through them, so swap them
onto the water's path to buy time.

## Languages

The game speaks English, Русский, Українська, Español, Português, Deutsch,
Français, Italiano, Polski and Türkçe (`scripts/lang.gd`). English is the
source: every text in the code is written in English and that English text is
the message ID; the other languages are tables of translations loaded into
Godot's TranslationServer at start, so Labels and Buttons switch by
themselves, and text built or drawn in code goes through `tr()`. It starts in
the system's language when the game has it (English otherwise, and for any
language code it doesn't know); a choice made
on the menu is saved (`SaveData.save_text("language")`) and wins from then
on. The walkthrough's tap/click sentences are whole sentences per device, not
a word slotted in, so each language can phrase them its own way. Only Latin
and Cyrillic: the game's font (Open Sans ExtraBold, cut to Latin and
Cyrillic) has no CJK, Arabic or Indic glyphs. `run_tests.gd` checks that every language has every message, that
each translation keeps the message's placeholders in order, and that every
text in the code has translations.

## Controls

| Action | Mouse / touch | Keyboard |
| --- | --- | --- |
| Open a block (unlock mode) | Click / tap it | Arrows or WASD to move the cursor, Space / Enter to click |
| Pick up a pipe, then swap it (unlock mode) | Click / tap the pipe, then the spot | Same |
| Place the next piece (classic mode) | Click / tap an empty tile | Same |
| Replace a dry pipe (classic, 1 s lock) | Click / tap it | Same |
| Speed up (x4 water and countdown, 2x points per tube, both +10% per tube held through, up to x8 / 4x) | Press and hold the SPEED gauge | Hold F |
| Watch the solver play a game | Tap Valvy, the mascot, on the menu | |
| Flow-freeze / Reveal | FREEZE / REVEAL buttons in the panel | Q / E |
| Pause | The pause button (top of the side panel; at the right of the top bar on a phone; also pauses by itself when you switch apps) | P / Esc |
| Mute | | M |
| Restart | Play again | R |

## First-run walkthrough

The very first game is played on a prepared board (`tutorial_start` in
`scripts/generator.gd`): row 1 goes straight up from the pump, the hatch above
the pump hides an empty slot and the hatch next to it hides the straight pipe
that slot needs. The walkthrough (`scripts/tutorial.gd`) uses it, so every
instruction is true: open the hatch above the pump (empty), open the one next
to it (a straight pipe), pick it up, put it above the pump. Those steps follow
the board itself, so they stay right whatever the player taps in between
(holding a pipe that won't fit, it says to put it back first). Then it
explains how the water flows; asks the player to open three more hatches, one
at a time, and explains what each hides (the accumulator, the static one-way
pipe, a slow pipe; OK appears once the hatch is open); holding the speed gauge
to speed up (it waits for a real
hold of the gauge), and the two powers, with the real numbers from
`tuning.gd` (OK to continue; there is no skip). A
coach panel with big text (42 px, readable on a phone at arm's length) sits
at the top of the board, below any camera cutout (and the portrait top bar); if the text can't be big
there (32 px or more) without covering what the arrow points at, the panel
goes below it instead, wherever the text can be biggest, and shrinks only
as far as it must (`_place_panel` in `tutorial.gd`). It always spans nearly
the full width: a spot beside the target is used only if it is at least 90%
as wide (`WIDE_SPOT`), or as a last resort with lines of 16+ characters, so
it never turns into a tall column with a word or two per line. Everything but the target is dimmed
(a spotlight), and a pulsing frame with a bouncing arrow points at it. The
pump's countdown waits while it runs. When it's finished the flag
`tutorial_done` is saved and it never shows again. It words things the way
the player plays (`touch_ui()` in `main.gd`): tap and finger after a touch,
click and the mouse after a click, and the F key only once they've pressed a
key; before any input it goes by the browser's main pointer (a finger on
phones and tablets, a mouse on a laptop even with a touch screen).

## Feedback

- **Speed in the background.** Bubbles and current streaks rise through the
  backdrop at the water's pace (`BoardRenderer.flow_motion`, eased, a softened
  power of the real speed): faster as it climbs, rushing and stretching into
  streaks while you hold, still during a freeze. The zones' own decorations
  (bubbles, embers, gears, grid streaks) move at the same pace, and a glass
  channel in each side wall of the board shows it too (on a phone the board
  covers most of the backdrop).
- **Freeze countdown.** While a freeze runs, the Freeze button's badge shows
  the seconds left, and ice fills the button and drains away as time runs out.
- **FAST badge.** While you hold, a badge at the top of the board shows the
  current speed and points multipliers, with a bar that fills as the hold
  ramps up to its maximum.
- **No messages during play.** There's no zone banner and no pop-up text in
  the middle of the screen; sounds, the buttons' counts and the board itself
  say what happened. Only small texts float up from the board where something
  happens: SLOW (a slow pipe), x5 (a brass pipe filled) and +FREEZE (a
  Flow-freeze earned).
- The speed gauge, Freeze and Reveal are three equal buttons in the same
  rounded style as the menu buttons, with no names: the gauge, a snowflake and
  an eye, all drawn with smoothed edges, like the score's star.
- **Actions per second.** The game-over screen shows the run's average: taps
  that did something (open a hatch, pick up or put down a pipe, Freeze,
  Reveal) per second played, pauses not counted (`actions`, `play_time` in
  `main.gd`). Solver games count the solver's taps. Its three lines are
  written alike in every language, "NAME: number" (HEIGHT: 12, BEST: 340,
  ACTIONS PER SECOND: 1.4), at one size (shrunk together when a language's
  longest line wouldn't fit the panel), each in its own colour: height
  water-blue, best gold, actions per second green.

## Camera cutouts and the safe area

Phones with a notch, a punch-hole camera or a Dynamic Island, and a home bar
at the bottom, have parts of the screen the game must keep its UI out of.
`main.gd` reads the safe area (`_safe_fractions`): on Android and iOS from
`DisplayServer.get_display_safe_area()` (the game runs immersive, so it
draws under the cutout), on the web from the page's
`env(safe-area-inset-*)` (the shell asks for `viewport-fit=cover`). The
insets (`safe_top`, `safe_right`, `safe_bottom`, `safe_left`, in view units)
move the board and the control bar in from the sides and up from the bottom,
and the coach panel and the speed badge down from the top; on the
menu the language button and the version stay above the bottom inset.

In portrait the top inset is covered by the top bar (`hud_h` =
`safe_top` + `TOP_ROW_H`, drawn in `_draw_queue_bg` in `board_renderer.gd`),
following the platforms' guidance: Android's display-cutout guide (draw the
background into the cutout, keep important content and controls out of it;
apps targeting Android 15 are always edge-to-edge, so the game must handle
the insets itself) and Apple's HIG (keep controls clear of the Dynamic
Island, the rounded corners and the home indicator; touch targets at least
44 pt, Material says 48 dp). The cutout band is just the bar's dark
background; the score and pause sit in the row below it, and the board starts
under the bar, so nothing you tap is near the camera and pause never covers
the board. On phones that report no inset in portrait the game still keeps
`MIN_SAFE_TOP` (3.5% of the height) clear. In landscape the board and panel
move in from a side cutout instead. The safe area is checked again a second
after start (some phones report it late). To try it
anywhere, add `?safe=top,right,bottom,left` to the web build's URL, e.g.
`?safe=47,0,34,0` for an iPhone with a Dynamic Island.

## Android (Google Play)

The app is `games.thenakedcat.upstream`, "Upstream" by The Naked Cat. Two
export presets: **Android** (the App Bundle for Google Play) and **Android
APK** (to install directly on a phone). Both use Godot's Gradle build, target
Android 16 (API 36), play in portrait, full screen (immersive), with the
internet, network-state and vibrate permissions. The launcher icons in
`assets/android/` are made from `icon.svg` by
`godot --headless --script res://tools/make_android_icons.gd` (a legacy icon
and the adaptive icon's layers). The back button pauses and resumes a run,
goes from game over to the menu, and leaves the app from the menu.

**Building.** `.github/workflows/android.yml` builds on every push to `main`
(and on demand): it installs the Android SDK, Godot's Android build template
and the AdMob plugin ([godot-sdk-integrations/godot-admob](https://github.com/godot-sdk-integrations/godot-admob),
its latest Android release), then uploads an `upstream-android` artifact with
`upstream-debug.apk` (with Google's test ads) and, once the signing secrets
are set, `upstream.aab` for Google Play and the same signed release as an APK,
which also goes on release `v<version>` (see "Releases" under Deployment). None of that is kept in the
repository (`android/`, `addons/AdmobPlugin/` and keys are git-ignored).

**Signing** (once; keep the file and passwords safe and out of the repo):

```bash
keytool -genkeypair -v -keystore upstream-upload.keystore -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

Then add repository secrets (Settings > Secrets and variables > Actions):
`ANDROID_KEYSTORE_BASE64` (the keystore file, base64-encoded),
`ANDROID_KEYSTORE_USER` (`upload`) and `ANDROID_KEYSTORE_PASSWORD`. Google
Play App Signing then holds the real app signing key; this one is the upload
key.

**Ads** (`scripts/ads.gd`; Android only, never in the web version, never
during play, none in solver games):

- *Second chance*, a rewarded ad: after a leak, once per run, the game offers
  a second chance (6 s to decide). Watching the ad drains the water back down
  its pipes to the start of the current screen (its lowest whole row; further
  if the tile it heads into still can't be changed), one point per tile, and
  freezes it for `SECOND_CHANCE_FREEZE` (10 s) so the player can rebuild the
  way on.
- A full-screen ad before PLAY AGAIN, at most every third game over and never
  within 3 minutes of the last ad.
- Google's consent form (UMP) is shown on start where the law needs it; ads
  load once consent is sorted.
- The test APK always shows Google's test ads. The Play bundle shows real
  ones once all three AdMob IDs are known: the app
  (`ca-app-pub-5608256652020683~3097540157`), the Rewarded unit
  (`ca-app-pub-5608256652020683/7184958979`, the second chance) and an
  Interstitial unit (`ca-app-pub-5608256652020683/4046378482`, between games)
  - the defaults in the workflow's "Ad settings" step, or
  the repository variables `ADMOB_APP_ID`, `ADMOB_REWARDED_ID` and
  `ADMOB_INTERSTITIAL_ID`, which override them. (They aren't secret: they
  ship inside the app.)
- `?fakeads` (web) or `--fakeads` pretends to show ads, to try the flow.

**Store requirements already covered:** the privacy policy, on The Naked
Cat's website (the zzzteph/thenakedcat repository, GitHub Pages at
https://thenakedcat.games): https://thenakedcat.games/games/upstream/policy.html
(a copy of `web/privacy.html`), linked from a small
"Privacy policy" link beside the version at the foot of the menu wherever there are ads (Google
Play wants it inside the app too; the web menu doesn't show it); and Godot's
licence with the third-party notices, printed to the device log when the
Android app starts (Godot's guidelines accept that on phones).
**Version.** Every commit is a new version: `tools/version.sh` counts the
commits on `main` and turns the count into digits that carry like a counter,
1 -> 0.0.1, 9 -> 0.0.9, 10 -> 0.1.0, 99 -> 0.9.9, 100 -> 1.0.0. All three
workflows run it before building (they check out the whole history for it):
it goes into `project.godot` (`application/config/version`, shown small at
the bottom left of the menu and printed to the log at start) and into the
Android presets (the version name, and the commit count as the version code,
which Google Play needs to grow with every upload) and the Windows preset (the
exe's file and product version, 0.6.9 -> 0.6.9.0). Local builds say "dev".

**Automatic upload to Google Play.** With the `PLAY_SERVICE_ACCOUNT_JSON`
secret set, the Android build uploads every new bundle to Google Play as a
release on the internal testing track (another track: the `PLAY_TRACK`
variable, e.g. `alpha` for the closed test), with "Version x.y.z" and the
commit message as its release notes. To set it up, once:

1. In Google Cloud (console.cloud.google.com), in a project of yours, enable
   the "Google Play Android Developer API" and create a service account with
   a JSON key.
2. In the Play Console, Users and permissions: invite the service account's
   email with the release permissions for the app.
3. Add the JSON key's contents as the repository secret
   `PLAY_SERVICE_ACCOUNT_JSON`.
4. Upload the very first bundle by hand (Google requires that for a new app)
   and roll it out on internal testing; from then on each push to `main`
   uploads the next version by itself. (While the app has never had a release,
   Google only accepts draft releases: set the `PLAY_RELEASE_STATUS` variable
   to `draft` for that time if you want the uploads anyway.)

**Publishing checklist** (outside the code):

1. A Google Play developer account (one-time fee, identity check). New
   personal accounts must run a closed test with at least 12 testers for 14
   days before they can publish to production.
2. AdMob: the app (done) with a Rewarded and an Interstitial ad unit, their
   IDs in the workflow (or the repository variables). `app-ads.txt` is at
   https://thenakedcat.games/app-ads.txt (the thenakedcat repository): give
   https://thenakedcat.games as the developer website on the store listing.
3. The upload key (see Signing) and the three `ANDROID_KEYSTORE_*` secrets;
   the next build's `upstream-android` artifact then has `upstream.aab`.
4. Play Console, Create app: "Upstream", game, free, contains ads. App
   content: privacy policy URL (above), app access (all features available
   without an account), ads (yes), content rating questionnaire, target
   audience 13+ (not designed for children), Data safety (the AdMob SDK
   collects the device's advertising ID, approximate location from the IP and
   app interactions, shared with Google for advertising, encrypted in
   transit; nothing collected by the game itself), advertising ID (used, for
   ads).
5. Store listing: name, short description (80 characters), full description,
   the 512 x 512 icon, a 1024 x 500 feature graphic and 2-8 phone
   screenshots (all in `store/`, see `store/LISTING.md`), and the trailer
   (below) as a YouTube link.
6. Testing > Internal testing: create a release, upload `upstream.aab`
   (accept Play App Signing), try it on a phone; then Closed testing with the
   testers; then apply for Production.
7. Optional: the automatic upload above, so every push to `main` lands on
   the testing track by itself.

### Store trailer

`tools/trailer/make_trailer.sh` makes the listing's video,
`build/trailer/upstream-trailer-en.mp4`: 1920 x 1080 at 60 fps, about 30 s.
The phone screen sits in the middle on a blurred copy of itself, the
nameplate on the right and short captions on the left. The video shows the
menu, Valvy opening hatches and laying pipe with its mechanical finger, the
water speeding up, a leak, and then an end card like the feature graphic. The
sound is the game's own, plus a synthesized music bed.

- `capture.gd` records the real game in Godot's movie maker. The window is
  1080 x 1920 (set by a temporary `override.cfg`) and the save is clean, so
  the menu shows BEST SCORE 850 and the walkthrough is done. The run comes
  from the seed in `edit.json`. The recording runs at 60 fps on software
  OpenGL under xvfb, slower than real time (15-30 minutes), but every frame
  is exact.
- `render_overlays.js` draws `overlay.html` in Chromium: the bezel, the
  nameplate (the web build's boot logo, taken from `web/shell.html`), the
  captions and the end card's frames. The font is the game's own (Open Sans
  ExtraBold), saved by `capture.gd`.
- `compose.py` cuts the take at `edit.json`'s `segs` (take seconds) with
  short crossfades. It shows each caption over its `caps` window (trailer
  seconds), fades to the end card and mixes in `music.py`.

The cut points belong to one recording. After a change to the game or the
AI, the same seed plays differently, so record again and pick new `segs`.
`make_trailer.sh en --edit` re-cuts the last take without recording it again.
Captions come from `text.<lang>` in `edit.json`; another language needs its
captions there and a recording in that language.

**Social clip.** `EDIT=tools/trailer/edit_social.json tools/trailer/make_trailer.sh`
makes `build/trailer/upstream-social-en.mp4` from its own recording: the phone
screen full frame at 1080 x 1920 (for Reddit, Shorts and the like), short
captions across the top of the board, and a vertical end card with the
nameplate - about 25 s. An edit with `"layout": "vertical"` drops the bezel,
the blurred backdrop and the side nameplate; `"name"` sets the take and output
names (`build/trailer/take-<name>-<lang>`; the store trailer is `trailer`).

### Store page (site/)

`site/` is the game's page on thenakedcat.games: the website reads it from
each release's tag, so the names are fixed. It has a `.gdignore`, so Godot
skips it and no export carries it.

- `game.json` (written by hand): the name, a one-line tagline, two paragraphs,
  six features, the controls, the platforms this repository builds (web,
  windows, android) and the accent colour (the water's `#3ab4ff`). Take every
  claim from the game itself, and only what a player can reach.
- `icon.png`: the Google Play icon, `store/graphics/icon-512x512.png`.
- `shots/01.jpg` ... `05.jpg`: portrait, 720 x 1280, JPG quality 85. 01 is the
  cover and share image: the Neon zone with the speed gauge held (the FAST
  banner up). Then the start of a run (the countdown, the first hatches
  open), Flow-freeze, and the Magma and Space zones.

`tools/site/make_site.sh` re-takes the screenshots and copies the icon (Godot
4.7 as `$GODOT`, and xvfb-run). `capture_site.gd` lets Valvy play a seeded run
in a 1080 x 1920 window with a phone's layout (`--uiscale=2.25`) and a clean
save, with its mechanical hand hidden, so each shot shows what a player sees.
It presses Flow-freeze itself, as a player would. Each shot waits for its
moment: a height range (so the right zone), whether the gauge is held, and so
on (`SHOTS` at the top of the script). Between shots nothing is drawn, so the
whole thing takes under a minute. `SITE_SEED` picks another run (default 4),
`SITE_OUT` another folder. Look at the shots before committing them: a new
version of the game plays differently, so a moment can come out less clear.

## Assets and licences

Everything the game shows or plays is made by its own code, except its one
font, so there are no third-party images or sounds to license:

- Pipes, tiles, rocks, buttons, icons, backgrounds and the logo are drawn with
  Godot's drawing calls (`pipe_art.gd`, `sprite_atlas.gd`,
  `board_renderer.gd`, `ui.gd`, `title_backdrop.gd`, `station_logo.gd`).
  `icon.svg` was written by hand for this project. The screenshots in `media/`
  are of this game.
- Sounds are synthesised when the game starts (`sfx.gd`).
- Text uses Open Sans ExtraBold (`assets/fonts/OpenSans-ExtraBold.woff2`,
  licence in `assets/fonts/OFL.txt`), under the SIL Open Font License 1.1,
  which allows commercial use, embedding and modified copies (Open Sans has
  no Reserved Font Name). `tools/fonts/build_font.sh` rebuilds it from the
  variable Open Sans on npm (`@fontsource-variable/open-sans`): weight 800,
  Latin, Latin Extended, Cyrillic and Cyrillic Extended merged into one 38 KB
  file. It is imported as a distance-field font (see Frame rate). Godot's
  built-in Open Sans SemiBold stays behind it as a fallback for any other
  character.
- The engine is Godot, under the MIT licence. A commercial release (Google
  Play, Steam) must show Godot's licence text, and the notices of the
  third-party libraries built into the engine, somewhere the player can find
  them, such as a credits screen. See "Complying with licenses" in the Godot
  docs.

### Art kit

`tools/art_export/make_art_kit.sh` renders every graphic the game draws as its
own transparent PNG, for redrawing by hand. It writes
`build/art/upstream-art-kit/` and `build/art/upstream-art-kit.zip`, which you
can send to an artist as is. It takes a few minutes and needs xvfb, Python 3
with numpy and Pillow, and zip.

- `export_art.gd` does the rendering. Part 1 calls the game's own drawing
  functions into a transparent viewport:
  - the board pieces at 512 x 512 for each of the five zones (dry and full,
    one-way pipes per direction, rocks, the pump);
  - Valvy's dial in its three moods;
  - the hand;
  - the effect sprites;
  - the buttons and panels with no text, with the icons.

  Part 2 runs the real game (a 1080 x 1920 window, `--uiscale=2.25`, a clean
  save) and photographs one UI part at a time, everything else hidden: the
  nameplate, the menu buttons, the HUD buttons in each state, the panels and
  the walkthrough. It also saves ten full screenshots for context.
- `build_kit.py` turns Godot's premultiplied alpha into straight alpha (what
  drawing apps expect). It also makes `manifest.csv` (each file, what it is
  and its size in the game), a labelled contact sheet per folder,
  `00_overview.png` and `00_palettes.png`.
- `art_brief.txt` becomes the kit's `README.txt`: how the pieces fit
  together (openings at the middle of each edge, pipe and water widths,
  layers), no text in the art, 9-slice corners, pressed states, what the
  code animates by itself.

The game doesn't load any of these images yet. To use hand-drawn art, swap
each drawing call for a texture with the same name. The atlas cells in
`sprite_atlas.gd` map one to one to `board/zone*/`.

## SOLVER

Tapping Valvy on the menu starts a game played by
`scripts/ai_player.gd`, a bot that solves the puzzle the way a person would. A
mechanical hand (a steel gauntlet pointing with a jointed index finger, a
rubber fingertip on the spot it taps; it pushes in a little and a ring
spreads from each tap) moves to
every tap at the pace of a quick player: never more than `AI_MAX_TAPS` (4)
taps in any one second. It moves at `AI_MOVE_SPEED` with a short pause between
taps (`AI_THINK_MIN` / `AI_THINK_MAX`, half that when it's in a hurry), and
when that would be too quick it slows the move to the next spot rather than
hovering over it: about 3.6 taps a second on average, never two within a
quarter of a second. Every tap goes through `try_place()`, exactly like the
player's. It only uses what is on screen: never what's under a closed hatch,
nor a pipe that is still flipping face-up (its face shows halfway through the
flip; a Reveal opens the screen in a wave, so the top rows show last), nor
the row above the top of the screen (less than half of it shows), nor the
generator's guaranteed path. It plans again the moment a pipe's face shows.

**Planning.** Each time it decides, it plans the best route for the water from
where the water is right now through everything open on screen: a Dijkstra
search over (cell, side the water comes in from). Pipes that already fit cost
almost nothing (reservoirs and narrow pipes even less, since they buy time),
so it happily sends the water the long way round through pipes already in
place - free time and extra points. A swap costs more, pieces that are running short cost more still (it checks the
route's needs against the loose pipes on screen and searches again with
penalties), and going down costs extra. It then picks where the route should
stop: off the top of the screen if it can, else at a closed hatch (rated lower
when the hatch looks like a dead end, boxed in by walls and rocks), else as
high as possible - but never short of an open cell it could lay a pipe in
itself (that's no reason to stop: the route goes on through it). For every
cell on the route it estimates when the water will arrive. It also keeps the
frontier: every closed hatch some route could reach, best first - the hatches
worth opening when the route fails or there's time to spare.

**Rebuilding.** Because it always plans from the water, a route that went
wrong (a rock behind a hatch, a missing piece, a pipe that got moved) simply
gets re-planned: pipes that still fit are kept, the rest are swapped out. In
an emergency it borrows a matching pipe from further along its own route and
rebuilds that spot afterwards.

**Strategy**, in order of priority:

1. finish a half-done swap (a pipe in hand goes to the first cell it fits);
2. Flow-freeze when the water would reach unfinished pipe before it could fix
   it even hurrying - but not when there's no way on and no hatch left to
   open (nothing a Freeze could save);
3. no way on, but a hatch some route could reach is still closed: Freeze when
   the water gets within `DEAD_FREEZE` (3 s) of the route's end, to buy time
   to open it; Reveal when three or more such hatches are closed, or when no
   route reaches any;
4. falling behind (the water would reach the route's end less than
   `BEHIND_FREEZE` (2 s) after the work on it is done) with a Freeze to
   spare: freeze now. One always stays for emergencies; the rest come every
   25 rows, and one that's never used is wasted;
5. Reveal when `REVEAL_HATCHES` (10) or more hatches on screen are closed (one
   Reveal saves many taps, and another comes every 50 points), or when there
   are too many near the water to open in time;
6. look before you leap: open the hatch where the route stops before building
   towards it (it may hide a rock). Earliest deadline first: that hatch must
   be seen while there's still time to re-route (open it, then rebuild up to
   two pipes); the first fix must be done before the water gets there;
   whichever deadline is sooner goes first;
7. look around: while that hatch is turning over (or sits in the row above
   the screen), open the closed one nearest it, if the water is more than
   `SCAN_AFTER` (2.5 s) from the route's end and there's time before the
   first fix - so the next plan sees the way round as well as the way on,
   instead of building blindly one hatch at a time into a pocket of rocks;
8. fix the most urgent cell. Choosing the pipe to fetch: two-for-one swaps
   first (a pipe from another route cell that wants exactly the pipe being
   replaced - one swap fixes both), narrow pipes next (they slow the water),
   then pipes from rows the water has already passed, then the nearest; if no
   pipe fits anywhere on screen, Reveal or open the hatches nearest that cell
   (below the water too, if there are none above it: any hatch may hide it);
9. no way on: open the most promising frontier hatch. Stuck or short of
   pieces: open the hatches nearest the route's end (anywhere on screen, if
   none are left above the water);
10. fix the rest of the route, nearest the water first;
11. in spare time, upgrade pipes on the route to narrow ones of the same shape
    (each makes the water take 2.5x as long there), when that gains more time
    than the swap costs;
12. open hatches ahead so the next plan has more to work with: the frontier
    first (other ways on, in case the route meets a rock), then those nearest
    the route's end;
13. with the route running off the top of the screen, nothing to fix and
    nothing to open, and the water well behind, hold the speed gauge to hurry
    it along (and score more). It lets go as soon as there's work, or when the
    route ahead drops under 8 seconds (more at high speed).

The player's taps on the board are ignored while it plays; MAIN MENU (pause or
game over) ends it. A solver game doesn't set a best score.

**Style.** It snakes the pipe wall to wall instead of rushing straight up: the
search also tracks the column where the route entered each row, and turning up
costs `AI_CURVY` for every column it could still have run along the row; when
choosing where the route should stop, every column travelled along the current
row also counts, enough that reaching the far wall beats turning up early. So
it opens the hatches along the row and fills the shaft: about 2.5 tubes per row
early on instead of 1.6 - more points, and more fun to watch. The pull fades
out as the water nears `AI_CURVY_UNTIL_SPEED` and switches off when it's in
danger, so it doesn't snake itself to death at top speed. The pull can make
the best routes cross themselves (the search keeps only one way into each
cell and side, so the honest way there gets dropped); when that hides a
better route, it plans once more without the pull rather than tear up a
route it has already built.

**Rocks.** Only the stretch of a row it could really reach counts towards the
snake (rocks, walls, full pipes and fixed pipes that don't run sideways end
it), so a row blocked by rocks never stops it from climbing out. A route that
would end on an open cell with no possible way on (rocks, walls or full pipes
all round) counts as a dead end, not a wait, so it never steers the water into
a pocket. Deeper pockets too: before settling on where a route ends, a flood
fill checks that the water could still climb at least two more rows from
there through cells not known to be blocked (closed hatches count as open)
and not on the route itself (the water can't go back through its own pipes);
if not, that end counts as a dead end and it steers elsewhere while it still
can. Closed hatches that look boxed in are rated lower, and the hatch at the
end of the route is opened by its deadline (see 6), early enough to re-route
if it hides a rock.

`tests/ai_bench.gd` plays seeded games and reports how far it gets, the
score, taps a second (on average, the most in any one second and the closest
two), the Freezes and Reveals left and why it lost
(`-- <games> <limit> <game> <minutes>`; with a game number it replays that
game and prints the solver's last decisions and the board when it loses).
The games are seeded, so the same code plays the same game every time, but a
small change sends a game a different way: compare averages over 20 games.
Latest results (20 games, no row limit): rows 383-715, mean 643, median 648
(18 of 20 past row 600), score 1446 on average; 3.6 taps a second, never more
than 4 in a second; it uses every Freeze and Reveal it gets. Before the tap
limit and the changes above (bursts of up to 7 taps a second, reading pipes
mid-flip): mean 575, median 543, rows 117-974 - higher in a lucky game, far
more often out early. It loses at rows 600-700, where rocks fill up to four of
the seven cells in a row and the water runs at 6-7x: faster than four taps a
second can open hatches and fetch pipes, with no Freeze or Reveal left.

## Rules

- Water starts after a 10-second countdown, shown on the pump's pressure gauge,
  and speeds up evenly with height, to 8x its starting speed at row 800. The
  panel shows your score, the pause button, the speed gauge and the two
  powers (the game-over screen also shows how high you got).
- In unlock mode every row hides at least the pipes its guaranteed path needs,
  so unlocking a row and swapping pipes within it is always enough.
- The run ends when water reaches an open pipe end, a wall, a rock, an empty tile,
  a pipe that is already full, or a one-way pipe from the wrong side.
- Pieces: straight horizontal and vertical, four corners and a cross. A cross can
  be filled twice, once each way.
- Scoring: +1 per tube the water fills (a cross filled both ways is two tubes);
  a brass one-way pipe is worth x5 (`SCORE_ONEWAY_MULT`, with "x5" floating
  up from it).
  Holding to speed up makes the water x4 as fast and every tube worth 2x; each
  tube filled while you keep holding adds 10% of that to both, up to x8 speed
  and 4x points (after 10 tubes). Letting go resets it. Fractions of a point
  carry over. Rows give no points of their own. Nothing else: no bonuses, no penalties, and the debug
  fast-forward doesn't change the points.
- Obstacles grow with height: rocks, one-way pipes (brass, with arrows) and
  reservoirs, also called accumulators (pipes that swell into a wide
  chamber and take 4x as long to fill, which buys you time; you can move
  them like any pipe). One of each
  stands on the first screen of every run.
- There are no bonus pickups on the board. The only things that help are the
  slow tubes (narrow pipes and reservoirs) and the Flow-freeze / Reveal powers.
- Every 25 rows the zone changes; the looks cycle through five palettes
  (sewer, factory, neon, magma, space). No banner announces it: the colours
  change and a sound plays.
- The level is always solvable: each row carries a guaranteed path that only
  ever holds free tiles or fixed pipes pointing the right way, and no row can
  be sealed by rocks.

## Tuning

Every knob is in [`scripts/tuning.gd`](scripts/tuning.gd):

| Constant | Default | What it does |
| --- | --- | --- |
| `COUNTDOWN_TIME` | 10 s | Delay before the water starts |
| `BASE_SEGMENT_TIME` | 2.6 s | Time to fill one tile at 1.0x |
| `SPEED_MAX` / `SPEED_MAX_ROW` | 8x / 800 | Top speed of the water, reached evenly by this row |
| `FAST_FORWARD_MULT` | 5x | Debug fast-forward (autoplay and tests) |
| `RESERVOIR_FILL_FACTOR` | 4 | How much slower reservoirs fill |
| `REPLACE_LOCK_TIME` | 1 s | Queue lock after replacing a pipe (classic) |
| `PIECE_WEIGHTS` | 16,16,14,14,14,14,5 | Piece odds (crosses rarest) |
| `DEFAULT_MODE` | "unlock" | Game mode ("unlock" or "classic") |
| `UNLOCK_PIECE_FILL` | 0.72 | Chance a closed block hides a pipe (else an open spot) |
| `UNLOCK_SPINE_PIECE_CHANCE` | 0.5 | Chance a path tile already hides the pipe it needs |
| `FLIP_TIME` | 0.3 s | Unlock flip animation |
| `START_POWERS` | 1 | Flow-freezes and Reveals at the start of every run |
| `HOLD_SPEED_MULT` / `HOLD_SPEED_MAX` | 4x / 8x | Speed when you start holding the speed gauge, and its ceiling |
| `HOLD_SCORE_MULT` / `HOLD_SCORE_MAX` | 2x / 4x | Points per tube when you start holding, and their ceiling |
| `HOLD_RAMP` | 0.1 | What each tube held through adds (10% of the starting x) |
| `AI_CURVY` / `AI_CURVY_UNTIL_SPEED` | 25 / 3.0x | How hard the solver snakes wall to wall, and the speed where it stops |
| `AI_MOVE_SPEED` / `AI_THINK_MIN` / `AI_THINK_MAX` | 2000 px/s / 0.03 s / 0.10 s | Solver finger speed and pause between taps |
| `AI_MAX_TAPS` | 4 | Most taps the solver makes in any one second |
| `FREEZE_AWARD_ROWS` / `REVEAL_AWARD_POINTS` / `FREEZE_TIME` | 25 rows / 50 points / 8 s | An extra Flow-freeze every 25 rows, an extra Reveal every 50 points; freeze length |
| `SCORE_TUBE` | 1 | Points per tube filled (times the hold multiplier while holding) |
| `SCORE_ONEWAY_MULT` | 5 | A brass (one-way) pipe is worth this many tubes |
| `SAFE_ROWS` | 5 | Obstacle-free rows at the start |
| `ROCK_BASE` / `ROCK_PER_ROW` / `ROCK_MAX` | 0.10 / 0.0025 / 0.40 | Rock density and growth |
| `MAX_ROCKS_PER_ROW` | 4 | Hard cap per row |
| `ONEWAY_START_ROW` / `ONEWAY_CHANCE` / `ONEWAY_ON_PATH_CHANCE` | 35 / 0.035 / 0.09 | One-way pipes |
| `RESERVOIR_START_ROW` / `RESERVOIR_CHANCE` / `RESERVOIR_ON_PATH_CHANCE` | 55 / 0.012 / 0.06 | Reservoirs |
| `NARROW_FILL_FACTOR` / `NARROW_CHANCE` / `NARROW_START_ROW` | 2.5 / 0.16 / 3 | Narrow pipes: slowdown, how often, from which row |
| `SPINE_SHIFT_WEIGHTS` | 40,38,16,6 | How far the guaranteed path drifts sideways per row |
| `ZONE_ROWS` | 25 | Rows per zone (a new stage) |
| `CAMERA_LEAD_FRACTION` / `CAMERA_STIFFNESS` | 0.33 / 3.0 | Camera follow |
| `KEEP_ROWS_BELOW` / `GENERATE_AHEAD` | 20 / 8 | Rows kept below / generated above |
| `PS1_MODE` | true | PS1 look on or off (off = smooth, anti-aliased, full resolution) |
| `PS1_SHORT_SIDE` | 480 | Board pixels across the screen's short side (240 = chunky PS1) |
| `SMOOTH_EDGES` | true | Anti-aliased art and smooth scaling (false = hard pixel edges) |
| `PS1_COLOR_LEVELS` / `PS1_DITHER` | 31 / 1.0 | Colour steps per channel (31 = 15-bit) and dither strength |
| `UI_BASE_MAX` / `UI_BASE_MIN` | 720 / 480 | Virtual resolution on big screens / phones (smaller = bigger UI) |
| `MIN_VISIBLE_ROWS` / `MIN_VISIBLE_ROWS_COMPACT` | 7.5 / 5.5 | Rows that always fit on screen / on short screens (fewer = bigger tiles) |

Each zone also scales the obstacle mix (`rock_mult`, `oneway_mult`, ...) in
[`scripts/zones.gd`](scripts/zones.gd).

## Code map

| Script | Role |
| --- | --- |
| `main.gd` | Game controller: states, rules, scoring, layout, the speed-gauge hold |
| `ai_player.gd` | The SOLVER bot: reads the visible board, plans, taps with a mechanical hand |
| `tutorial.gd` | The first-run walkthrough |
| `tuning.gd` | Tunable constants |
| `pieces.gd` | Piece types, openings, water path geometry |
| `grid.gd`, `tile.gd` | Sparse endless board; rows below the floor are discarded |
| `flow.gd` | Moves the water and reports fills, entries and spills |
| `game_camera.gd` | Smooth follow (water in the lower third) and screen shake |
| `generator.gd` | Procedural rows with a guaranteed path upward |
| `zones.gd` | Zone palettes and obstacle mixes |
| `pipe_art.gd` | Vector drawing of pipes, water, rocks and icons |
| `sprite_atlas.gd` | Rasterises the vector art once per zone into textures |
| `board_renderer.gd` | Backdrop (with the speed-paced current), cached board rows, live water tile, particles, queue |
| `ps1_screen.gdshader` | 15-bit colour and ordered dither for the low-res board |
| `input_handler.gd` | Mouse, touch and keyboard |
| `ui.gd` | The score, pause / speed gauge / power buttons, FAST badge, title / pause / game-over screens |
| `title_backdrop.gd` | The menu's background: pump-station wall and flowing pipes |
| `mascot.gd` | Valvy, the mascot: the face gauge on the nameplate, its needle and taps (the way into a solver game) |
| `lang.gd` | The languages: translation tables, system default, the saved choice |
| `station_logo.gd` | The UPSTREAM nameplate: steel plate, the mascot's gauge, stencil letters |
| `sfx.gd` | Synthesised sound effects |
| `save_data.gd` | Best score and one-time flags (localStorage on the web, a config file elsewhere) |

## Tests

```bash
godot --headless --script res://tests/run_tests.gd
```

```bash
godot --headless --fixed-fps 60 --script res://tests/game_test.gd
```

`run_tests.gd` checks every piece from every entry side, the cross both ways,
every way the water can be stopped, and generates 250 seeds x 420 rows to prove
each one solvable; it lays out the menu's pipe loops on eight screen shapes and
checks each leaves the nameplate upwards (one right above Valvy) and comes
back into it from below, joined up, on the screen, clear of the text and of
each other, and that between them they go round the screen; and that every
character of every language's text is pre-made in the font. `game_test.gd` drives the real scene with input events:
the menu (best score, NEW GAME, Valvy on the nameplate starting a solver game,
pipe loops out of the nameplate and back into it, above and below it,
clear of the text, the water going round the loops one after another (the one over the gauge first) with Valvy's needle following it to
the top, a forced safe area (a notch and a home bar) keeping the board,
panel, language button and version clear, the portrait layout (a top bar over
the cutout with the score and a thumb-sized pause button that doesn't overlap
the board; the three buttons in the bottom bar above the home indicator), the language button and list: Russian picked, saved and shown on
the menu, closing by tapping outside), the speed curve, the starting powers,
the score (only) in the panel, a Freeze every 25 rows and a Reveal every 50
points, the first screen's hidden accumulator and static pipe, the panel's
buttons staying after a leak, placing,
replacing, unlocking and swapping,
narrow pipes, pause (P, Esc and the pause button), the countdown, the
+1-per-tube scoring on a cross loop, speeding up by holding the gauge (not the
board; F too; the needle; the ramp to x8 speed and 4x points, reset on letting
go, also when the finger slides off), the freeze button's
countdown fill, the prepared walkthrough board and every
step of the walkthrough (including putting back a wrong pipe, and opening
the accumulator, static pipe and slow pipe hatches; no SKIP), the
solver climbing 25 rows by itself without stalling and never more than 4
taps in any one second, not reading a pipe that is still flipping face-up,
rebuilding its route after a pipe on it is broken, holding to speed up, and
not setting a best score, and a 165-row run through seven zones.

For testing in a browser, add `?fps` to the URL to log frame rate and draw
calls to the console, `?prof` to log where each frame's time goes,
`?quality=0|1|2` to force a quality level, `?autoplay` to let a bot play, `?powers` to start
with three Flow-freezes and three Reveals, and `?uiscale=2.25` to lay the
screen out as a phone of that density would (on a desktop, a 1080 x 1920
window then looks like a 1080 x 1920 phone).
