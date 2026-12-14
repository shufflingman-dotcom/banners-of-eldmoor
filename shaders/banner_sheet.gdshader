shader_type canvas_item;
// Plays a painted wind-loop sprite sheet on the GPU (no per-frame script work).
uniform float columns = 4.0;
uniform float rows = 4.0;
uniform float frames = 16.0;
uniform float fps = 12.0;
uniform float phase = 0.0;

// COLOR arrives in fragment() already multiplied by the texture, so the plain tint is passed along.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float f = mod(floor(TIME * fps + phase), frames);
	vec2 cell = vec2(mod(f, columns), floor(f / columns));
	COLOR = texture(TEXTURE, (cell + UV) / vec2(columns, rows)) * tint;
}
