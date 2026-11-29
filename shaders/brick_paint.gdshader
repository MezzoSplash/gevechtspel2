shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Baksteenlaag voor de grachtenpanden (#322 v3). Zoals world_paint, maar de kleur komt per instance
// uit COLOR, zodat alle gevels in één draw call kunnen en elk pand toch zijn eigen steen heeft.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float tex_scale = 1.7; // meter per tegel
uniform float tex_mix = 0.75;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 tn = normalize(wnrm);
	vec3 tw = pow(abs(tn), vec3(6.0));
	tw /= max(tw.x + tw.y + tw.z, 0.0001);
	vec3 t = texture(tex, wpos.zy / tex_scale).rgb * tw.x
		+ texture(tex, wpos.xz / tex_scale).rgb * tw.y
		+ texture(tex, wpos.xy / tex_scale).rgb * tw.z;
	ALBEDO = mix(base, base * (t * 1.9), clamp(tex_mix, 0.0, 1.0));
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
