class_name CameraRig
extends Node3D
## Caméra en vue de 3/4, pensée pour la tablette :
## - 1 doigt : se déplacer
## - 2 doigts : pincer pour zoomer, tourner pour pivoter, glisser vers le haut/bas pour incliner
## Sur PC : clic gauche glissé (ou clic molette) = déplacer, clic droit glissé = tourner/incliner, molette = zoom,
## touches ZQSD / flèches = déplacer, A/E = tourner, R/F = incliner.

var monde: Monde
var cible := Vector3.ZERO
var lacet := 0.75                      # rotation autour de la verticale
var inclinaison := deg_to_rad(48.0)    # angle au-dessus de l'horizon
var distance := 150.0
const DIST_MIN := 14.0
const DIST_MAX := 420.0
const INCL_MIN := 0.32
const INCL_MAX := 1.45

var camera: Camera3D
## Faux quand un outil est actif : 1 doigt (ou le clic gauche) sert alors à l'outil
var un_doigt_libre := true
var _doigts := {}                      # index -> position à l'écran
var _ecart_prec := 0.0
var _angle_prec := 0.0
var _milieu_prec := Vector2.ZERO
var _lisse := {}


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.5
	camera.far = 2500.0
	add_child(camera)
	camera.make_current()
	_lisse = {"cible": cible, "lacet": lacet, "incl": inclinaison, "dist": distance}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_doigts[event.index] = event.position
		else:
			_doigts.erase(event.index)
		_memoriser_geste()
	elif event is InputEventScreenDrag:
		_doigts[event.index] = event.position
		if _doigts.size() == 1:
			if un_doigt_libre:
				deplacer(event.relative)
		elif _doigts.size() >= 2:
			_geste_deux_doigts()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.9, DIST_MIN, DIST_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance * 1.1, DIST_MIN, DIST_MAX)
	elif event is InputEventMouseMotion:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT and un_doigt_libre) or event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			deplacer(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			lacet -= event.relative.x * 0.006
			inclinaison = clampf(inclinaison + event.relative.y * 0.004, INCL_MIN, INCL_MAX)
	elif event is InputEventMagnifyGesture:
		distance = clampf(distance / event.factor, DIST_MIN, DIST_MAX)


func _memoriser_geste() -> void:
	if _doigts.size() >= 2:
		var p: Array = _doigts.values()
		_ecart_prec = (p[0] as Vector2).distance_to(p[1])
		_angle_prec = ((p[1] as Vector2) - p[0]).angle()
		_milieu_prec = ((p[0] as Vector2) + p[1]) * 0.5


func _geste_deux_doigts() -> void:
	var p: Array = _doigts.values()
	var a: Vector2 = p[0]
	var b: Vector2 = p[1]
	var ecart := a.distance_to(b)
	var angle := (b - a).angle()
	var milieu := (a + b) * 0.5
	if _ecart_prec > 10.0 and ecart > 10.0:
		distance = clampf(distance * _ecart_prec / ecart, DIST_MIN, DIST_MAX)
	lacet += angle_difference(_angle_prec, angle)
	var dm := milieu - _milieu_prec
	inclinaison = clampf(inclinaison + dm.y * 0.0045, INCL_MIN, INCL_MAX)
	deplacer(Vector2(dm.x, 0.0))
	_ecart_prec = ecart
	_angle_prec = angle
	_milieu_prec = milieu


## Déplace la vue comme si on faisait glisser le sol sous le doigt
func deplacer(rel: Vector2) -> void:
	var h := get_viewport().get_visible_rect().size.y
	var echelle := distance * 2.0 * tan(deg_to_rad(camera.fov * 0.5)) / maxf(h, 1.0)
	var droite := Vector3(cos(lacet), 0, -sin(lacet))
	var avant := Vector3(-sin(lacet), 0, -cos(lacet))
	cible -= droite * rel.x * echelle
	cible += avant * rel.y * echelle / maxf(sin(inclinaison), 0.35)
	_borner()


func _borner() -> void:
	var lim := Monde.N * Monde.T * 0.5
	cible.x = clampf(cible.x, -lim, lim)
	cible.z = clampf(cible.z, -lim, lim)


func _process(delta: float) -> void:
	# Clavier (PC)
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP):
		v.y += 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y -= 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		v.x += 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x -= 1
	if v != Vector2.ZERO:
		deplacer(v * 600.0 * delta)
	if Input.is_key_pressed(KEY_E):
		lacet += delta * 1.2
	if Input.is_key_pressed(KEY_R):
		inclinaison = clampf(inclinaison + delta, INCL_MIN, INCL_MAX)
	if Input.is_key_pressed(KEY_F):
		inclinaison = clampf(inclinaison - delta, INCL_MIN, INCL_MAX)
	if monde != null:
		cible.y = lerpf(cible.y, maxf(monde.hauteur(cible.x, cible.z), 0.0), minf(1.0, delta * 4.0))
	# Mouvement adouci
	var k := minf(1.0, delta * 10.0)
	_lisse["cible"] = (_lisse["cible"] as Vector3).lerp(cible, k)
	_lisse["lacet"] = lerp_angle(_lisse["lacet"], lacet, k)
	_lisse["incl"] = lerpf(_lisse["incl"], inclinaison, k)
	_lisse["dist"] = lerpf(_lisse["dist"], distance, k)
	var c: Vector3 = _lisse["cible"]
	var la: float = _lisse["lacet"]
	var inc: float = _lisse["incl"]
	var d: float = _lisse["dist"]
	camera.global_position = c + Vector3(sin(la) * cos(inc), sin(inc), cos(la) * cos(inc)) * d
	camera.look_at(c, Vector3.UP)
