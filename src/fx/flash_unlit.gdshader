shader_type canvas_item;
render_mode unshaded;
// Hit flash for actors that live in lit settlements: like flash.gdshader,
// but drawn at full brightness so they read against the village art.
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(c.rgb, flash_color.rgb, flash), c.a);
}
