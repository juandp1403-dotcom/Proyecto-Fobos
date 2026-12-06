// Proyecto Fobos — como model.gdshader, pero con el material de cada pieza guardado en la malla
// (Models.merge_parts): así un modelo entero se dibuja en una sola llamada en vez de una por material.
// CUSTOM0 = color lineal + rugosidad · CUSTOM1 = brillo propio (color × intensidad) + metalicidad
// CUSTOM2 = color del contorno + intensidad del contorno. GPL-2.0-or-later.
shader_type spatial;
render_mode cull_back;

// x = luz del sector, y = destello blanco al recibir daño, z = disolución (1 = entero), w = altura de los pies
uniform vec4 obj_params = vec4(1.0, 0.0, 1.0, 0.0);

varying vec3 v_obj;
varying float v_h;
varying vec4 v_col;
varying vec4 v_glow;
varying vec4 v_rim;

void vertex() {
	v_obj = VERTEX;
	v_h = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - obj_params.w;
	v_col = CUSTOM0; v_glow = CUSTOM1; v_rim = CUSTOM2;
}

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void fragment() {
	vec3 c = v_col.rgb;
	float roughness = v_col.a;
	float metallic = v_glow.a;
	float n = hash(floor(v_obj * 24.0));
	float n2 = hash(floor(v_obj * 61.0));
	c *= 0.8 + 0.22 * n + 0.1 * n2;
	if (obj_params.z < 1.0 && hash(floor(v_obj * 40.0)) > obj_params.z) discard;
	ALBEDO = c;
	float relief = 0.55 + 0.6 * max(dot(NORMAL, normalize(vec3(0.35, 0.6, 0.72))), 0.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float lit = obj_params.x * obj_params.x;
	lit *= mix(0.42, 1.15, smoothstep(0.05, 1.5, v_h));
	vec3 Lv = normalize(vec3(0.25, 0.85, 0.45));
	float spec = pow(max(dot(reflect(-Lv, NORMAL), VIEW), 0.0), 18.0) * (1.0 - roughness) * 0.9;
	EMISSION = c * lit * relief * 1.15 + vec3(spec) * lit * mix(vec3(1.0), c * 2.0, metallic) + v_rim.rgb * fres * v_rim.a * (0.25 + obj_params.x)
		+ v_glow.rgb + vec3(obj_params.y);
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
