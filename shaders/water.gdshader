// Canal water: slow ripples that bend the reflected sky, on the map's own deep swatch colour.
// Everything is world space and only bends the normal, so the surface stays the flat box it collides as.
// The sky comes from the renderer's own sky reflection, so this looks the same on Mobile and Compatibility.
// global `world_detail` (graphics quality): 0 keeps the two broad waves and drops the fine ripples.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

global uniform float world_detail;

uniform vec4 albedo : source_color = vec4(0.09, 0.17, 0.18, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.08;
uniform float height = 1.0;   // strength of all ripples
uniform float speed = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Slope of one wave train: direction d (length = waves per metre * TAU), phase speed s, slope a.
vec2 wave(vec2 p, vec2 d, float s, float a) {
	return normalize(d) * cos(dot(p, d) + TIME * speed * s) * a;
}

void fragment() {
	vec3 n = normalize(wnrm);
	float rough = roughness;
	vec3 col = albedo.rgb;
	if (n.y > 0.5) {
		// Bend the straight crests, so the trains do not read as a grid.
		vec2 p = wpos.xz + 0.35 * sin(wpos.zx * vec2(0.9, 0.7) + TIME * speed * vec2(0.23, -0.19));
		vec2 slope = wave(p, vec2(1.1, 2.3), 0.9, 0.050) + wave(p, vec2(-1.9, 2.9), -1.1, 0.040);
		// Ripples smaller than a pixel only sparkle: fade them out and let the surface get rougher.
		float px = max(fwidth(wpos.x), fwidth(wpos.z));
		float fine = clamp(world_detail, 0.0, 1.0) * (1.0 - smoothstep(0.08, 0.45, px));
		if (fine > 0.001) {
			vec2 q = p + 0.12 * sin(p.yx * 3.1 + TIME * speed * 0.5);
			slope += fine * (wave(q, vec2(7.3, 4.1), 1.9, 0.045) + wave(q, vec2(-5.2, 8.7), 2.2, 0.040)
				+ wave(q, vec2(12.1, -9.4), -2.9, 0.030));
		}
		slope *= height;
		n = normalize(vec3(-slope.x, 1.0, -slope.y));
		rough += 0.12 * smoothstep(0.08, 0.45, px);
		// Painted tone: the sides that lean to the light are a touch lighter.
		col *= 1.0 + 2.0 * slope.y;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.1;
	SPECULAR = 0.95;
}
