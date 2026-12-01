extends Node
## Controla el flujo del juego dentro de la pantalla del televisor:
## cambiar de escena (con fundido), entrar/salir de batallas, diálogos y finales.
##
## Importante: el juego corre dentro de un SubViewport (la pantalla de la TV),
## por eso NO usamos get_tree().change_scene_to_file(); eso cambiaría la TV entera.
## Usa siempre Juego.cambiar_escena("res://...").

var contenedor: Node      ## Donde vive la escena actual (dentro del SubViewport)
var hud: CanvasLayer
var dialogo: CanvasLayer
var fade: CanvasLayer

var escena_actual := ""
var bloqueado := false    ## true mientras hay diálogo/cinemática: el jugador no se mueve
var en_transicion := false
var en_cinematica := false  ## Ponlo en true durante escenas guionizadas largas


func jugador_puede_moverse() -> bool:
	return not (bloqueado or en_cinematica or en_transicion)

# Datos para volver del combate al mapa
var mapa_retorno := ""
var posicion_retorno = null   ## Vector2 o null
var enemigo_actual := ""      ## id en Datos.ENEMIGOS
var enemigo_nodo := ""        ## id único del enemigo del mapa (para no repetirlo)
var final_tipo := ""


func registrar(p_contenedor: Node, p_hud: CanvasLayer, p_dialogo: CanvasLayer, p_fade: CanvasLayer) -> void:
	contenedor = p_contenedor
	hud = p_hud
	dialogo = p_dialogo
	fade = p_fade


func nueva_partida() -> void:
	Estado.reiniciar()
	mapa_retorno = ""
	posicion_retorno = null
	bloqueado = false
	dialogo.cerrar()
	cambiar_escena(Datos.ESCENA_INTRO)


func cambiar_escena(ruta: String, con_fundido := true) -> void:
	if en_transicion:
		return
	en_transicion = true
	bloqueado = true
	if con_fundido:
		await fade.oscurecer()
	for hijo in contenedor.get_children():
		hijo.queue_free()
	await get_tree().process_frame
	var escena: Node = load(ruta).instantiate()
	escena_actual = ruta
	hud.visible = escena.get("muestra_hud") == true
	contenedor.add_child(escena)
	bloqueado = false
	en_transicion = false
	if con_fundido:
		await fade.aclarar()


# ---------- Batallas ----------

func iniciar_batalla(id_enemigo: String, id_nodo: String, posicion_jugador: Vector2) -> void:
	if en_transicion or bloqueado:
		return
	enemigo_actual = id_enemigo
	enemigo_nodo = id_nodo
	mapa_retorno = escena_actual
	posicion_retorno = posicion_jugador
	bloqueado = true
	Sonido.tocar("descubierto")
	await fade.destello(Color(0.7, 0, 0))
	bloqueado = false
	cambiar_escena(Datos.ESCENA_BATALLA)


## Llamado por la batalla al terminar. resultado: "victoria" | "revive"
func terminar_batalla(resultado: String) -> void:
	if resultado == "victoria":
		Estado.enemigos_derrotados.append(enemigo_nodo)
	else:
		posicion_retorno = null  # vuelve al inicio (punto de control) del nivel
	if revisar_final():
		return
	cambiar_escena(mapa_retorno)


# ---------- Finales ----------

## Si Alma = 0 o Sospecha = 100, va al final. Devuelve true si terminó el juego.
func revisar_final() -> bool:
	var tipo := Estado.final_pendiente()
	if tipo == "":
		return false
	ir_a_final(tipo)
	return true


func ir_a_final(tipo: String) -> void:
	final_tipo = tipo
	dialogo.cerrar()
	cambiar_escena(Datos.ESCENA_FINAL)


# ---------- Atajos de diálogo ----------

## await Juego.decir([["Fraile", "Hola"], ["Cantuña", "..."]])
func decir(lineas: Array) -> void:
	bloqueado = true
	await dialogo.mostrar(lineas)
	await _soltar()


## var i = await Juego.preguntar("Diablo", "¿Aceptas?", ["Sí", "No"])
func preguntar(quien: String, texto: String, opciones: Array) -> int:
	bloqueado = true
	var r: int = await dialogo.preguntar(quien, texto, opciones)
	await _soltar()
	return r


## Espera un par de cuadros para que la tecla que cerró el diálogo no active otra cosa.
func _soltar() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	bloqueado = false


## Seguro anti-pantalla-negra: si el fundido se queda oscuro sin motivo, lo aclara.
var _tiempo_negro := 0.0

func _process(delta: float) -> void:
	if fade == null:
		return
	var oscuro: bool = fade.rect.modulate.a > 0.9
	if oscuro and not en_transicion and not dialogo.visible and not en_cinematica:
		_tiempo_negro += delta
		if _tiempo_negro > 2.5:
			_tiempo_negro = 0.0
			fade.aclarar(0.3)
	else:
		_tiempo_negro = 0.0
