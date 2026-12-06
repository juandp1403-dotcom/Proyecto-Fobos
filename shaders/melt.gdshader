// Proyecto Fobos — fundido en columnas al entrar en un nivel (idea de f_wipe.c, a resolución nativa).
// Canvas item, válido en Forward+ y Compatibilidad; una sola lectura de textura por píxel.
// TEXTURE es la captura de la última imagen; cada columna baja según offs[] (0-1 = altura de pantalla).
// Donde la columna ya ha bajado se ve la escena nueva, que está detrás. GPL-2.0-or-later.
shader_type canvas_item;

uniform float offs[160];                 // desplazamiento de cada columna (0 = sin mover, 1 = fuera)
uniform float edge_shade = 0.55;         // brillo del borde superior de cada columna (0-1)
uniform float edge_width = 0.02;         // alto del sombreado del borde, en fracción de pantalla

void fragment() {
	int col = clamp(int(UV.x * 160.0), 0, 159);
	float sy = UV.y - max(offs[col], 0.0);             // fila de la captura que cae en este píxel
	vec4 c = texture(TEXTURE, vec2(UV.x, max(sy, 0.0)));
	c.rgb *= mix(edge_shade, 1.0, smoothstep(0.0, edge_width, sy));
	COLOR = vec4(c.rgb, step(0.0, sy));                // por encima de la columna: transparente
}
