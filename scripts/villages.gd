class_name Villages
extends Node3D
## Création des villages de départ, des chemins et des charrettes.
## (Première version visuelle : la simulation économique viendra ensuite.)

const NOMS := ["Valbourg", "Roche-Aiguë", "Saint-Aubin", "Bellerive", "Hautcombe", "Morteau-la-Forêt", "Prémontval", "Clairefont"]

var monde: Monde
var alea := RandomNumberGenerator.new()
var routes := PackedByteArray()        # type de chemin par case (0 = aucun)
var liste: Array[Dictionary] = []      # villages : nom, centre, maisons…
var batiments: Array[Dictionary] = []  # bâtiments posés
var charrettes: Array[Node3D] = []
var _maillage_routes: MeshInstance3D


func creer(p_monde: Monde, graine: int) -> void:
	monde = p_monde
	alea.seed = graine + 99
	routes.resize(Monde.N * Monde.N)
	routes.fill(0)
	var sites := _choisir_sites(3)
	for k in sites.size():
		_fonder(k, sites[k], 3 - k)
	# Chemins de terre entre les villages
	for k in range(1, sites.size()):
		var chemin := _tracer_chemin(sites[k - 1], sites[k])
		for p in chemin:
			_poser_route(p.x, p.y, 1)
		liste[k]["chemin_vers_precedent"] = chemin
	monde.reconstruire_sol()
	_construire_routes()
	_afficher_batiments()


# ---------------------------------------------------------------- choix des sites

func _choisir_sites(nb: int) -> Array[Vector2i]:
	var candidats: Array[Vector2i] = []
	for essai in 1500:
		var i := alea.randi_range(12, Monde.N - 13)
		var j := alea.randi_range(12, Monde.N - 13)
		var ok := true
		for di in range(-3, 4):
			for dj in range(-3, 4):
				var h := monde.case_min(i + di, j + dj)
				if h < 0.6 or h > 9.0 or monde.pente(i + di, j + dj) > 1.4:
					ok = false
		if ok:
			candidats.append(Vector2i(i, j))
	var choisis: Array[Vector2i] = []
	if candidats.is_empty():
		candidats.append(Vector2i(Monde.N / 2, Monde.N / 2))
	choisis.append(candidats[alea.randi() % candidats.size()])
	while choisis.size() < nb:
		var meilleur := candidats[0]
		var meilleure_d := -1.0
		for c in candidats:
			var dmin := 1e9
			for s in choisis:
				dmin = minf(dmin, Vector2(c).distance_to(Vector2(s)))
			# On veut des villages éloignés, mais pas aux deux bouts du monde
			var score := minf(dmin, 34.0) - (0.0 if dmin < 48.0 else (dmin - 48.0))
			if score > meilleure_d:
				meilleure_d = score
				meilleur = c
		choisis.append(meilleur)
	return choisis


# ---------------------------------------------------------------- fondation

func _fonder(index: int, c: Vector2i, taille: int) -> void:
	var v := {
		"nom": NOMS[(index + alea.randi() % 3) % NOMS.size()] if index > 0 else NOMS[0],
		"centre": c,
		"habitants": 0,
	}
	# Évite deux fois le même nom
	for autre in liste:
		if autre["nom"] == v["nom"]:
			v["nom"] = NOMS[(NOMS.find(v["nom"]) + 3) % NOMS.size()]
	liste.append(v)
	# Rues en croix, plus longues pour un grand village
	var longueur := 3 + taille * 2
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var l: int = longueur - alea.randi_range(0, 2)
		for k in range(0, l + 1):
			var p: Vector2i = c + d * k
			if monde.case_min(p.x, p.y) > 0.4 and monde.pente(p.x, p.y) < 2.2:
				_poser_route(p.x, p.y, 1)
			else:
				break
	# Une ruelle parallèle pour le grand village
	if taille >= 3:
		for k in range(-3, 4):
			_poser_route(c.x + k, c.y + 3, 1)
	# Église au centre, puits et marché autour
	_poser_batiment("eglise", c + Vector2i(1, 1), taille, 0, index)
	_poser_batiment("puits", c + Vector2i(-1, -1), 0, 0, index)
	if taille >= 2:
		_poser_batiment("marche", c + Vector2i(-1, 1), taille, 0, index)
	# Maisons le long des rues : plus riches près du centre
	var cases := []
	for i in range(c.x - 9, c.x + 10):
		for j in range(c.y - 9, c.y + 10):
			if routes[i * Monde.N + j] != 0:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var p: Vector2i = Vector2i(i, j) + d
					if not cases.has(p):
						cases.append(p)
	cases.shuffle()
	var nb_max := 8 + taille * 7
	var posees := 0
	for p in cases:
		if posees >= nb_max:
			break
		if not monde.constructible(p.x, p.y):
			continue
		var dist := Vector2(p).distance_to(Vector2(c))
		var niveau := clampi(int(round(taille + 1.6 - dist * 0.45 + alea.randf_range(-0.8, 0.8))), 1, 5)
		_poser_batiment("maison", p, niveau, alea.randi() % 4, index)
		posees += 1
	# Champs autour du village
	var champs := 0
	for essai in 200:
		if champs >= 4 + taille * 2:
			break
		var p := c + Vector2i(alea.randi_range(-9, 9), alea.randi_range(-9, 9))
		if Vector2(p).distance_to(Vector2(c)) < 5.0 or not monde.constructible(p.x, p.y):
			continue
		_poser_batiment("champ", p, 0, alea.randi() % 4, index)
		champs += 1
		if champs == 2:
			# Un moulin à côté des premiers champs
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				if monde.constructible(p.x + d.x, p.y + d.y):
					_poser_batiment("moulin", p + d, 0, 0, index)
					break
	# Un bûcheron à l'écart
	for essai in 100:
		var p := c + Vector2i(alea.randi_range(-8, 8), alea.randi_range(-8, 8))
		if Vector2(p).distance_to(Vector2(c)) > 5.0 and monde.constructible(p.x, p.y):
			_poser_batiment("bucheron", p, 0, 0, index)
			break


func _poser_route(i: int, j: int, sorte: int) -> void:
	if i < 1 or j < 1 or i >= Monde.N - 1 or j >= Monde.N - 1:
		return
	routes[i * Monde.N + j] = sorte
	monde.occupation[i * Monde.N + j] = 1


func _poser_batiment(sorte: String, p: Vector2i, niveau: int, variante: int, village: int) -> void:
	if not monde.constructible(p.x, p.y):
		return
	monde.aplanir(p.x, p.y)
	monde.occupation[p.x * Monde.N + p.y] = 2
	# Orientation : la façade regarde la route voisine
	var angle := alea.randi_range(0, 3) * PI * 0.5
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		var q: Vector2i = p + d
		if routes[q.x * Monde.N + q.y] != 0:
			angle = atan2(float(d.x), float(d.y))
			break
	batiments.append({"sorte": sorte, "case": p, "niveau": niveau, "variante": variante, "angle": angle, "village": village, "taille": niveau})


# ---------------------------------------------------------------- chemins entre villages

func _tracer_chemin(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var grille := AStarGrid2D.new()
	grille.region = Rect2i(0, 0, Monde.N, Monde.N)
	grille.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grille.update()
	for i in Monde.N:
		for j in Monde.N:
			var h := monde.case_min(i, j)
			var poids := 1.0 + monde.pente(i, j) * 2.5
			if h < 0.3:
				poids += 12.0                  # traverser l'eau coûte cher (pont)
			if monde.occupation[i * Monde.N + j] == 2 or i < 2 or j < 2 or i > Monde.N - 3 or j > Monde.N - 3:
				grille.set_point_solid(Vector2i(i, j))
			elif routes[i * Monde.N + j] != 0:
				poids = 0.5                    # réutiliser une route existante
			grille.set_point_weight_scale(Vector2i(i, j), poids)
	return grille.get_id_path(a, b)


# ---------------------------------------------------------------- dessin des chemins

func _hauteur_route(x: float, z: float) -> float:
	return maxf(monde.hauteur(x, z) + 0.09, 0.32)


func _construire_routes() -> void:
	var g := Geo.new()
	var demi := 1.15
	var n := Monde.N
	for i in n:
		for j in n:
			var s := routes[i * n + j]
			if s == 0:
				continue
			var c := monde.centre_case(i, j)
			var sur_eau := monde.case_min(i, j) < 0.3
			var col := Color(0.66, 0.53, 0.36) if not sur_eau else Color(0.55, 0.38, 0.22)
			col = col.darkened(alea.randf_range(0.0, 0.05))
			_rect_route(g, c.x - demi, c.z - demi, c.x + demi, c.z + demi, col)
			# Bras vers les cases voisines reliées
			if i + 1 < n and routes[(i + 1) * n + j] != 0:
				_rect_route(g, c.x + demi, c.z - demi, c.x + Monde.T * 0.5, c.z + demi, col)
			if i > 0 and routes[(i - 1) * n + j] != 0:
				_rect_route(g, c.x - Monde.T * 0.5, c.z - demi, c.x - demi, c.z + demi, col)
			if j + 1 < n and routes[i * n + j + 1] != 0:
				_rect_route(g, c.x - demi, c.z + demi, c.x + demi, c.z + Monde.T * 0.5, col)
			if j > 0 and routes[i * n + j - 1] != 0:
				_rect_route(g, c.x - demi, c.z - Monde.T * 0.5, c.x + demi, c.z - demi, col)
			if sur_eau:
				# Piles du pont
				g.boite(Vector3(c.x - demi, -2.0, c.z), Vector3(0.3, 2.3, 0.3), Color(0.45, 0.3, 0.2))
				g.boite(Vector3(c.x + demi, -2.0, c.z), Vector3(0.3, 2.3, 0.3), Color(0.45, 0.3, 0.2))
	if _maillage_routes == null:
		_maillage_routes = MeshInstance3D.new()
		_maillage_routes.name = "Chemins"
		_maillage_routes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_maillage_routes)
	_maillage_routes.mesh = g.fabriquer()


## Rectangle de chemin découpé en 2 × 2 pour suivre le relief
func _rect_route(g: Geo, x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
	for a in 2:
		for b in 2:
			var xa := lerpf(x0, x1, a * 0.5)
			var xb := lerpf(x0, x1, (a + 1) * 0.5)
			var za := lerpf(z0, z1, b * 0.5)
			var zb := lerpf(z0, z1, (b + 1) * 0.5)
			g.quad(Vector3(xa, _hauteur_route(xa, za), za), Vector3(xb, _hauteur_route(xb, za), za),
				Vector3(xb, _hauteur_route(xb, zb), zb), Vector3(xa, _hauteur_route(xa, zb), zb), col, Vector3.UP)


# ---------------------------------------------------------------- affichage

## Fichier .glb à utiliser pour un bâtiment (pack Quaternius Ultimate Fantasy RTS, CC0).
## Maisons : niveaux 1 à 3 = « premier âge », niveaux 4 et 5 = « second âge ».
func _modele_de(b: Dictionary) -> String:
	var r := Ressources.BATIMENTS
	var v: int = b["variante"] % 3 + 1
	match b["sorte"]:
		"maison":
			var niv: int = b["niveau"]
			if niv <= 3:
				return r + "houses-firstage-%d-level%d.glb" % [v, niv]
			return r + "houses-secondage-%d-level%d.glb" % [v, 1 if niv == 4 else 3]
		"eglise": return r + "temple-firstage-level%d.glb" % clampi(b.get("taille", 2), 1, 3)
		"marche": return r + "market-firstage-level%d.glb" % clampi(b.get("taille", 2), 1, 3)
		"champ": return r + "farm-firstage-level%d-wheat.glb" % (b["variante"] % 3 + 1)
		"bucheron": return r + "storage-firstage-level1.glb"
		"moulin": return r + "windmill-firstage.glb"
		"centre": return r + "towncenter-firstage-level%d.glb" % clampi(b.get("taille", 2), 1, 3)
	return ""


var _terre: ArrayMesh

func _terre_labouree() -> ArrayMesh:
	if _terre == null:
		var g := Geo.new()
		g.boite(Vector3(0, -0.5, 0), Vector3(3.9, 0.56, 3.9), Color(0.47, 0.35, 0.23))
		for k in 6:
			g.boite(Vector3(-1.6 + k * 0.64, 0.0, 0), Vector3(0.3, 0.08, 3.6), Color(0.56, 0.42, 0.27))
		_terre = g.fabriquer()
	return _terre


## Emprise au sol (en mètres) de chaque sorte de bâtiment
func _emprise_de(sorte: String) -> float:
	match sorte:
		"maison": return 3.3
		"eglise": return 3.8
		"marche": return 3.9
		"champ": return 3.9
		"centre": return 3.9
		"moulin": return 3.0
	return 3.4


func _afficher_batiments() -> void:
	for b in batiments:
		var chemin := _modele_de(b)
		var n: Node3D
		if chemin != "":
			n = Ressources.creer(chemin, _emprise_de(b["sorte"]))
		else:
			n = MeshInstance3D.new()
			(n as MeshInstance3D).mesh = Modeles.puits()
		var p: Vector2i = b["case"]
		n.position = monde.centre_case(p.x, p.y)
		n.rotation.y = b["angle"]
		add_child(n)
		if b["sorte"] == "champ":
			# Terre labourée sous les rangs de blé
			var sol := MeshInstance3D.new()
			sol.mesh = _terre_labouree()
			n.add_child(sol)
		if b["sorte"] == "maison":
			liste[b["village"]]["habitants"] += [0, 4, 8, 14, 22, 32][b["niveau"]]
	# Nom et population au-dessus de chaque village
	for v in liste:
		var c: Vector2i = v["centre"]
		var etiquette := Label3D.new()
		etiquette.text = "%s\n%d habitants" % [v["nom"], v["habitants"]]
		etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etiquette.no_depth_test = true
		etiquette.fixed_size = true
		etiquette.pixel_size = 0.0011
		etiquette.font_size = 30
		etiquette.outline_size = 10
		etiquette.modulate = Color(1, 0.97, 0.88)
		etiquette.outline_modulate = Color(0.2, 0.14, 0.08, 0.85)
		etiquette.position = monde.centre_case(c.x, c.y) + Vector3(0, 14, 0)
		add_child(etiquette)


## Fait circuler une charrette sur chaque chemin entre deux villages
func lancer_charrettes() -> void:
	for k in range(1, liste.size()):
		var chemin: Array = liste[k].get("chemin_vers_precedent", [])
		if chemin.size() < 2:
			continue
		var points: Array[Vector3] = []
		for p in chemin:
			var c := monde.centre_case(p.x, p.y)
			c.y = _hauteur_route(c.x, c.z)
			points.append(c)
		for n in 2:
			var ch := Charrette.new()
			ch.points = points
			ch.avance = n * points.size() * 0.5
			ch.sens = 1 if n == 0 else -1
			add_child(ch)
			charrettes.append(ch)
