// Proyecto Fobos — monstruos, objetos y armas 3D. La luz del sector llega por instancia
// (obj_light, ya con el oscurecimiento por distancia de DOOM) y se suman las luces dinámicas.
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(0.6);
uniform vec3 glow_color : source_color = vec3(0.0);
uniform float glow_strength = 0.0;
uniform float roughness = 0.6;
uniform float metallic = 0.2;
uniform float alpha_scale = 1.0;
// luz de contorno: separa la silueta del fondo oscuro (tono infernal cálido)
uniform vec3 rim_color : source_color = vec3(1.0, 0.42, 0.22);
uniform float rim_strength = 0.45;
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_detail = false;
// x = luz del sector, y = destello blanco al recibir daño, z = disolución (1 = entero)
uniform vec4 obj_params = vec4(1.0, 0.0, 1.0, 0.0);   // por instancia: cada modelo duplica sus materiales

varying vec3 v_obj;
varying float v_h;

void vertex() {
	v_obj = VERTEX;
	v_h = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - obj_params.w;   // altura sobre los pies (w = -100 la desactiva)
}

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void fragment() {
	vec3 c = color;
	if (use_detail) c *= texture(detail_tex, UV).rgb * 1.6;
	// suciedad procedural sutil para que no se vea plástico
	float n = hash(floor(v_obj * 24.0));
	float n2 = hash(floor(v_obj * 61.0));
	c *= 0.8 + 0.22 * n + 0.1 * n2;
	if (obj_params.z < 1.0 && hash(floor(v_obj * 40.0)) > obj_params.z) discard;
	ALBEDO = c;
	float relief = 0.55 + 0.6 * max(dot(NORMAL, normalize(vec3(0.35, 0.6, 0.72))), 0.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float lit = obj_params.x * obj_params.x;           // más contraste entre zonas claras y oscuras
	// luz cenital: piernas en penumbra, hombros y cabeza iluminados (lee mejor la silueta y da peso)
	lit *= mix(0.42, 1.15, smoothstep(0.05, 1.5, v_h));
	// brillo especular de piel húmeda / metal
	vec3 Lv = normalize(vec3(0.25, 0.85, 0.45));
	float spec = pow(max(dot(reflect(-Lv, NORMAL), VIEW), 0.0), 18.0) * (1.0 - roughness) * 0.9;
	EMISSION = c * lit * relief * 1.15 + vec3(spec) * lit * mix(vec3(1.0), c * 2.0, metallic) + rim_color * fres * rim_strength * (0.25 + obj_params.x)
		+ glow_color * glow_strength + vec3(obj_params.y);
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
