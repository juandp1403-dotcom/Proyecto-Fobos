// Proyecto Fobos — cielo con la proyección de DOOM: cilíndrico, repetido 4 veces por vuelta y
// sin perspectiva vertical (r_sky.c / r_plane.c). Se aplica a los techos y paredes con F_SKY1.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D sector_data : filter_nearest, repeat_disable;
uniform sampler2D sky_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float world_scale = 0.03125;
uniform float brightness = 1.0;

void vertex() {
	vec4 d = texelFetch(sector_data, ivec2(int(CUSTOM0.x + 0.5), 0), 0);
	VERTEX.y = (CUSTOM0.y < 0.5 ? d.r : d.g) * world_scale;
}

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float u = atan(dir.x, -dir.z) / 6.2831853 * 4.0;
	float v = clamp(0.58 - asin(clamp(dir.y, -1.0, 1.0)) / 1.25, 0.002, 0.998);
	ALBEDO = texture(sky_tex, vec2(u, v)).rgb * brightness;
}
