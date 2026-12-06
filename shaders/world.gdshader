// Proyecto Fobos — paredes, suelos y techos. GPL-2.0-or-later.
// Las alturas y la luz de cada sector viven en una textura de datos (sector_data) que la
// simulación actualiza cada frame: una puerta que sube es solo un número que cambia.
// Luz: bandas y oscurecimiento por distancia de DOOM (r_main.c), más contraste, oclusión
// ambiental barata junto a suelo y techo, variación de tono a gran escala y luces dinámicas.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform sampler2D sector_data : filter_nearest, repeat_disable;   // R suelo, G techo, B luz
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform bool has_emission = false;
uniform bool has_rough = false;
uniform bool masked = false;
uniform vec2 tex_size = vec2(64.0, 64.0);        // tamaño en unidades de mapa
uniform vec2 scroll = vec2(0.0);
uniform float world_scale = 0.03125;             // 1/32: unidades de DOOM → metros
uniform float light_gain = 1.05;
uniform float glow = 1.0;
uniform float time_anim = 0.0;
uniform bool liquid = false;
uniform float contrast = 1.22;                   // >1 = sombras más profundas
uniform float macro_amount = 0.22;

varying float v_light;
varying float v_contrast;
varying float v_kind;
varying float v_above_floor;
varying float v_below_ceil;
varying vec3 v_world;

vec4 sector(float s) { return texelFetch(sector_data, ivec2(int(s + 0.5), 0), 0); }

void vertex() {
	// CUSTOM0 = (sector de la altura, 0 suelo / 1 techo, sector de referencia de V, 0/1)
	// CUSTOM1 = (desplazamiento de V, sector de la luz, contraste falso, tipo: 0 pared 1 suelo 2 techo)
	vec4 hs = sector(CUSTOM0.x);
	float h = (CUSTOM0.y < 0.5 ? hs.r : hs.g) + CUSTOM2.x;
	VERTEX.y = h * world_scale;
	v_kind = CUSTOM1.w;
	if (CUSTOM1.w < 0.5) {
		vec4 rs = sector(CUSTOM0.z);
		float vref = (CUSTOM0.w < 0.5 ? rs.r : rs.g) + CUSTOM1.x;
		UV.y = (vref - h) / tex_size.y;
	}
	UV += scroll / tex_size;
	vec4 ls = sector(CUSTOM1.y);
	v_light = ls.b;
	v_contrast = CUSTOM1.z;
	v_above_floor = h - ls.r;
	v_below_ceil = ls.g - h;
	v_world = VERTEX;
}

void fragment() {
	vec2 uv = UV;
	if (liquid) uv += vec2(sin(time_anim * 1.3 + UV.y * 6.0), cos(time_anim * 1.1 + UV.x * 6.0)) * 0.015;
	vec4 alb = texture(albedo_tex, uv);
	if (masked && alb.a < 0.5) discard;
	// variación de tono a gran escala (rompe la repetición de las texturas)
	vec3 mac = texture(macro_tex, (v_world.xz + v_world.y * 0.5) * 0.045).rgb;
	vec3 tintv = mix(vec3(1.0), vec3(0.82 + mac.r * 0.36, 0.84 + mac.g * 0.3, 0.86 + mac.b * 0.26), macro_amount * 4.0);
	vec3 base_col = alb.rgb * tintv;
	ALBEDO = base_col;
	vec3 nts;
	if (has_normal) {
		nts = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	} else {
		vec2 px = 1.0 / vec2(textureSize(albedo_tex, 0));
		float l0 = dot(alb.rgb, vec3(0.299, 0.587, 0.114));
		float lx = dot(texture(albedo_tex, uv + vec2(px.x, 0.0)).rgb, vec3(0.299, 0.587, 0.114));
		float ly = dot(texture(albedo_tex, uv + vec2(0.0, px.y)).rgb, vec3(0.299, 0.587, 0.114));
		nts = normalize(vec3((l0 - lx) * 3.0, (l0 - ly) * 3.0, 1.0));
	}
	NORMAL_MAP = nts * 0.5 + 0.5;
	vec3 n = normalize(TANGENT * nts.x + BINORMAL * nts.y + NORMAL * nts.z);
	float relief = 0.62 + 0.55 * max(dot(n, normalize(vec3(0.35, 0.6, 0.72))), 0.0);
	// luz de DOOM: banda del sector + contraste falso + oscurecimiento por distancia
	float band = clamp(v_light / 16.0 + v_contrast, 0.0, 15.0);
	float startmap = (15.0 - band) * 4.0;
	float depth = max(-VERTEX.z / world_scale, 1.0);
	float level = clamp(startmap - min(1280.0 / depth, 23.5), 0.0, 31.0);
	float bright = pow(1.0 - level / 32.0, contrast);
	// oclusión ambiental barata: esquinas con suelo y techo
	float ao = 1.0;
	if (v_kind < 0.5) {
		ao *= mix(0.45, 1.0, smoothstep(0.0, 40.0, v_above_floor));
		ao *= mix(0.6, 1.0, smoothstep(0.0, 24.0, v_below_ceil));
	}
	vec3 base = base_col * bright * relief * ao * light_gain;
	vec3 em = vec3(0.0);
	if (has_emission) em = texture(emission_tex, uv).rgb * glow * (liquid ? 0.22 + 0.1 * sin(time_anim * 2.0) : 1.4);
	if (liquid) base *= 0.75;
	EMISSION = base + em;
	float r = has_rough ? texture(rough_tex, uv).r : 0.62;
	ROUGHNESS = r;
	METALLIC = 0.3;
	SPECULAR = 0.5;
	AO = ao;
}
