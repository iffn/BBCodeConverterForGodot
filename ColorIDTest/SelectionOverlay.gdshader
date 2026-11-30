shader_type canvas_item;

uniform sampler2D mask_texture : hint_default_black;
uniform vec4 selection_color : source_color = vec4(0.0, 0.4, 0.9, 0.5);
uniform vec4 caret_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float caret_blink_speed : hint_range(0.5, 5.0) = 2.0;
uniform bool caret_marker_after_caret = false;

void fragment() {
	vec4 mask_selection = texture(mask_texture, UV);
	vec2 texel_size = 1.0 / vec2(textureSize(mask_texture, 0));
	float marker_here = texture(mask_texture, UV).r;
	float marker_left = UV.x <= texel_size.x
		? 0.0
		: texture(mask_texture, UV - vec2(texel_size.x, 0.0)).r;
	float marker_right = UV.x >= 1.0 - texel_size.x
		? 0.0
		: texture(mask_texture, UV + vec2(texel_size.x, 0.0)).r;
	vec4 final_color = vec4(0.0);

	float blink = step(0.5, fract(TIME * caret_blink_speed));
	bool caret_edge = caret_marker_after_caret
		? marker_here > 0.5 && marker_left < 0.5
		: marker_here > 0.5 && marker_right < 0.5;

	if (caret_edge) {
		final_color = caret_color;
		final_color.a *= blink;
	} else if (mask_selection.b > 0.5) {
		final_color = selection_color;
	}

	COLOR = final_color;
}