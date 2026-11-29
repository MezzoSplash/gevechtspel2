shader_type canvas_item;


uniform vec4 line_color : source_color = vec4(1.0, 1.0,1.0,1.0);
uniform vec4 accent_color : source_color = vec4 (1.0, 1.0, 1.0, 1.0);
uniform float line_count : hint_range(10.0, 500.0) = 120.0;
uniform float accent_amount : hint_range(0.0, 1.0) = 0.3;
uniform float flicker_fps : hint_range(0.0, 30.0) = 15.0;
uniform float line_thickness : hint_range(0.0, 1.0) = 0.5;
uniform float inner_radius : hint_range(0.0, 1.5) = 0.7;
uniform float softness : hint_range(0.0, 1.0) = 0.15;
uniform float intensity : hint_range(0.0, 1.0) = 0.3;

// pseudo-random hashing function, it should be the same for every pixel in a line group
float hash(float n){
	return fract(sin(n * 123.6) * 18234.8249);
}

void fragment() {
	//Change the coordinates so the center is (0,0) and the sides run from (-0.5,-0.5) to (0.5),0.5)
	vec2 uv = UV - 0.5;
	
	//Switch to polar coordinates
	float angle = atan(uv.y, uv.x);
	float a = (angle/TAU + 0.5) * line_count; // Turn the agles to a in range 0 - line_count
	float slice_id = floor(a); // Id from 0 - line_count
	float f = fract(a); // Position within a slice in 0 - 1.0
	
	// Re-randomization of the lines, the speed can be controlled by the flicker_fps
	float t = floor(TIME * flicker_fps);
	float rnd = hash(slice_id + t * 12.47);
	float rnd_len = hash(slice_id * 3.1 + t * 7.77);
	
	// Line shape pick a thickness and fade out at the edges
	float d = abs(f - 0.5) * 2.0; // Centering for the line
	float width = line_thickness * rnd;
	float line = 1.0 - smoothstep(width * 0.8, width, d);
	
	// Add a chance for a b color
	float rnd_col = hash(slice_id * 2.3 + t * 7.87);
	vec4 chosen = mix(line_color, accent_color, step(rnd_col, accent_amount));
	
	// Radial mask that fades it out near to the center so your vision stays clear
	float dist = length(uv) * 2.0;
	float start = inner_radius + rnd_len;
	float mask = smoothstep(start, start + softness, dist); // Fade - in from center
	
	 
	
	
	COLOR = vec4(chosen.rgb, line_color.a * line * mask * intensity);
	
	
}

//void light() {
	// Called for every pixel for every light affecting the CanvasItem.
	// Uncomment to replace the default light processing function with this one.
//}
