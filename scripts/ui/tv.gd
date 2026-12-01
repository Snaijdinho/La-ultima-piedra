extends Control
## Dibuja el televisor y su panel lateral (basado en el boceto resources/mainscreen.png).
## Cuando Arte tenga una imagen del televisor, se reemplaza esto por un TextureRect.

const MADERA := Color(0.36, 0.2, 0.1)
const MADERA_OSC := Color(0.22, 0.12, 0.06)
const MARCO := Color(0.08, 0.07, 0.07)

var led_encendido := false:
	set(v):
		led_encendido = v
		queue_redraw()


var perilla_volumen := 2:
	set(v):
		perilla_volumen = v
		queue_redraw()


func _draw() -> void:
	# Pared del cuarto
	for i in 24:
		var c := Color(0.1, 0.07, 0.09).lerp(Color(0.03, 0.02, 0.03), i / 23.0)
		draw_rect(Rect2(0, i * 30, 1280, 30), c)
	# Mesa
	draw_rect(Rect2(0, 690, 1280, 30), MADERA_OSC.darkened(0.3))

	# Cuerpo del televisor
	_caja(Rect2(30, 40, 1040, 645), MADERA, 18)
	_caja(Rect2(52, 66, 996, 580), MARCO, 14)
	# Vidrio alrededor de la pantalla
	draw_rect(Rect2(66, 86, 968, 548), Color(0.02, 0.02, 0.02))
	# Placa con el nombre
	draw_rect(Rect2(470, 652, 160, 24), MADERA_OSC)
	draw_string(get_theme_default_font(), Vector2(470, 670), "CANTUÑA", HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0.85, 0.7, 0.4))
	# Patas
	draw_rect(Rect2(90, 685, 30, 8), MADERA_OSC)
	draw_rect(Rect2(980, 685, 30, 8), MADERA_OSC)

	# Panel de control lateral
	_caja(Rect2(1090, 40, 165, 400), MADERA, 12)
	draw_rect(Rect2(1090, 40, 22, 400), MADERA_OSC)
	# LED
	var led := Color(0.2, 1.0, 0.3) if led_encendido else Color(0.5, 0.05, 0.05)
	draw_circle(Vector2(1222, 126), 9, MARCO)
	draw_circle(Vector2(1222, 126), 6, led)
	draw_string(get_theme_default_font(), Vector2(1125, 131), "ENCENDIDO", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.75, 0.6))
	# Parlante con perillas
	_caja(Rect2(1125, 150, 115, 270), MADERA_OSC, 6)
	for y in range(160, 412, 8):
		draw_line(Vector2(1132, y), Vector2(1233, y), Color(0.12, 0.07, 0.04), 2.0)
	for p in [[Vector2(1182, 225), "VOLUMEN", -2.0 + perilla_volumen * 1.3], [Vector2(1182, 340), "CANAL", 0.7]]:
		draw_circle(p[0], 30, MARCO)
		draw_circle(p[0], 25, Color(0.55, 0.5, 0.45))
		draw_line(p[0], p[0] + Vector2(0, -22).rotated(p[2]), MARCO, 3.0)
		draw_string(get_theme_default_font(), p[0] + Vector2(-40, 46), p[1], HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(0.85, 0.75, 0.6))

	# Caja inferior: controles
	_caja(Rect2(1090, 458, 165, 227), MADERA, 12)
	_caja(Rect2(1102, 470, 141, 203), Color(0.9, 0.85, 0.72), 4)


func _caja(r: Rect2, color: Color, radio: int) -> void:
	var e := StyleBoxFlat.new()
	e.bg_color = color
	e.set_corner_radius_all(radio)
	e.border_color = color.darkened(0.5)
	e.set_border_width_all(2)
	draw_style_box(e, r)
