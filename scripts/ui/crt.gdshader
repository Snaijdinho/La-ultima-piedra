shader_type canvas_item;
// Efecto de televisor viejo encima de la pantalla del juego.
// encendido: 0 = apagada (negro), 1 = encendida. Al animarlo se ve la línea típica de los CRT.
// estatica: 1 = nieve de TV.

uniform float encendido : hint_range(0.0, 1.0) = 1.0;
uniform float estatica : hint_range(0.0, 1.0) = 0.0;
uniform float lineas : hint_range(0.0, 1.0) = 0.16;

float rand(vec2 c) {
	return fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Líneas de barrido
	float scan = sin(uv.y * 360.0 * 3.14159) * 0.5 + 0.5;
	vec4 col = vec4(0.0, 0.0, 0.0, scan * lineas);
	// Viñeta (esquinas más oscuras)
	vec2 d = abs(uv - 0.5) * 2.0;
	float v = pow(d.x, 10.0) + pow(d.y, 10.0);
	col.a = clamp(col.a + v * 0.6, 0.0, 1.0);
	// Nieve
	if (estatica > 0.0) {
		float n = rand(floor(uv * vec2(320.0, 180.0)) + fract(TIME) * 37.0);
		col = mix(col, vec4(vec3(n), 1.0), estatica);
	}
	// Encendido: solo se ve una franja horizontal que crece desde el centro
	float franja = abs(uv.y - 0.5) * 2.0;
	if (franja > encendido) {
		col = vec4(0.0, 0.0, 0.0, 1.0);
	} else if (encendido < 0.05) {
		col = vec4(1.0, 1.0, 1.0, 1.0);
	}
	COLOR = col;
}
