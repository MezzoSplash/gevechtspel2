class_name KillcamVhs
extends RefCounted
## #317: the VHS fast-forward overlay of the final killcam, pulled out of `scripts/killcam.gd` (#258).
## Scanlines, a rolling tracking band and tape noise that flickers per frame, all scaled by `amount` so
## the effect fades in instead of popping. Nothing but rectangles, so it costs nothing next to the replay
## itself. Static and stateless: `Killcam` decides how much tape there is (`_tape_amount`) and passes its
## own playback clock in.


## Paints the tape over `canvas`. `amount` is 0..1 (0 draws nothing), `real_t` the seconds spent in the
## replay (drives the band and the noise).
static func paint(canvas: Control, amount: float, real_t: float) -> void:
	if amount <= 0.001:
		return
	var w := canvas.size.x
	var h := canvas.size.y
	var y := 0.0
	while y < h:
		canvas.draw_rect(Rect2(0.0, y, w, 1.0), Color(0, 0, 0, 0.16 * amount))
		y += 3.0
	# The tracking band rolls up the frame: the artefact that says "tape" more than noise does.
	var band := fmod(real_t * 0.32, 1.35)
	var by := (band - 0.15) * h
	canvas.draw_rect(Rect2(0.0, by, w, 24.0), Color(1, 1, 1, 0.05 * amount))
	canvas.draw_rect(Rect2(0.0, by + 24.0, w, 2.0), Color(0, 0, 0, 0.3 * amount))
	# Tape noise: one-frame dashes, reseeded every frame so they crawl.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(real_t * 1000.0) + 7
	for i in 16:
		var nx := rng.randf() * w
		var ny := rng.randf() * h
		canvas.draw_rect(Rect2(nx, ny, rng.randf_range(8.0, 46.0), 1.0), Color(1, 1, 1, 0.16 * amount))
