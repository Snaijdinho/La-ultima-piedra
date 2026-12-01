extends Node2D
## Batalla por turnos. El enemigo AVISA lo que va a hacer y tú decides.
## Tipos de enemigo (ver Datos.ENEMIGOS):
##  normal  → bajar su Voluntad a 0 (Orar 10, Farol 20 + aturde, Agua bendita 40 + aturde).
##  capataz → orar casi no sirve: aturdirlo con el farol cuando camina bajo una piedra
##            y luego "Cortar cuerda". Cae con 3 piedras.
##  alma    → no se le hace daño: hay que "Hablar" y responder con compasión.
##  lucifer → no se le gana: aguantar 6 campanadas; "Citar cláusula" le quita el turno.
## Si tu Vida llega a 0, el diablo te revive (−25 Alma).

signal _elegido(indice: int)
signal _tecla

var muestra_hud := true

const DANO_ORAR := 10
const DANO_FAROL := 20
const DANO_AGUA := 40
const VIDA_OFERTA_DIABLO := 30

var datos: Dictionary
var tipo := "normal"
var progreso := 0          ## Voluntad que le queda / piedras que quedan / calma / campanadas
var progreso_max := 1
var turno_libre := false   ## tras esquivar: el enemigo no ataca la próxima ronda
var oferta_hecha := false
var ronda := 0

# Capataz
var aturdido_bajo_piedra := false
# Alma
var lamento_actual := {}
var _lamentos_restantes := []
# Lucifer
var frase_actual := {}
var _frases_restantes := []

var _defensas := {}

var dibujo: DibujoEnemigo
var barra := ProgressBar.new()
var etiqueta_barra := Label.new()
var nombre_enemigo := Label.new()
var aviso := Label.new()
var frase := Label.new()
var caja := Panel.new()
var menu := VBoxContainer.new()
var mensaje := Label.new()
var indicador := Label.new()

var _opciones: Array = []
var _habilitadas: Array = []
var _seleccion := 0
var _eligiendo := false
var _esperando_tecla := false


func _ready() -> void:
	datos = Datos.ENEMIGOS.get(Juego.enemigo_actual, Datos.ENEMIGOS["cargador"])
	tipo = datos.get("tipo", "normal")
	match tipo:
		"normal":
			progreso_max = datos.voluntad
			progreso = progreso_max
		"capataz":
			progreso_max = datos.piedras
			progreso = progreso_max
		"alma":
			progreso_max = datos.calma
			progreso = 0
			_lamentos_restantes = datos.lamentos.duplicate()
			_lamentos_restantes.shuffle()
		"lucifer":
			progreso_max = datos.campanadas
			progreso = 0
			_frases_restantes = Datos.FRASES_LUCIFER.duplicate()
	_construir_interfaz()
	Sonido.ambiente("lucifer" if tipo == "lucifer" else "batalla")
	_bucle.call_deferred()


# ======================================================================
# Flujo principal
# ======================================================================

func _bucle() -> void:
	await get_tree().create_timer(0.4).timeout
	await _mensaje(datos.intro)
	while true:
		ronda += 1
		var ataque := _preparar_ronda()

		if tipo in ["normal", "capataz"] and Estado.vida < VIDA_OFERTA_DIABLO and not oferta_hecha:
			oferta_hecha = true
			if await _oferta_diablo():
				return

		var accion := await _elegir_accion(ataque)
		var r := await _resolver_accion(accion, ataque)
		if await _revisar_victoria():
			return

		if not ataque.is_empty() and not r.cancela:
			var sigue := await _ataque_enemigo(ataque, r.mult)
			if not sigue:
				return

		if tipo == "lucifer":
			progreso += 1
			_actualizar_barra()
			Sonido.tocar("campana")
			await _mensaje("¡DONG! Suena la campanada %d de %d." % [progreso, progreso_max])
			if await _revisar_victoria():
				return


## Decide qué hará el enemigo esta ronda y lo muestra. Devuelve el ataque ({} = no ataca).
func _preparar_ronda() -> Dictionary:
	frase.text = ""
	var ataque := {}
	if turno_libre:
		turno_libre = false
		_mostrar_aviso("Turno libre: no puede atacarte.")
		return {}
	match tipo:
		"capataz":
			if aturdido_bajo_piedra:
				_mostrar_aviso("¡Está aturdido justo debajo de una piedra colgante!")
				return {}
			# Cada 3 rondas (o al azar) camina bajo una piedra
			if ronda % 3 == 2 or randf() < 0.25:
				ataque = Datos.ATAQUES["bajo_piedra"].duplicate()
			else:
				ataque = Datos.ATAQUES[datos.ataques.pick_random()].duplicate()
				if ataque.nombre == "Embestida" and progreso <= 1:
					ataque.dano = 40  # más fuerte después de la 2.ª piedra
		"alma":
			if _lamentos_restantes.is_empty():
				_lamentos_restantes = datos.lamentos.duplicate()
				_lamentos_restantes.shuffle()
			lamento_actual = _lamentos_restantes.pop_back()
			_mostrar_aviso("«" + lamento_actual.texto + "»")
			return {}  # el alma solo ataca si la provocas
		"lucifer":
			if _frases_restantes.is_empty():
				_frases_restantes = Datos.FRASES_LUCIFER.duplicate()
			frase_actual = _frases_restantes.pop_front()
			frase.text = "«" + frase_actual.frase + "»"
			ataque = Datos.ATAQUES[datos.ataques.pick_random()].duplicate()
		_:
			ataque = Datos.ATAQUES[datos.ataques.pick_random()].duplicate()
	_defensas = ataque.get("defensas", {})
	_mostrar_aviso(ataque.aviso)
	return ataque


func _elegir_accion(ataque: Dictionary) -> Dictionary:
	var h := Estado.tiene_herramientas
	while true:
		var opciones := []
		var habil := []
		var ids := []
		match tipo:
			"alma":
				ids = ["hablar", "orar", "farol", "objetos"]
				opciones = ["Hablar", "Orar", "Farol (aceite %d)" % Estado.aceite, "Objetos"]
				habil = [true, true, h and Estado.aceite > 0, h and Estado.agua_bendita > 0]
			"lucifer":
				ids = ["defender", "citar", "orar", "objetos"]
				opciones = ["Defender", "Citar cláusula", "Orar", "Objetos"]
				habil = [not ataque.is_empty(), not Estado.clausulas.is_empty(), true, h and Estado.agua_bendita > 0]
			_:
				ids = ["orar", "farol", "defender", "objetos"]
				opciones = ["Orar", "Farol (aceite %d)" % Estado.aceite, "Defender", "Objetos"]
				habil = [true, h and Estado.aceite > 0, not ataque.is_empty(), h and Estado.agua_bendita > 0]
				if tipo == "capataz" and aturdido_bajo_piedra:
					ids.insert(0, "cortar")
					opciones.insert(0, "Cortar cuerda")
					habil.insert(0, true)
		var i := await _elegir(opciones, habil)
		match ids[i]:
			"orar", "farol", "cortar":
				return {"tipo": ids[i]}
			"defender":
				var nombres := _defensas.keys()
				nombres.shuffle()  # las 3 defensas salen en distinto orden cada vez
				var d := await _elegir(nombres + ["Volver"], [true, true, true, true])
				if d < nombres.size():
					return {"tipo": "defender", "defensa": nombres[d]}
			"objetos":
				var o := await _elegir(["Agua bendita (%d)" % Estado.agua_bendita, "Volver"], [Estado.agua_bendita > 0, true])
				if o == 0:
					return {"tipo": "agua"}
			"hablar":
				var ops: Array = lamento_actual.opciones
				var d2 := await _elegir(ops + ["Volver"], [true, true, true, true])
				if d2 < ops.size():
					return {"tipo": "hablar", "respuesta": d2}
			"citar":
				var cl: Array = Estado.clausulas.duplicate()
				var hab := []
				for c in cl:
					hab.append(true)
				var d3 := await _elegir(cl + ["Volver"], hab + [true])
				if d3 < cl.size():
					return {"tipo": "citar", "clausula": cl[d3]}
	return {}


## Aplica tu acción. Devuelve {"cancela": bool (el enemigo pierde su ataque), "mult": float}.
func _resolver_accion(accion: Dictionary, ataque: Dictionary) -> Dictionary:
	var r := {"cancela": false, "mult": 1.0}
	match accion.tipo:
		"orar":
			await _mensaje("Cantuña reza en voz alta.")
			match tipo:
				"normal":
					await _danar_enemigo(DANO_ORAR)
				"capataz":
					await _mensaje("El Capataz se ríe. Orar casi no le hace nada… Mira esas piedras colgantes.")
				"alma":
					await _lamento("La oración la hiere y la enfurece.")
				"lucifer":
					await _mensaje("Lucifer sonríe. «Reza todo lo que quieras.»")
		"farol":
			Estado.aceite -= 1
			Sonido.tocar("golpe", 1.4)
			await _mensaje("¡Levantas el farol! La luz lo ciega.")
			if tipo == "alma":
				await _lamento("La luz la asusta.")
			else:
				r.cancela = true
				if tipo == "normal":
					await _danar_enemigo(DANO_FAROL)
				elif tipo == "capataz" and ataque.get("especial", "") == "bajo_piedra":
					aturdido_bajo_piedra = true
					dibujo.golpe()
					await _mensaje("¡El Capataz queda aturdido justo debajo de la piedra!")
		"agua":
			Estado.agua_bendita -= 1
			Sonido.tocar("golpe", 0.8)
			await _mensaje("¡Lanzas agua bendita!")
			match tipo:
				"alma":
					await _lamento("El agua la quema.")
				"lucifer":
					r.cancela = true
					await _mensaje("El agua hierve sobre su piel. Retrocede un paso.")
				"capataz":
					r.cancela = true
					dibujo.golpe()
					if ataque.get("especial", "") == "bajo_piedra":
						aturdido_bajo_piedra = true
						await _mensaje("¡El Capataz queda aturdido justo debajo de la piedra!")
					else:
						await _mensaje("El Capataz ruge y se tambalea.")
				_:
					r.cancela = true
					await _danar_enemigo(DANO_AGUA)
		"cortar":
			aturdido_bajo_piedra = false
			Sonido.tocar("piedra")
			_sacudir(6.0)
			progreso -= 1
			_actualizar_barra()
			dibujo.piedras = progreso
			dibujo.golpe()
			if progreso <= 0:
				await _mensaje("¡Cortas la última cuerda! La piedra marcada le cae encima.")
			else:
				await _mensaje("¡Cortas la cuerda! La piedra le cae encima. Quedan %d." % progreso)
		"defender":
			r.mult = ataque.defensas[accion.defensa]
			await _mensaje("Cantuña elige: %s." % accion.defensa)
		"hablar":
			if accion.respuesta == lamento_actual.correcta:
				progreso += 1
				_actualizar_barra()
				dibujo.modulate.a = 1.0 - 0.3 * progreso
				await _mensaje("El alma se queda quieta. Su llanto se vuelve más suave.")
			else:
				await _lamento("Tus palabras la hieren.")
		"citar":
			Sonido.tocar("seleccion")
			await _mensaje("Cantuña: «%s»." % accion.clausula)
			if accion.clausula == frase_actual.get("clausula", ""):
				r.cancela = true
				Estado.sospecha -= 10
				dibujo.golpe()
				await Juego.decir([["Lucifer", "…¡Indio astuto!"]])
				await _mensaje("Lucifer pierde su turno. (−10 Sospecha)")
			else:
				await _mensaje("Esa cláusula no responde a lo que dijo. Lucifer se ríe.")
	return r


## El enemigo ejecuta su ataque. Devuelve false si la batalla terminó (revive / final).
func _ataque_enemigo(ataque: Dictionary, mult: float) -> bool:
	if mult == 0.0:
		if tipo == "capataz" and ataque.get("especial", "") == "bajo_piedra":
			# Plan B si no queda aceite: al esquivar, el látigo se enreda en la cuerda
			aturdido_bajo_piedra = true
			await _mensaje("¡Esquivas! El látigo se enreda en la cuerda y el Capataz queda atrapado bajo la piedra.")
			return true
		await _mensaje("¡Esquivaste el %s! Tienes un turno libre." % ataque.nombre.to_lower())
		turno_libre = true
		return true
	var extra := " (mitad)" if mult == 0.5 else ""
	_sacudir(4.0 if mult >= 1.0 else 2.0)
	Sonido.tocar("dano")
	await Juego.fade.destello(Color(0.8, 0, 0), 1)
	var partes := []
	var resultado := "ok"
	if ataque.has("dano"):
		var d := int(round(ataque.dano * mult))
		resultado = Estado.danar(d)
		partes.append("pierdes %d de Vida" % d)
	if ataque.has("alma"):
		var a := int(round(ataque.alma * mult))
		Estado.alma -= a
		partes.append("pierdes %d de Alma" % a)
	if ataque.has("sospecha"):
		var s := int(round(ataque.sospecha * mult))
		Estado.sospecha += s
		partes.append("la Sospecha sube %d" % s)
	var grito := "¡Arrarray! (¡quema!) " if ataque.nombre == "Fuego" else "¡Ayayay! "
	await _mensaje("%s%s: %s. Resultado: %s%s." % [grito, datos.nombre, ataque.nombre, ", ".join(partes), extra])
	if Juego.revisar_final():
		return false
	if resultado == "rosario":
		await _mensaje("¡El rosario se rompe y te salva del golpe mortal!")
	elif resultado == "revive":
		return await _revivir()
	return true


func _lamento(motivo: String) -> void:
	Sonido.tocar("susurro", 0.7)
	_sacudir(3.0)
	await Juego.fade.destello(Color(0.4, 0.6, 1.0), 1)
	var d: int = datos.get("dano_lamento", 25)
	var resultado := Estado.danar(d)
	await _mensaje("%s ¡Lamento! Pierdes %d de Vida." % [motivo, d])
	if resultado == "rosario":
		await _mensaje("¡El rosario se rompe y te salva!")
	elif resultado == "revive":
		await _revivir()


func _danar_enemigo(cantidad: int) -> void:
	progreso = maxi(progreso - cantidad, 0)
	_actualizar_barra()
	dibujo.golpe()
	Sonido.tocar("golpe")
	await _mensaje("%s pierde %d de Voluntad." % [datos.nombre, cantidad])


func _revisar_victoria() -> bool:
	if Juego.en_transicion:
		return true
	var gano := false
	match tipo:
		"normal", "capataz":
			gano = progreso <= 0
		"alma", "lucifer":
			gano = progreso >= progreso_max
	if gano:
		await _victoria()
	return gano


func _victoria() -> void:
	aviso.text = ""
	frase.text = ""
	match tipo:
		"alma":
			await Juego.decir([
				["Alma en pena", "¿Tú también firmaste…?"],
				["Alma en pena", "Nadie nos dijo que había letra pequeña… Gracias."],
			])
		"lucifer":
			await _amanecer()
			return
	Sonido.tocar("victoria")
	var t := create_tween()
	t.tween_property(dibujo, "modulate:a", 0.0, 0.8)
	await t.finished
	match tipo:
		"capataz":
			await _mensaje("¡El Capataz cae aplastado y se deshace en humo!")
			await _mensaje("Entre los escombros brilla la piedra marcada. Cantuña la recoge.")
			Estado.sospecha += 10
			Estado.poner_flag("piedra_marcada")
			await Juego.decir([["Capataz", "El amo… lo sabrá… (+10 Sospecha)"]])
			if Juego.revisar_final():
				return
		"alma":
			await _mensaje("El alma se desvanece en paz.")
		_:
			await _mensaje("¡%s se desvanece en humo!" % datos.nombre)
	Juego.terminar_batalla("victoria")


func _amanecer() -> void:
	var luz := ColorRect.new()
	luz.size = Vector2(640, 360)
	luz.color = Color(1, 0.85, 0.5, 0)
	luz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(luz)
	var t := create_tween()
	t.tween_property(luz, "color:a", 0.6, 2.0)
	t.parallel().tween_property(dibujo, "position:y", dibujo.position.y + 200, 2.5)
	await Juego.decir([["Lucifer", "No… NO… ¡Me engañaste!"]])
	await Juego.decir([["Cantuña", "¡Inti llukshin! (¡Sale el sol!)"]])
	await _mensaje("El primer rayo de sol toca el atrio. Lucifer se hunde en la tierra.")
	await _mensaje("El hueco de la piedra que falta queda vacío… para siempre.")
	Estado.poner_flag("amanecer")
	var verdad := Estado.flag("obrero_ayudado") and Estado.flag("fraile_desenmascarado")
	Juego.ir_a_final("verdad_oculta" if verdad else "salvacion")


func _revivir() -> bool:
	await Juego.fade.oscurecer(0.6)
	if tipo == "lucifer":
		await Juego.decir([
			["Lucifer", "No te mueras todavía. Te quiero entero al amanecer."],
			["", "Lucifer te levanta del suelo. (−25 Alma)"],
		])
	else:
		await Juego.decir([
			["Diablo", "Todavía no, Cantuña. Si mueres, tu alma se me escapa."],
			["Diablo", "Te levanto… pero esto se paga."],
			["", "El diablo te revive. (−25 Alma)"],
		])
	Estado.revivir()
	await Juego.fade.aclarar(0.2)
	if Juego.revisar_final():
		return false
	if tipo == "lucifer":
		return true  # la pelea final sigue
	Juego.terminar_batalla("revive")
	return false


func _oferta_diablo() -> bool:
	var r := await Juego.preguntar("Diablo",
		"Te ves cansado, Cantuña. Puedo terminar esta pelea ahora mismo…",
		["Rechazar", "Aceptar (−20 Alma, +20 Sospecha)"])
	if r == 1:
		Estado.alma -= 20
		Estado.sospecha += 20
		await Juego.decir([["Diablo", "Así me gusta. Recuerda quién te ayudó."]])
		if Juego.revisar_final():
			return true
		progreso = 0
		await _victoria()
		return true
	await Juego.decir([["Cantuña", "No necesito tu ayuda."]])
	return false


# ======================================================================
# Menú y mensajes
# ======================================================================

func _mensaje(texto: String) -> void:
	_mostrar_menu(false)
	mensaje.text = texto
	mensaje.visible_ratio = 0.0
	var t := create_tween()
	t.tween_property(mensaje, "visible_ratio", 1.0, maxf(texto.length() / 60.0, 0.1))
	await get_tree().process_frame
	_esperando_tecla = true
	await _tecla
	t.kill()
	mensaje.visible_ratio = 1.0


func _elegir(opciones: Array, habilitadas: Array) -> int:
	_opciones = opciones
	_habilitadas = habilitadas
	_seleccion = habilitadas.find(true)
	mensaje.text = ""
	_mostrar_menu(true)
	await get_tree().process_frame
	_eligiendo = true
	var i: int = await _elegido
	_eligiendo = false
	return i


func _mostrar_menu(si: bool) -> void:
	menu.visible = si
	indicador.visible = not si
	for h in menu.get_children():
		h.queue_free()
	if not si:
		return
	var tam := 13 if _opciones.size() <= 4 else 11
	for i in _opciones.size():
		var l := Label.new()
		l.add_theme_font_size_override("font_size", tam)
		var txt: String = _opciones[i]
		if i == _seleccion:
			l.text = "> " + txt
			l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		else:
			l.text = "   " + txt
		if not _habilitadas[i]:
			l.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
		menu.add_child(l)


func _process(_delta: float) -> void:
	if Juego.dialogo.visible:
		return
	if _esperando_tecla and Input.is_action_just_pressed("aceptar"):
		if mensaje.visible_ratio < 1.0:
			mensaje.visible_ratio = 1.0
		else:
			_esperando_tecla = false
			_tecla.emit()
		return
	if not _eligiendo:
		return
	if Input.is_action_just_pressed("arriba") or Input.is_action_just_pressed("abajo"):
		var paso := -1 if Input.is_action_just_pressed("arriba") else 1
		for k in _opciones.size():
			_seleccion = wrapi(_seleccion + paso, 0, _opciones.size())
			if _habilitadas[_seleccion]:
				break
		Sonido.tocar("texto")
		_mostrar_menu(true)
	elif Input.is_action_just_pressed("aceptar") and _seleccion >= 0 and _habilitadas[_seleccion]:
		Sonido.tocar("seleccion")
		_elegido.emit(_seleccion)
	elif Input.is_action_just_pressed("cancelar") and _opciones.size() > 0 and str(_opciones[-1]) == "Volver":
		_elegido.emit(_opciones.size() - 1)


func _mostrar_aviso(texto: String) -> void:
	aviso.text = texto
	aviso.modulate.a = 0.0
	create_tween().tween_property(aviso, "modulate:a", 1.0, 0.3)


func _actualizar_barra() -> void:
	create_tween().tween_property(barra, "value", float(progreso), 0.3)


# ======================================================================
# Interfaz (provisional, hasta tener arte)
# ======================================================================

func _construir_interfaz() -> void:
	add_child(FondoBatalla.new())

	dibujo = DibujoEnemigo.new()
	dibujo.color = datos.color
	dibujo.estilo = tipo
	dibujo.piedras = progreso if tipo == "capataz" else 0
	dibujo.position = Vector2(320, 196)
	add_child(dibujo)

	nombre_enemigo.text = datos.nombre
	nombre_enemigo.position = Vector2(440, 8)
	nombre_enemigo.add_theme_font_size_override("font_size", 13)
	add_child(nombre_enemigo)

	barra.position = Vector2(440, 28)
	barra.size = Vector2(190, 9)
	barra.max_value = progreso_max
	barra.value = progreso
	barra.show_percentage = false
	barra.add_theme_font_size_override("font_size", 1)
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0.1, 0.05, 0.05)
	f.border_color = Color(0.6, 0.5, 0.45)
	f.set_border_width_all(1)
	var r := StyleBoxFlat.new()
	r.bg_color = {"alma": Color(0.6, 0.8, 1.0), "lucifer": Color(1, 0.8, 0.3)}.get(tipo, Color(0.85, 0.75, 0.6))
	barra.add_theme_stylebox_override("background", f)
	barra.add_theme_stylebox_override("fill", r)
	add_child(barra)

	etiqueta_barra.text = {"normal": "VOLUNTAD", "capataz": "PIEDRAS COLGANTES", "alma": "CALMA", "lucifer": "CAMPANADAS"}[tipo]
	etiqueta_barra.position = Vector2(440, 52)
	etiqueta_barra.add_theme_font_size_override("font_size", 9)
	add_child(etiqueta_barra)

	frase.position = Vector2(0, 204)
	frase.size = Vector2(640, 20)
	frase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frase.add_theme_font_size_override("font_size", 14)
	frase.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	frase.add_theme_color_override("font_outline_color", Color.BLACK)
	frase.add_theme_constant_override("outline_size", 4)
	add_child(frase)

	aviso.position = Vector2(0, 226)
	aviso.size = Vector2(640, 20)
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.add_theme_font_size_override("font_size", 13)
	aviso.add_theme_color_override("font_color", Color(1, 0.8, 0.3))
	aviso.add_theme_color_override("font_outline_color", Color.BLACK)
	aviso.add_theme_constant_override("outline_size", 4)
	add_child(aviso)

	caja.position = Vector2(8, 252)
	caja.size = Vector2(624, 100)
	var e := StyleBoxFlat.new()
	e.bg_color = Color(0.04, 0.02, 0.03, 0.95)
	e.border_color = Color(0.75, 0.6, 0.35)
	e.set_border_width_all(2)
	e.set_corner_radius_all(3)
	caja.add_theme_stylebox_override("panel", e)
	add_child(caja)

	menu.position = Vector2(14, 6)
	menu.add_theme_constant_override("separation", 0)
	caja.add_child(menu)

	mensaje.position = Vector2(14, 10)
	mensaje.size = Vector2(596, 80)
	mensaje.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mensaje.add_theme_font_size_override("font_size", 13)
	caja.add_child(mensaje)

	indicador.text = "»"
	indicador.position = Vector2(604, 80)
	indicador.add_theme_font_size_override("font_size", 10)
	caja.add_child(indicador)


func _sacudir(fuerza: float) -> void:
	var t := create_tween()
	for i in 5:
		t.tween_property(self, "position", Vector2(randf_range(-fuerza, fuerza), randf_range(-fuerza, fuerza)), 0.03)
	t.tween_property(self, "position", Vector2.ZERO, 0.03)


class FondoBatalla extends Node2D:
	func _draw() -> void:
		for i in 18:
			var c := Color(0.18, 0.02, 0.03).lerp(Color(0.02, 0.0, 0.02), i / 17.0)
			draw_rect(Rect2(0, i * 14, 640, 14), c)
		draw_rect(Rect2(0, 250, 640, 110), Color(0.03, 0.01, 0.02))
		for x in range(-20, 660, 40):
			draw_line(Vector2(x, 200), Vector2(320 + (x - 320) * 1.8, 252), Color(0.25, 0.08, 0.08, 0.5), 1.0)
		draw_line(Vector2(0, 200), Vector2(640, 200), Color(0.3, 0.1, 0.1, 0.6), 1.0)


class DibujoEnemigo extends Node2D:
	## Dibujo provisional de cada enemigo. Arte: reemplazar por un Sprite2D por tipo.
	var color := Color.DARK_RED
	var estilo := "normal"
	var piedras := 0
	var _destello := 0.0

	func golpe() -> void:
		_destello = 1.0
		var t := create_tween()
		t.tween_property(self, "_destello", 0.0, 0.3)
		var base := position
		t.parallel().tween_property(self, "position", base + Vector2(6, 0), 0.05)
		t.tween_property(self, "position", base, 0.08)

	func _process(_d: float) -> void:
		queue_redraw()

	const SPRITES := {
		"normal": [preload("res://resources/personajes/cargador.png"), 7.0],
		"capataz": [preload("res://resources/personajes/capataz.png"), 6.0],
		"lucifer": [preload("res://resources/personajes/elegante.png"), 7.0],
	}

	func _draw() -> void:
		var c := color.lerp(Color.WHITE, _destello)
		var y := sin(Time.get_ticks_msec() / 400.0) * 3.0
		if SPRITES.has(estilo):
			if estilo == "capataz":
				_piedras_colgantes()
			var tex: Texture2D = SPRITES[estilo][0]
			var k: float = SPRITES[estilo][1]
			var t := tex.get_size()
			draw_set_transform(Vector2(0, y), 0, Vector2(k, k))
			draw_rect(Rect2(-t.x / 2.0, -1, t.x, 2), Color(0, 0, 0, 0.4))
			if _destello < 0.5:
				draw_texture(tex, Vector2(-t.x / 2.0, -t.y))
			if estilo == "lucifer":  # fuego en las manos
				var fl := 1.0 + sin(Time.get_ticks_msec() / 90.0) * 0.4
				for x in [-7.5, 7.5]:
					draw_circle(Vector2(x, -11), fl + 0.8, Color(1, 0.4, 0.05, 0.6))
					draw_circle(Vector2(x, -11.3), fl, Color(1, 0.85, 0.3, 0.9))
			return
		match estilo:
			"alma":
				_alma(c, y * 2.0)
			"lucifer":
				_lucifer(c, y)
			"capataz":
				_piedras_colgantes()
				_demonio(c, y, 1.25, true)
			_:
				_demonio(c, y, 1.0, false)

	func _piedras_colgantes() -> void:
		draw_set_transform(Vector2.ZERO)
		var xs := [-230, -130, 220]
		for i in 3:
			var x: int = xs[i]
			var cae := i >= piedras
			if not cae:
				draw_line(Vector2(x, -190), Vector2(x, -95), Color(0.6, 0.5, 0.35), 2.0)
				draw_rect(Rect2(x - 18, -95, 36, 26), Color(0.45, 0.42, 0.38) if i != 2 else Color(0.55, 0.2, 0.15))
			else:
				draw_rect(Rect2(x - 18, -6, 36, 14), Color(0.3, 0.28, 0.26) if i != 2 else Color(0.45, 0.15, 0.12))

	func _demonio(c: Color, y: float, s: float, capataz: bool) -> void:
		draw_set_transform(Vector2(0, y), 0, Vector2(s, s))
		draw_rect(Rect2(-50, 2, 100, 8), Color(0, 0, 0, 0.4))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-40, 5), Vector2(40, 5), Vector2(32, -60), Vector2(18, -90),
			Vector2(-18, -90), Vector2(-32, -60)]), c)
		draw_circle(Vector2(0, -105), 24, c.lightened(0.1))
		var cuerno := Color(0.85, 0.8, 0.7)
		if capataz:  # cuernos retorcidos, máscara de Píllaro
			for sx in [-1, 1]:
				draw_colored_polygon(PackedVector2Array([Vector2(-16 * sx, -120), Vector2(-8 * sx, -126), Vector2(-38 * sx, -140)]), cuerno)
				draw_colored_polygon(PackedVector2Array([Vector2(-38 * sx, -140), Vector2(-30 * sx, -137), Vector2(-36 * sx, -162)]), cuerno)
			draw_rect(Rect2(-14, -100, 28, 6), Color(0.95, 0.9, 0.8))  # dientes
			draw_line(Vector2(36, -50), Vector2(80, 10), Color(0.35, 0.2, 0.1), 3.0)  # látigo
			for k in 4:
				draw_circle(Vector2(-30 + k * 20, -40), 4, Color(0.5, 0.5, 0.55))  # cadenas
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(-16, -120), Vector2(-8, -124), Vector2(-30, -150)]), cuerno)
			draw_colored_polygon(PackedVector2Array([Vector2(16, -120), Vector2(8, -124), Vector2(30, -150)]), cuerno)
			draw_line(Vector2(-10, -94), Vector2(10, -94), Color.BLACK, 2.0)
		draw_rect(Rect2(-12, -110, 7, 4), Color(1, 0.85, 0.1))
		draw_rect(Rect2(5, -110, 7, 4), Color(1, 0.85, 0.1))
		draw_line(Vector2(-34, -55), Vector2(-58, -10), c.darkened(0.2), 8.0)
		draw_line(Vector2(34, -55), Vector2(58, -10), c.darkened(0.2), 8.0)

	func _alma(c: Color, y: float) -> void:
		draw_set_transform(Vector2(0, y - 20))
		var cc := Color(c.r, c.g, c.b, 0.7)
		var pts := PackedVector2Array()
		for k in 13:
			var a := PI + k * PI / 12.0
			pts.append(Vector2(cos(a) * 40, sin(a) * 50 - 60))
		for k in 7:
			var x := 40 - k * (80.0 / 6.0)
			pts.append(Vector2(x, 10 + (8 if k % 2 == 0 else -4) + sin(Time.get_ticks_msec() / 200.0 + k) * 3))
		draw_colored_polygon(pts, cc)
		draw_circle(Vector2(-14, -70), 7, Color(0.05, 0.05, 0.1))
		draw_circle(Vector2(14, -70), 7, Color(0.05, 0.05, 0.1))
		draw_circle(Vector2(0, -45), 9, Color(0.05, 0.05, 0.1))

	func _lucifer(c: Color, y: float) -> void:
		draw_set_transform(Vector2(0, y), 0, Vector2(1.2, 1.2))
		draw_colored_polygon(PackedVector2Array([Vector2(-60, 5), Vector2(60, 5), Vector2(25, -100), Vector2(-25, -100)]), c)
		draw_colored_polygon(PackedVector2Array([Vector2(-25, -100), Vector2(25, -100), Vector2(45, -120), Vector2(-45, -120)]), Color(0.4, 0.0, 0.02))
		draw_circle(Vector2(0, -118), 20, Color(0.75, 0.6, 0.55).lerp(Color.WHITE, _destello))
		draw_colored_polygon(PackedVector2Array([Vector2(-12, -132), Vector2(-6, -136), Vector2(-20, -160)]), Color(0.2, 0.0, 0.0))
		draw_colored_polygon(PackedVector2Array([Vector2(12, -132), Vector2(6, -136), Vector2(20, -160)]), Color(0.2, 0.0, 0.0))
		draw_rect(Rect2(-10, -123, 6, 3), Color(1, 0.1, 0.05))
		draw_rect(Rect2(4, -123, 6, 3), Color(1, 0.1, 0.05))
		draw_line(Vector2(-6, -108), Vector2(6, -108), Color(0.3, 0.0, 0.0), 2.0)
		var fl := 6 + sin(Time.get_ticks_msec() / 90.0) * 3
		for x in [-55, 55]:
			draw_circle(Vector2(x, -40), fl + 4, Color(1, 0.4, 0.05, 0.6))
			draw_circle(Vector2(x, -42), fl, Color(1, 0.85, 0.3, 0.9))
