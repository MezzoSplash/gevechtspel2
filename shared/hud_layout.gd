class_name HudLayout
extends RefCounted
## The HUD's geometry and palette in one place (scripts/hud.gd and scripts/hud/*).
##
## The top-centre column is a stack, and everything in it has to stay clear of the row above:
##   match clock        CLOCK_TOP .. CLOCK_BOTTOM      (36 px digits, drawn by scenes/hud.tscn)
##   standing           from STANDING_TOP: the score plate, then a row per flag or bomb that needs you
##   streak/flag popup  POPUP_HEIGHT, POPUP_GAP under the last row that shows (StandingLine.stack)
##   trick word         its own spot, pushed down when a popup needs the room
## The clock lives in the scene, so its numbers are repeated there; `tools/check_hud_column` reads the
## .tscn and fails when the two drift apart or when the stack starts to overlap.
##
## Colours: one accent for everything selected or held (held weapon, selected streak, own scoreboard
## row, trick tags) instead of a handful of near-identical golds. Configurable HUD colours (crosshair,
## colourblind teams) stay on `Game`.

# --- Top-centre column -------------------------------------------------------
const CLOCK_TOP := 20.0
const CLOCK_BOTTOM := 60.0
const CLOCK_FONT := 36
const STANDING_TOP := 64.0
const STANDING_FONT := 20
const SCORE_FONT := 26 # the team score, larger than the words next to it
const ALERT_FONT := 20 # a flag or bomb row under the plate
const POPUP_TOP := 104.0 # streak/flag popup without a HUD around it; in a match it hangs under the standing
const POPUP_HEIGHT := 36.0 # one line: what happened and who did it
const POPUP_GAP := 6.0 # clearance between the pieces of this column

# --- Palette -----------------------------------------------------------------
# The crystal palette (docs/ui-crystal/HANDOFF.md): smoke glass, pale shell, ice seams. Gold stays
# only for rewards (TRICK, friendly popups).
const ACCENT := CrystalStyle.ICE # ice: held weapon seam, ready streak, own row, standing
const PANEL := Color(0.059, 0.078, 0.106, 0.78) # smoke glass behind a scoreboard/streak block
const SLOT_IDLE := CrystalStyle.SMOKE
const SLOT_ON := CrystalStyle.SHELL # the held weapon is the pale shell
const SLOT_TEXT_ON := Color(0.07, 0.08, 0.10) # dark text on the pale shell
const POPUP_FRIENDLY := Color(1.0, 0.86, 0.4)
const POPUP_HOSTILE := Color(1.0, 0.36, 0.3)
const TRICK := Color(1.0, 0.78, 0.22) # trickshot gold: popup, feed tag, killcam, style king

# --- Damage direction wedge (around the crosshair) ----------------------------
const DMG_LIFE := 1.3 # seconds a wedge stays, fading out
const DMG_MAX := 6 # wedges kept; older ones are dropped
const DMG_RADIUS := 118.0 # px from the screen centre to the wedge
const DMG_HALF := 0.36 # rad, half the wedge's arc (~20°)
