## ============================================================================
##  TUNING - every knob that shapes difficulty and feel lives here.
## ============================================================================
class_name Tuning
extends RefCounted

# --- Board ------------------------------------------------------------------
const COLS := 7                      ## Board width in tiles.
const SOURCE_COL := 3                ## Column of the goo source (row 0).
const MIN_VISIBLE_ROWS := 7.5        ## Rows that always fit on screen (fewer = bigger tiles).
const MIN_VISIBLE_ROWS_COMPACT := 5.5 ## Same, on short screens (phones held sideways).

# --- Look -------------------------------------------------------------------
const PS1_MODE := true               ## Board rendered at a fixed low resolution with 15-bit colour.
const PS1_SHORT_SIDE := 480          ## Board pixels across the screen's short side (PS1: 240, or 480 in hi-res mode).
const SMOOTH_EDGES := true           ## Anti-aliased art and smooth scaling (false = hard pixel edges).
const MSDF_TEXT := true              ## Text drawn from distance-field glyphs: one small texture for every size (PipeArt.font).
const PS1_COLOR_LEVELS := 31.0       ## Colour steps per channel (31 = the PS1's 15-bit colour).
const PS1_DITHER := 1.0              ## Ordered-dither strength (0 = off).

# --- Screen -----------------------------------------------------------------
const UI_BASE_MAX := 720             ## Virtual pixels on the short side on big screens.
const UI_BASE_MIN := 480             ## ...and on phones, so text and buttons stay large.

# --- Flow -------------------------------------------------------------------
const COUNTDOWN_TIME := 10.0         ## Seconds before the goo starts flowing.
const BASE_SEGMENT_TIME := 2.6       ## Seconds to fill one tile at speed 1.0x.
const SPEED_MAX := 8.0               ## Top speed of the water (x the starting speed), without holding...
const SPEED_MAX_ROW := 800           ## ...reached at this row, rising evenly from 1x (about +0.9% per row); flat after.
const FAST_FORWARD_MULT := 5.0       ## Fast-forward flow multiplier (debug / tests).
const HOLD_SPEED_MULT := 4.0         ## Water (and countdown) speed when you start holding the screen...
const HOLD_SPEED_MAX := 8.0          ## ...rising with every tube the water fills while you keep holding, up to this.
const HOLD_SCORE_MULT := 2.0         ## Points per tube when you start holding...
const HOLD_SCORE_MAX := 4.0          ## ...rising the same way, up to this.
const HOLD_RAMP := 0.1               ## Each tube filled while holding adds this (10%) of the starting x to both.
const RESERVOIR_FILL_FACTOR := 4.0   ## Reservoir tiles take this many times longer to fill.
const NARROW_FILL_FACTOR := 2.5      ## Narrow pipes take this many times longer to fill.
const NARROW_CHANCE := 0.16          ## Chance a pipe (hidden or in the queue) is narrow.
const NARROW_START_ROW := 3          ## Narrow pipes turn up from this row (unlock mode).

# --- Placement --------------------------------------------------------------
const QUEUE_SIZE := 5                ## Pieces shown in the queue.
const REPLACE_LOCK_TIME := 1.0       ## Seconds the queue is locked after a replace.
## Queue weights, indexed by piece id: H, V, SE(┌), SW(┐), NE(└), NW(┘), CROSS.
const PIECE_WEIGHTS := [16, 16, 14, 14, 14, 14, 5]

# --- Unlock mode (BioShock-style hacking) -----------------------------------
const DEFAULT_MODE := "unlock"       ## "unlock" (face-down tiles you flip and move) or "classic" (piece queue).
const UNLOCK_PIECE_FILL := 0.72      ## Chance a closed block hides a pipe (otherwise an empty slot).
const UNLOCK_SPINE_PIECE_CHANCE := 0.5 ## Chance a guaranteed-path tile already hides the pipe it needs.
const FLIP_TIME := 0.3               ## Seconds of the unlock flip animation.

# --- AI player ------------------------------------------------------------
const AI_MOVE_SPEED := 2000.0        ## Pointer speed in px/s (plus a short settle time per move).
const AI_THINK_MIN := 0.03           ## Pause between actions, seconds (random in this range).
const AI_THINK_MAX := 0.10
const AI_MAX_TAPS := 4.0             ## Never more taps than this in a second (a quick human player).
const AI_CURVY := 25.0               ## How hard the AI snakes wall to wall (cost per column it skips before going up).
const AI_CURVY_UNTIL_SPEED := 3.0    ## ...fading out as the water nears this speed (full at 1 below it).

# --- Milestone powers -------------------------------------------------------
const START_POWERS := 1              ## Flow-freezes and Reveals you start every run with.
const FREEZE_AWARD_ROWS := 25        ## Every this many rows climbed: +1 Flow-freeze.
const REVEAL_AWARD_POINTS := 50      ## Every this many points scored: +1 Reveal.
const FREEZE_TIME := 8.0             ## Seconds the flow stays frozen.
const SECOND_CHANCE_FREEZE := 10.0   ## Seconds the flow stays frozen after the second-chance ad.
const SECOND_CHANCE_OFFER := 6.0     ## Seconds to take the second-chance offer after a leak (Android, rewarded ad).

# --- Scoring ----------------------------------------------------------------
## Points only for tubes filled (more while holding to speed up): no bonuses or penalties.
const SCORE_TUBE := 1                ## Per tube the water fills (a cross filled both ways counts twice).
const SCORE_ONEWAY_MULT := 5         ## A brass (one-way, static) pipe is worth this many tubes.

# --- Camera / memory --------------------------------------------------------
const CAMERA_LEAD_FRACTION := 0.33   ## Goo head is kept this far up from the bottom.
const CAMERA_STIFFNESS := 3.0        ## Higher = camera catches up faster.
const CAMERA_FLOOR_MARGIN := 1.25    ## Rows of bedrock visible under the floor.
const KEEP_ROWS_BELOW := 20          ## Rows this far below the best height are discarded.
const GENERATE_AHEAD := 8            ## Rows generated above the top of the screen.

# --- Generator --------------------------------------------------------------
const SAFE_ROWS := 5                 ## First rows are obstacle-free.
const ROCK_BASE := 0.10              ## Rock chance per off-path tile at SAFE_ROWS.
const ROCK_PER_ROW := 0.0025         ## Extra rock chance per row.
const ROCK_MAX := 0.40               ## Rock chance cap (before zone multiplier).
const MAX_ROCKS_PER_ROW := 4         ## Never more rocks than this in one row.
const ONEWAY_START_ROW := 35         ## One-way pipes appear from this row.
const ONEWAY_CHANCE := 0.035         ## Chance per free off-path tile.
const ONEWAY_ON_PATH_CHANCE := 0.09  ## Chance per row that the safe path gets a one-way pipe.
const RESERVOIR_START_ROW := 55      ## Reservoirs appear from this row.
const RESERVOIR_CHANCE := 0.012      ## Chance per free off-path tile.
const RESERVOIR_ON_PATH_CHANCE := 0.06 ## Chance per row that the safe path gets a reservoir.
## How far the guaranteed path drifts sideways per row: weights for 0, 1, 2, 3 columns.
const SPINE_SHIFT_WEIGHTS := [40, 38, 16, 6]

# --- Zones ------------------------------------------------------------------
const ZONE_ROWS := 25                ## Rows per zone (a new stage every 25 rows).
