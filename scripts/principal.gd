extends Node3D
## Scène principale d'Odyssée des Cités : crée le monde, la partie (nouvelle ou sauvegardée),
## la lumière, la caméra, les outils et l'interface.

var monde: Monde
var jeu: Jeu
var rig: CameraRig
var outils: Outils
var interface: Interface
var soleil: DirectionalLight3D
var _capture := ""
var _temps := 0.0
var _chrono_sauvegarde := 0.0


func _ready() -> void:
	# Option « --capture=fichier.png » : prend des images puis quitte (vérification automatique)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			_capture = a.substr(10)
	_creer_environnement()
	monde = Monde.new()
	monde.name = "Monde"
	add_child(monde)
	jeu = Jeu.new()
	jeu.name = "Jeu"
	add_child(jeu)
	var chargee := false
	if _capture == "" and Jeu.sauvegarde_existe():
		chargee = jeu.charger(monde)
	if not chargee:
		monde.generer(2026)
		jeu.nouvelle_partie(monde, 2026)
	monde.planter_forets()
	rig = CameraRig.new()
	rig.name = "Camera"
	rig.monde = monde
	add_child(rig)
	var c: Vector2i = jeu.villages[0]["centre"]
	rig.cible = monde.centre_case(c.x, c.y)
	rig.distance = 70.0
	outils = Outils.new()
	outils.jeu = jeu
	outils.rig = rig
	add_child(outils)
	interface = Interface.new()
	interface.jeu = jeu
	interface.outils = outils
	add_child(interface)
	interface.construire()
	interface.nouvelle_partie_demandee.connect(nouvelle_partie)
	interface.montrer("Bienvenue ! Partie reprise." if chargee else "Bienvenue en l'an 1000. Relie tes villages et fais-les grandir.")
	if _capture != "":
		jeu.vitesse = 4


func nouvelle_partie() -> void:
	if Jeu.sauvegarde_existe():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Jeu.FICHIER))
	get_tree().reload_current_scene()


func _notification(what: int) -> void:
	# Sauvegarde quand on quitte ou que l'appli passe en arrière-plan (tablette)
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if jeu != null and _capture == "" and not jeu.villages.is_empty():
			jeu.sauvegarder()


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


func _process(delta: float) -> void:
	_temps += delta
	if rig != null:
		soleil.directional_shadow_max_distance = clampf(rig.distance * 2.2, 60.0, 450.0)
	if _capture == "":
		_chrono_sauvegarde += delta
		if _chrono_sauvegarde > 60.0:
			_chrono_sauvegarde = 0.0
			jeu.sauvegarder()
	else:
		_prendre_captures()


## Série d'images sous plusieurs angles (vérification automatique sur GitHub).
## Après la première image, on essaie aussi les outils pour vérifier qu'ils marchent.
var _vues := [[70.0, 0.75, 48.0], [30.0, 2.2, 35.0], [200.0, 4.0, 60.0], [45.0, 0.3, 40.0]]
var _vue := 0
var _attente := 4.0

func _prendre_captures() -> void:
	if _temps < _attente:
		return
	if _vue > 0:
		var image := get_viewport().get_texture().get_image()
		image.save_png(_capture.replace(".png", "-%d.png" % _vue))
	if _vue == 1:
		_essayer_outils()
	if _vue >= _vues.size():
		print("Captures enregistrées. Mois simulés : %d, habitants : %d, écus : %d" % [jeu.mois, jeu.population_totale(), int(jeu.argent)])
		_capture = ""
		get_tree().quit()
		return
	var v: Array = _vues[_vue]
	rig.distance = v[0]
	rig.lacet = v[1]
	rig.inclinaison = deg_to_rad(v[2])
	_vue += 1
	_attente = _temps + 4.0


func _essayer_outils() -> void:
	var c: Vector2i = jeu.villages[0]["centre"]
	print("Essai chemin : ", jeu.construire_chemin(Outils.trace_en_l(c + Vector2i(2, -6), c + Vector2i(8, -6)), 2))
	jeu.zoner(Outils.rectangle(c + Vector2i(3, -5), c + Vector2i(7, -4)), 1)
	print("Essai champ : ", jeu.construire("champ", c + Vector2i(-6, 6)))
	print("Essai terrain : ", jeu.terrasser(c + Vector2i(10, 10), 1))
	jeu.rafraichir_terrain()
	print("Essai ligne : ", jeu.creer_ligne(1, 0))
	interface._montrer_village(0)
