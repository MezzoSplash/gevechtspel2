shader_type canvas_item;
// Speed lines: procedurale radiale strepen terwijl de speler snel gaat (Game.speed_fx).
// Niets wordt uit het scherm gelezen (geen hint_screen_texture), dus dit is goedkoop en werkt ook
// headless: de intensiteit komt van Player.speed_lines_intensity op de pawn, niet van het beeld.
// max_alpha blijft laag met opzet, zodat ook een volle intensiteit doorschijnend blijft en de HUD
// en het crosshair leesbaar blijven. De ring wordt in pixels gemeten, zodat hij rond blijft op
// breedbeeld in plaats van ovaal.

uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float line_count : hint_range(10.0, 500.0) = 120.0;
uniform float accent_amount : hint_range(0.0, 1.0) = 0.3;
uniform float flicker_fps : hint_range(0.0, 30.0) = 15.0;
uniform float line_thickness : hint_range(0.0, 1.0) = 0.5;
uniform float inner_radius : hint_range(0.0, 1.5) = 0.7;
uniform float softness : hint_range(0.0, 1.0) = 0.15;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.35;

// Pseudo-random hash: dezelfde waarde voor elke pixel van dezelfde streep.
float hash(float n) {
	return fract(sin(n * 123.6) * 18234.8249);
}

void fragment() {
	// Midden op (0,0); daarna in pixels werken, zodat de ring rond blijft op elk venster.
	vec2 uv = UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.000001);

	// Poolcoördinaten: elke hoek hoort bij één streep.
	float angle = atan(uv.y, uv.x);
	float a = (angle / TAU + 0.5) * line_count;
	float slice_id = floor(a);
	float f = fract(a);

	// Opnieuw loten per flikkering: flicker_fps bepaalt hoe snel de strepen verspringen.
	float t = floor(TIME * flicker_fps);
	float rnd = hash(slice_id + t * 12.47);
	float rnd_len = hash(slice_id * 3.1 + t * 7.77);

	// Vorm van de streep: eigen dikte per streep, met een zachte rand.
	float d = abs(f - 0.5) * 2.0;
	float width = line_thickness * rnd;
	float line = 1.0 - smoothstep(width * 0.8, width, d);

	// Een deel van de strepen krijgt de accentkleur.
	float rnd_col = hash(slice_id * 2.3 + t * 7.87);
	vec4 chosen = mix(line_color, accent_color, step(rnd_col, accent_amount));

	// Radiale masker: niets vlak bij het midden, waar je richt.
	float dist = length(uv) * 2.0;
	float start = inner_radius + rnd_len;
	float mask = smoothstep(start, start + softness, dist);

	COLOR = vec4(chosen.rgb, chosen.a * line * mask * intensity * max_alpha);
}
