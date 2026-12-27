shader_type spatial;
render_mode skip_vertex_transform, blend_add, cull_disabled, depth_draw_never, ambient_light_disabled, specular_disabled, fog_disabled;
// Dust motes in a box around the camera (#632, MapAir). A mote has a fixed place in the world and the
// box wraps around the camera, so there is nothing to simulate and it costs no CPU. Only direct light
// colours it: a mote lights up in the sun and is gone in the shade.

uniform vec3 box = vec3(14.0, 8.0, 14.0);
uniform vec3 drift = vec3(0.10, 0.03, 0.06); // m/s
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.72, 0.4);
uniform float size = 0.011;

varying float v_fade;

vec3 seed(float i) {
	return fract(sin(vec3(i * 12.9898, i * 78.233, i * 39.425) + 1.7) * vec3(4375.85, 2243.31, 3571.13));
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 s = seed(id + 1.0);
	vec3 sway = 0.12 * vec3(sin(TIME * 0.7 + s.x * 40.0), sin(TIME * 0.5 + s.y * 40.0), cos(TIME * 0.6 + s.z * 40.0));
	vec3 rel = fract(s + (drift * TIME + sway - CAMERA_POSITION_WORLD) / box) - 0.5;
	vec3 at = CAMERA_POSITION_WORLD + rel * box;
	// Fades out before the edge of the box, so a mote never pops, and right in front of the eye.
	float edge = max(max(abs(rel.x), abs(rel.y)), abs(rel.z)) * 2.0;
	v_fade = (1.0 - smoothstep(0.7, 1.0, edge)) * smoothstep(0.6, 1.5, length(rel * box));
	v_fade *= 0.55 + 0.45 * sin(TIME * (0.6 + s.x) + s.y * 30.0); // turns in the light
	float d = size * mix(0.6, 1.4, s.z);
	vec3 world = at + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * d;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * v_fade * (1.0 - smoothstep(0.5, 1.0, length(UV * 2.0 - 1.0)));
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI;
}
