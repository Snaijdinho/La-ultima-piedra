extends CharacterBody2D
## Cantuña en el mapa: camina en 4 direcciones e interactúa con lo que tenga cerca.

const VELOCIDAD_MAX := 80.0
const ACELERACION := 900.0
const FRICCION := 1400.0
const FACTOR_SIGILO := 0.4  ## Con Shift camina despacio y sin hacer ruido
const RUIDO_MINIMO := 45.0  ## Velocidad desde la que hace ruido (lo oye el Escribano)

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var detector: Area2D = $Detector
@onready var camara: Camera2D = $Camera2D
@onready var luz: PointLight2D = $Luz

var mirando := Vector2.DOWN


func _ready() -> void:
	add_to_group("jugador")
	anim.play("quieto_abajo")


func _physics_process(delta: float) -> void:
	var direccion := Vector2.ZERO
	if Juego.jugador_puede_moverse():
		direccion = Input.get_vector("izquierda", "derecha", "arriba", "abajo")

	if direccion == Vector2.ZERO:
		velocity = velocity.move_toward(Vector2.ZERO, FRICCION * delta)
	else:
		mirando = direccion
		var maxima := VELOCIDAD_MAX * (FACTOR_SIGILO if Input.is_action_pressed("sigilo") else 1.0)
		velocity = velocity.move_toward(direccion * maxima, ACELERACION * delta)
	move_and_slide()
	_animar(direccion)


func _process(_delta: float) -> void:
	if Juego.jugador_puede_moverse() and Input.is_action_just_pressed("aceptar"):
		_interactuar()


func _animar(direccion: Vector2) -> void:
	var nombre := "abajo"
	if abs(mirando.x) > abs(mirando.y):
		nombre = "lado"
		anim.flip_h = mirando.x < 0
	elif mirando.y < 0:
		nombre = "arriba"
	anim.play(("quieto_" if direccion == Vector2.ZERO else "caminar_") + nombre)


## Busca el objeto interactuable más cercano dentro del detector.
func _interactuar() -> void:
	var mejor: Node = null
	var mejor_dist := INF
	for area in detector.get_overlapping_areas():
		if area.is_in_group("interactuable") and area.has_method("interactuar"):
			var d := global_position.distance_to(area.global_position)
			if d < mejor_dist:
				mejor_dist = d
				mejor = area
	if mejor:
		mejor.interactuar()


func haciendo_ruido() -> bool:
	return velocity.length() > RUIDO_MINIMO


func poner_limites_camara(r: Rect2) -> void:
	camara.limit_left = int(r.position.x)
	camara.limit_top = int(r.position.y)
	camara.limit_right = int(r.end.x)
	camara.limit_bottom = int(r.end.y)
	camara.reset_smoothing()
