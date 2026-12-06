// Proyecto Fobos — posproceso de pantalla: gradación de color, viñeta y grano. Se dibuja
// después del mundo y del arma, y antes del HUD (que queda nítido).
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;   // 1:1, sin mipmaps (generarlos cada fotograma es caro)
uniform float vignette = 0.55;
uniform float grain = 0.035;
uniform float saturation = 0.92;
uniform float lift = 0.0;
uniform vec3 shadows_tint = vec3(0.92, 1.0, 1.04);
uniform vec3 highlights_tint = vec3(1.08, 1.0, 0.9);
uniform float time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + time * 37.0) * 43758.5453); }

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c *= mix(shadows_tint, highlights_tint, smoothstep(0.1, 0.7, l));
	c = c + lift;
	vec2 d = SCREEN_UV - 0.5;
	float v = 1.0 - dot(d, d) * vignette * 2.2;
	c *= clamp(v, 0.0, 1.0);
	c += (hash(SCREEN_UV * 640.0) - 0.5) * grain;
	COLOR = vec4(c, 1.0);
}
