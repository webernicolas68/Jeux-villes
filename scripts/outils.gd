class_name Outils
extends Node3D
## Outils du joueur, utilisables au doigt comme à la souris :
## tracer des chemins, zoner, bâtir, terrasser, démolir, créer des lignes, consulter.
## Avec un outil actif, 1 doigt sert à l'outil et 2 doigts déplacent toujours la vue.

signal info_case(p: Vector2i)          # le joueur a touché une case en mode « Regarder »
signal apercu(texte: String)           # coût affiché pendant un tracé
signal message(texte: String)

var jeu: Jeu
var rig: CameraRig
var outil := "regarder"                # regarder, chemin, zone, dezone, demolir, monter, baisser, aplanir, batir, ligne
var sorte_chemin := 1
var sorte_batiment := "champ"

var _appui := false
var _depart := Vector2i(-1, -1)
var _derniere := Vector2i(-1, -1)
var _pos_appui := Vector2.ZERO
var _deplace := false
var _deux_doigts := false
var _doigts := 0
var _premier_village := -1
var _terrain_sale := false
var _chrono_terrain := 0.0
var _apercu: MeshInstance3D
var _mat_apercu: StandardMaterial3D


func _ready() -> void:
	_apercu = MeshInstance3D.new()
	_apercu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat_apercu = StandardMaterial3D.new()
	_mat_apercu.vertex_color_use_as_albedo = true
	_mat_apercu.vertex_color_is_srgb = true
	_mat_apercu.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_apercu.albedo_color = Color(1, 1, 1, 0.55)
	_mat_apercu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_apercu.no_depth_test = true
	_apercu.material_override = _mat_apercu
	add_child(_apercu)


func choisir(p_outil: String) -> void:
	outil = p_outil
	_premier_village = -1
	_annuler()
	rig.un_doigt_libre = outil == "regarder"
	if outil == "ligne":
		message.emit("Touche le premier village de la ligne.")


# ---------------------------------------------------------------- entrées

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_doigts = maxi(0, _doigts + (1 if event.pressed else -1))
		if event.index > 0 or _doigts > 1:
			if event.pressed:
				_deux_doigts = true
				_annuler()
			return
		if event.pressed:
			_deux_doigts = false
			_debut(event.position)
		elif not _deux_doigts:
			_fin(event.position)
	elif event is InputEventScreenDrag:
		if event.index == 0 and not _deux_doigts and _doigts <= 1:
			_glisser(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_debut(event.position)
		else:
			_fin(event.position)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_glisser(event.position)


func _debut(pos: Vector2) -> void:
	_appui = true
	_deplace = false
	_pos_appui = pos
	_depart = case_sous(pos)
	_derniere = Vector2i(-1, -1)
	if outil in ["demolir", "monter", "baisser", "aplanir"]:
		_appliquer_sur(_depart)
	_mettre_a_jour_apercu(_depart)


func _glisser(pos: Vector2) -> void:
	if not _appui:
		return
	if pos.distance_to(_pos_appui) > 14.0:
		_deplace = true
	if outil == "regarder":
		return
	var c := case_sous(pos)
	if c == _derniere or c.x < 0:
		return
	if outil in ["demolir", "monter", "baisser", "aplanir"] or (outil == "batir" and sorte_batiment == "champ"):
		_appliquer_sur(c)
	_mettre_a_jour_apercu(c)


func _fin(pos: Vector2) -> void:
	if not _appui:
		return
	_appui = false
	var c := case_sous(pos)
	match outil:
		"regarder":
			if not _deplace and c.x >= 0:
				info_case.emit(c)
		"chemin":
			if _depart.x >= 0 and c.x >= 0:
				_dire(jeu.construire_chemin(trace_en_l(_depart, c), sorte_chemin))
		"zone", "dezone":
			if _depart.x >= 0 and c.x >= 0:
				jeu.zoner(rectangle(_depart, c), 1 if outil == "zone" else 0)
		"batir":
			if not _deplace and c.x >= 0:
				_appliquer_sur(c)
		"ligne":
			if not _deplace and c.x >= 0:
				_choisir_village(c)
	if _terrain_sale:
		jeu.rafraichir_terrain()
		_terrain_sale = false
	_annuler()


func _annuler() -> void:
	_appui = false
	_apercu.mesh = null
	apercu.emit("")


# ---------------------------------------------------------------- actions

func _appliquer_sur(c: Vector2i) -> void:
	if c.x < 0:
		return
	_derniere = c
	match outil:
		"demolir":
			_dire(jeu.demolir(c))
		"monter":
			_dire(jeu.terrasser(c, 1))
			_terrain_sale = true
		"baisser":
			_dire(jeu.terrasser(c, -1))
			_terrain_sale = true
		"aplanir":
			_dire(jeu.terrasser(c, 0))
			_terrain_sale = true
		"batir":
			_dire(jeu.construire(sorte_batiment, c))


func _choisir_village(c: Vector2i) -> void:
	var v := jeu.village_proche(c, 7.0)
	if v < 0:
		message.emit("Touche le centre d'un village.")
		return
	if _premier_village < 0:
		_premier_village = v
		message.emit("%s choisi. Touche maintenant le second village." % jeu.villages[v]["nom"])
	else:
		var a := _premier_village
		_premier_village = -1
		var err := jeu.creer_ligne(a, v)
		if err == "":
			message.emit("Nouvelle ligne %s ↔ %s : une charrette est en route." % [jeu.villages[a]["nom"], jeu.villages[v]["nom"]])
		else:
			message.emit(err)


func _dire(err: String) -> void:
	if err != "":
		message.emit(err)


func _process(delta: float) -> void:
	# Pendant qu'on terrasse au doigt, on redessine le sol de temps en temps
	if _terrain_sale and _appui:
		_chrono_terrain += delta
		if _chrono_terrain > 0.2:
			_chrono_terrain = 0.0
			jeu.rafraichir_terrain()


# ---------------------------------------------------------------- formes et aperçu

## Tracé en L entre deux cases (d'abord le long du plus grand écart)
static func trace_en_l(a: Vector2i, b: Vector2i) -> Array:
	var cases := []
	var p := a
	cases.append(p)
	var x_dabord := absi(b.x - a.x) >= absi(b.y - a.y)
	for etape in 2:
		var sur_x := x_dabord == (etape == 0)
		if sur_x:
			while p.x != b.x:
				p.x += signi(b.x - p.x)
				cases.append(p)
		else:
			while p.y != b.y:
				p.y += signi(b.y - p.y)
				cases.append(p)
	return cases


static func rectangle(a: Vector2i, b: Vector2i) -> Array:
	var cases := []
	for i in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for j in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			cases.append(Vector2i(i, j))
	return cases


func _mettre_a_jour_apercu(c: Vector2i) -> void:
	if c.x < 0 or _depart.x < 0:
		return
	var cases := []
	var couleurs := []
	match outil:
		"chemin":
			cases = trace_en_l(_depart, c)
			var r := jeu.prix_chemin(cases, sorte_chemin)
			for p in cases:
				couleurs.append(Color(0.3, 0.9, 0.35) if jeu.etat_case_chemin(p, sorte_chemin) >= 0.0 else Color(0.95, 0.25, 0.2))
			apercu.emit("%s : %d cases, %d écus%s" % [Jeu.CHEMINS[sorte_chemin]["nom"], cases.size(), int(r["prix"]), "" if r["ok"] else " (tracé bloqué)"])
		"zone", "dezone":
			cases = rectangle(_depart, c)
			for p in cases:
				couleurs.append(Color(0.4, 0.9, 0.4) if outil == "zone" else Color(0.9, 0.5, 0.3))
			apercu.emit("%d cases" % cases.size())
		"batir":
			cases = [c]
			couleurs.append(Color(0.3, 0.9, 0.35) if jeu.monde.constructible(c.x, c.y) else Color(0.95, 0.25, 0.2))
		_:
			cases = [c]
			couleurs.append(Color(1, 0.85, 0.3))
	var g := Geo.new()
	for k in cases.size():
		var p: Vector2i = cases[k]
		var centre := jeu.monde.centre_case(p.x, p.y)
		var d := Monde.T * 0.46
		var y := maxf(centre.y, 0.0) + 0.35
		g.quad(Vector3(centre.x - d, y, centre.z - d), Vector3(centre.x + d, y, centre.z - d),
			Vector3(centre.x + d, y, centre.z + d), Vector3(centre.x - d, y, centre.z + d), couleurs[k], Vector3.UP)
	_apercu.mesh = g.fabriquer() if not g.vide else null


# ---------------------------------------------------------------- case sous le doigt

## Lance un rayon depuis la caméra et cherche où il touche le sol
func case_sous(ecran: Vector2) -> Vector2i:
	var cam := rig.camera
	var o := cam.project_ray_origin(ecran)
	var d := cam.project_ray_normal(ecran)
	var t := 0.0
	var precedent := 0.0
	while t < 3000.0:
		var p := o + d * t
		var sol := maxf(jeu.monde.hauteur(p.x, p.z), 0.0)
		if p.y <= sol:
			# Affinage par dichotomie
			var a := precedent
			var b := t
			for k in 12:
				var m := (a + b) * 0.5
				var q := o + d * m
				if q.y <= maxf(jeu.monde.hauteur(q.x, q.z), 0.0):
					b = m
				else:
					a = m
			var touche := o + d * b
			var i := int(floor(touche.x / Monde.T + Monde.N * 0.5))
			var j := int(floor(touche.z / Monde.T + Monde.N * 0.5))
			if i < 0 or j < 0 or i >= Monde.N or j >= Monde.N:
				return Vector2i(-1, -1)
			return Vector2i(i, j)
		precedent = t
		t += maxf(1.0, (p.y - sol) * 0.5)
	return Vector2i(-1, -1)
