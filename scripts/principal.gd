extends Node3D
## Scène principale d'Odyssée des Cités : crée le monde, la lumière, la caméra et l'interface.

var monde: Monde
var villages: Villages
var rig: CameraRig
var soleil: DirectionalLight3D
var info_fps: Label
var _capture := ""
var _temps := 0.0


func _ready() -> void:
	# Option « --capture=fichier.png » : prend une image de l'écran puis quitte (vérification automatique)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			_capture = a.substr(10)
	_creer_environnement()
	monde = Monde.new()
	monde.name = "Monde"
	add_child(monde)
	monde.generer(2026)
	villages = Villages.new()
	villages.name = "Villages"
	add_child(villages)
	villages.creer(monde, 2026)
	monde.planter_forets()
	villages.lancer_charrettes()
	rig = CameraRig.new()
	rig.name = "Camera"
	rig.monde = monde
	add_child(rig)
	# On commence au-dessus du premier village
	var c: Vector2i = villages.liste[0]["centre"]
	rig.cible = monde.centre_case(c.x, c.y)
	rig.distance = 70.0
	_creer_interface()


func _creer_environnement() -> void:
	var env := Environment.new()
	var ciel := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.35, 0.58, 0.85)
	mat.sky_horizon_color = Color(0.78, 0.86, 0.93)
	mat.ground_horizon_color = Color(0.78, 0.86, 0.93)
	mat.ground_bottom_color = Color(0.3, 0.42, 0.5)
	mat.sun_angle_max = 20.0
	ciel.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.84, 0.92)
	env.fog_density = 0.00035
	env.fog_sky_affect = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	soleil = DirectionalLight3D.new()
	soleil.name = "Soleil"
	soleil.rotation_degrees = Vector3(-48, -35, 0)
	soleil.light_energy = 1.0
	soleil.light_color = Color(1.0, 0.96, 0.88)
	soleil.shadow_enabled = true
	soleil.shadow_bias = 0.06
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	soleil.directional_shadow_max_distance = 200.0
	add_child(soleil)


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	# Bandeau du haut
	var haut := PanelContainer.new()
	haut.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.12, 0.09, 0.82)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	haut.add_theme_stylebox_override("panel", style)
	calque.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 28)
	haut.add_child(ligne)
	var titre := Label.new()
	titre.text = "Odyssée des Cités"
	titre.add_theme_font_size_override("font_size", 26)
	titre.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	ligne.add_child(titre)
	var epoque := Label.new()
	epoque.text = "Moyen Âge  ·  An 1000"
	epoque.add_theme_font_size_override("font_size", 22)
	ligne.add_child(epoque)
	var total := 0
	for v in villages.liste:
		total += v["habitants"]
	var pop := Label.new()
	pop.text = "%d habitants  ·  %d villages" % [total, villages.liste.size()]
	pop.add_theme_font_size_override("font_size", 22)
	ligne.add_child(pop)
	info_fps = Label.new()
	info_fps.add_theme_font_size_override("font_size", 18)
	info_fps.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	ligne.add_child(info_fps)
	# Aide en bas
	var aide := Label.new()
	aide.text = "1 doigt : se déplacer   ·   2 doigts : zoomer, tourner, incliner"
	aide.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aide.position.y -= 50
	aide.add_theme_font_size_override("font_size", 20)
	aide.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	aide.add_theme_constant_override("outline_size", 8)
	aide.grow_horizontal = Control.GROW_DIRECTION_BOTH
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	calque.add_child(aide)


func _process(delta: float) -> void:
	_temps += delta
	info_fps.text = "%d img/s" % Engine.get_frames_per_second()
	# Les ombres suivent le zoom : nettes de près, larges de loin
	if rig != null:
		soleil.directional_shadow_max_distance = clampf(rig.distance * 2.2, 60.0, 450.0)
	if _capture != "":
		_prendre_captures()


## Prend une série d'images sous plusieurs angles (vérification automatique sur GitHub)
var _vues := [[70.0, 0.75, 48.0], [30.0, 2.2, 35.0], [200.0, 4.0, 60.0], [14.0, 0.3, 22.0]]
var _vue := 0
var _attente := 4.0

func _prendre_captures() -> void:
	if _temps < _attente:
		return
	if _vue > 0:
		var image := get_viewport().get_texture().get_image()
		image.save_png(_capture.replace(".png", "-%d.png" % _vue))
	if _vue >= _vues.size():
		print("Captures enregistrées")
		_capture = ""
		get_tree().quit()
		return
	var v: Array = _vues[_vue]
	rig.distance = v[0]
	rig.lacet = v[1]
	rig.inclinaison = deg_to_rad(v[2])
	_vue += 1
	_attente = _temps + 2.5
