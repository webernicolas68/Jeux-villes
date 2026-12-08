class_name Jeu
extends Node3D
## Cœur de la partie : l'état du monde (argent, date, villages, bâtiments, chemins,
## lignes de charrettes) et la simulation mois après mois.
##
## Les mécaniques sont liées entre elles :
## - les champs, bûcherons, carrières et bergeries produisent pour leur village ;
## - les habitants consomment ces marchandises selon le niveau de leur maison ;
## - une maison bien servie monte de niveau (jusqu'à 5), une maison en manque redescend ;
## - un village bien nourri grandit tout seul (nouvelles maisons, nouvelles rues) ;
## - les charrettes apportent ce qui manque d'un village à l'autre et rapportent de l'argent.

signal change                          # l'état a changé (pour rafraîchir l'interface)
signal message(texte: String)          # petit message à afficher

const MARCHANDISES := ["cereales", "bois", "pierre", "laine"]
const NOMS_MARCHANDISES := {"cereales": "Céréales", "bois": "Bois", "pierre": "Pierre", "laine": "Laine"}
const COULEURS := {"cereales": Color(0.9, 0.78, 0.35), "bois": Color(0.55, 0.38, 0.22), "pierre": Color(0.72, 0.72, 0.7), "laine": Color(0.95, 0.95, 0.92)}
## Consommation par habitant et par mois, et niveau de maison à partir duquel on en a besoin
const BESOINS := {"cereales": [0.2, 1], "bois": [0.08, 2], "laine": [0.06, 3], "pierre": [0.05, 4]}
const CAPACITE := [0, 4, 8, 14, 22, 32]          # habitants par niveau de maison
const NOMS_NIVEAUX := ["", "Cabane", "Chaumière", "Maison", "Maison bourgeoise", "Demeure"]

## Bâtiments que le joueur peut construire : coût, production (marchandise, quantité/mois)
const BATIMENTS := {
	"champ": {"nom": "Champ de blé", "cout": 60, "produit": "cereales", "qte": 6.0},
	"bucheron": {"nom": "Bûcheron", "cout": 150, "produit": "bois", "qte": 6.0},
	"carriere": {"nom": "Carrière", "cout": 220, "produit": "pierre", "qte": 4.0},
	"bergerie": {"nom": "Bergerie", "cout": 160, "produit": "laine", "qte": 4.0},
	"moulin": {"nom": "Moulin", "cout": 300, "produit": "", "qte": 0.0},
	"marche": {"nom": "Marché", "cout": 400, "produit": "", "qte": 0.0},
	"eglise": {"nom": "Temple", "cout": 700, "produit": "", "qte": 0.0},
}
## Chemins : nom, coût par case, vitesse des charrettes, entretien mensuel par case
const CHEMINS := [
	{},
	{"nom": "Chemin de terre", "cout": 8, "vitesse": 3.0, "entretien": 0.03, "couleur": Color(0.6, 0.48, 0.33)},
	{"nom": "Chemin empierré", "cout": 25, "vitesse": 4.2, "entretien": 0.07, "couleur": Color(0.66, 0.62, 0.55)},
	{"nom": "Voie pavée", "cout": 60, "vitesse": 5.6, "entretien": 0.12, "couleur": Color(0.55, 0.55, 0.57)},
]
const IMPOT := 0.25                    # écus par habitant et par mois
const COUT_CHARRETTE := 250
const ENTRETIEN_CHARRETTE := 6.0
const DUREE_MOIS := 6.0                # secondes de jeu par mois à vitesse 1
const NOMS_VILLAGES := ["Valbourg", "Roche-Aiguë", "Saint-Aubin", "Bellerive", "Hautcombe", "Prémontval", "Clairefont", "Morteau"]
const MOIS := ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]

var monde: Monde
var alea := RandomNumberGenerator.new()
var graine := 2026
var argent := 3000.0
var mois := 0                          # mois écoulés depuis janvier de l'an 1000
var vitesse := 1                       # 0 = pause, 1, 2, 4
var _chrono := 0.0
var routes := PackedByteArray()
var zones := PackedByteArray()
var villages: Array[Dictionary] = []
var batiments := {}                    # id -> données du bâtiment
var par_case := {}                     # Vector2i -> id du bâtiment
var lignes: Array[Dictionary] = []
var _prochain_id := 1
var bilan := {"recettes": 0.0, "depenses": 0.0}   # du mois en cours
var bilan_prec := {"recettes": 0.0, "depenses": 0.0}

var _maillage_routes: MeshInstance3D
var _maillage_zones: MeshInstance3D
var _terre: ArrayMesh
var _routes_a_refaire := false
var _sol_a_refaire := false


# ================================================================ création

func nouvelle_partie(p_monde: Monde, p_graine: int) -> void:
	monde = p_monde
	graine = p_graine
	alea.seed = graine + 99
	_preparer_grilles()
	var sites := _choisir_sites(3)
	for k in sites.size():
		_fonder(k, sites[k], 3 - k)
	# Un chemin de terre relie déjà les deux premiers villages
	var chemin := _tracer_chemin_terrain(sites[0], sites[1])
	for p in chemin:
		_poser_route(p.x, p.y, 1)
	monde.reconstruire_sol()
	_finir_creation()
	creer_ligne(0, 1, true)


func _preparer_grilles() -> void:
	routes.resize(Monde.N * Monde.N)
	routes.fill(0)
	zones.resize(Monde.N * Monde.N)
	zones.fill(0)


func _finir_creation() -> void:
	_construire_routes()
	_construire_zones()
	for id in batiments:
		_afficher(batiments[id])
	for v in villages:
		_creer_etiquette(v)
	_recalculer_population()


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
	if candidats.is_empty():
		candidats.append(Vector2i(Monde.N / 2, Monde.N / 2))
	var choisis: Array[Vector2i] = [candidats[alea.randi() % candidats.size()]]
	while choisis.size() < nb:
		var meilleur := candidats[0]
		var meilleur_score := -1e9
		for c in candidats:
			var dmin := 1e9
			for s in choisis:
				dmin = minf(dmin, Vector2(c).distance_to(Vector2(s)))
			var score := minf(dmin, 32.0) - maxf(0.0, dmin - 45.0)
			if score > meilleur_score:
				meilleur_score = score
				meilleur = c
		choisis.append(meilleur)
	return choisis


func _fonder(index: int, c: Vector2i, taille: int) -> void:
	var v := {
		"nom": NOMS_VILLAGES[index], "centre": c, "habitants": 0,
		"stock": {"cereales": 20.0 + taille * 10, "bois": 5.0 * taille, "pierre": 0.0, "laine": 0.0},
		"prod": {}, "conso": {}, "ratio": {}, "foire": 0, "etiquette": null,
	}
	villages.append(v)
	var longueur := 3 + taille * 2
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var l: int = longueur - alea.randi_range(0, 2)
		for k in range(0, l + 1):
			var p: Vector2i = c + d * k
			if monde.case_min(p.x, p.y) > 0.4 and monde.pente(p.x, p.y) < 2.2:
				_poser_route(p.x, p.y, 1)
			else:
				break
	_ajouter("eglise", c + Vector2i(1, 1), taille, index, false)
	_ajouter("puits", c + Vector2i(-1, -1), 0, index, false)
	if taille >= 2:
		_ajouter("marche", c + Vector2i(-1, 1), taille, index, false)
	# Maisons le long des rues
	var cases := _cases_le_long_des_routes(c, 8)
	cases.shuffle()
	var posees := 0
	for p in cases:
		if posees >= 5 + taille * 5:
			break
		if monde.constructible(p.x, p.y):
			var dist := Vector2(p).distance_to(Vector2(c))
			var niv := clampi(int(round(taille - dist * 0.35 + alea.randf_range(-0.6, 0.6))), 1, 3)
			_ajouter("maison", p, niv, index, false)
			posees += 1
	# Champs, bûcheron et une production propre à chaque village
	var a_poser := ["champ", "champ", "champ", "bucheron"]
	if index == 1:
		a_poser.append("carriere")
	if index == 2:
		a_poser.append("bergerie")
	for sorte in a_poser:
		for essai in 80:
			var p := c + Vector2i(alea.randi_range(-8, 8), alea.randi_range(-8, 8))
			if Vector2(p).distance_to(Vector2(c)) > 4.0 and monde.constructible(p.x, p.y):
				_ajouter(sorte, p, 1, index, false)
				break
	# Les maisons ont déjà quelques habitants
	for id in batiments:
		var b: Dictionary = batiments[id]
		if b["sorte"] == "maison" and b["village"] == index:
			b["pop"] = int(CAPACITE[b["niveau"]] * 0.7)


func _cases_le_long_des_routes(c: Vector2i, rayon: int) -> Array:
	var cases := []
	for i in range(c.x - rayon, c.x + rayon + 1):
		for j in range(c.y - rayon, c.y + rayon + 1):
			if i < 1 or j < 1 or i >= Monde.N - 1 or j >= Monde.N - 1:
				continue
			if routes[i * Monde.N + j] != 0:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var p: Vector2i = Vector2i(i, j) + d
					if not cases.has(p) and routes[p.x * Monde.N + p.y] == 0:
						cases.append(p)
	return cases


# ================================================================ bâtiments

## Ajoute un bâtiment (sans payer). Renvoie son id, ou 0 si impossible.
func _ajouter(sorte: String, p: Vector2i, niveau: int, village: int, afficher := true) -> int:
	if not monde.constructible(p.x, p.y):
		return 0
	if monde.aplanir(p.x, p.y):
		_sol_a_refaire = true
	monde.occupation[p.x * Monde.N + p.y] = 2
	zones[p.x * Monde.N + p.y] = 0
	var angle := alea.randi_range(0, 3) * PI * 0.5
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		var q: Vector2i = p + d
		if routes[q.x * Monde.N + q.y] != 0:
			angle = atan2(float(d.x), float(d.y))
			break
	var b := {"id": _prochain_id, "sorte": sorte, "case": p, "niveau": niveau, "variante": alea.randi() % 3,
		"angle": angle, "village": village, "pop": 0, "noeud": null}
	_prochain_id += 1
	batiments[b["id"]] = b
	par_case[p] = b["id"]
	if afficher:
		monde.degager(p.x, p.y)
		_afficher(b)
	return b["id"]


func retirer_batiment(id: int) -> void:
	if not batiments.has(id):
		return
	var b: Dictionary = batiments[id]
	if b["noeud"] != null:
		(b["noeud"] as Node).queue_free()
	var p: Vector2i = b["case"]
	monde.occupation[p.x * Monde.N + p.y] = 0
	par_case.erase(p)
	batiments.erase(id)


func _afficher(b: Dictionary) -> void:
	if b["noeud"] != null:
		(b["noeud"] as Node).queue_free()
	var n: Node3D
	var chemin := _modele_de(b)
	if chemin != "":
		n = Ressources.creer(chemin, _emprise_de(b["sorte"]))
	else:
		n = Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = Modeles.puits()
		n.add_child(mi)
	if b["sorte"] == "champ" or b["sorte"] == "bergerie":
		var sol := MeshInstance3D.new()
		sol.mesh = _terre_labouree() if b["sorte"] == "champ" else _enclos()
		n.add_child(sol)
	if b["sorte"] == "bergerie":
		for k in 3:
			var mouton := Ressources.creer(Ressources.ANIMAUX + "sheep.glb", 0.9)
			mouton.position = Vector3(-0.9 + k * 0.9, 0, 0.9 - (k % 2) * 0.6)
			mouton.rotation.y = k * 1.7
			n.add_child(mouton)
	var p: Vector2i = b["case"]
	n.position = monde.centre_case(p.x, p.y)
	n.rotation.y = b["angle"]
	add_child(n)
	b["noeud"] = n


## Fichier .glb d'un bâtiment (pack Quaternius Ultimate Fantasy RTS, CC0)
func _modele_de(b: Dictionary) -> String:
	var r := Ressources.BATIMENTS
	var v: int = b["variante"] % 3 + 1
	var t: int = clampi(b["niveau"], 1, 3)
	match b["sorte"]:
		"maison":
			var niv: int = b["niveau"]
			if niv <= 3:
				return r + "houses-firstage-%d-level%d.glb" % [v, niv]
			return r + "houses-secondage-%d-level%d.glb" % [v, 1 if niv == 4 else 3]
		"eglise": return r + "temple-firstage-level%d.glb" % t
		"marche": return r + "market-firstage-level%d.glb" % t
		"champ": return r + "farm-firstage-level%d-wheat.glb" % v
		"bucheron": return r + "storage-firstage-level1.glb"
		"carriere": return r + "mine.glb"
		"bergerie": return r + "storage-firstage-level2.glb"
		"moulin": return r + "windmill-firstage.glb"
	return ""


func _emprise_de(sorte: String) -> float:
	match sorte:
		"maison": return 3.3
		"eglise", "marche", "champ": return 3.9
		"moulin": return 3.0
		"bergerie": return 1.8
		"carriere": return 3.6
	return 3.4


func _terre_labouree() -> ArrayMesh:
	if _terre == null:
		var g := Geo.new()
		g.boite(Vector3(0, -0.5, 0), Vector3(3.9, 0.56, 3.9), Color(0.47, 0.35, 0.23))
		for k in 6:
			g.boite(Vector3(-1.6 + k * 0.64, 0.0, 0), Vector3(0.3, 0.08, 3.6), Color(0.56, 0.42, 0.27))
		_terre = g.fabriquer()
	return _terre


var _enclos_mesh: ArrayMesh

func _enclos() -> ArrayMesh:
	if _enclos_mesh == null:
		var g := Geo.new()
		var bois := Color(0.5, 0.36, 0.22)
		for cote in [-1.8, 1.8]:
			g.boite(Vector3(cote, 0.35, 0), Vector3(0.08, 0.08, 3.6), bois)
			g.boite(Vector3(0, 0.35, cote), Vector3(3.6, 0.08, 0.08), bois)
			for k in 4:
				g.boite(Vector3(cote, 0, -1.8 + k * 1.2), Vector3(0.12, 0.5, 0.12), bois)
				g.boite(Vector3(-1.8 + k * 1.2, 0, cote), Vector3(0.12, 0.5, 0.12), bois)
		_enclos_mesh = g.fabriquer()
	return _enclos_mesh


# ================================================================ actions du joueur

func peut_payer(somme: float) -> bool:
	return argent >= somme


func depenser(somme: float) -> void:
	argent -= somme
	bilan["depenses"] += somme
	change.emit()


func gagner(somme: float) -> void:
	argent += somme
	bilan["recettes"] += somme


## Village le plus proche d'une case (ou -1 si trop loin)
func village_proche(p: Vector2i, rayon := 14.0) -> int:
	var meilleur := -1
	var dmin := rayon
	for k in villages.size():
		var d := Vector2(p).distance_to(Vector2(villages[k]["centre"]))
		if d <= dmin:
			dmin = d
			meilleur = k
	return meilleur


## Construit un bâtiment payé par le joueur. Renvoie un message d'erreur, ou "" si c'est fait.
func construire(sorte: String, p: Vector2i) -> String:
	var info: Dictionary = BATIMENTS[sorte]
	if not monde.constructible(p.x, p.y):
		return "Impossible de construire ici (pente, eau ou case occupée)."
	var v := village_proche(p)
	if v < 0:
		return "Trop loin d'un village."
	if not peut_payer(info["cout"]):
		return "Pas assez d'écus (%d nécessaires)." % info["cout"]
	depenser(info["cout"])
	_ajouter(sorte, p, 1, v)
	return ""


## Prix d'un tracé de chemin (les cases déjà au bon niveau sont gratuites)
func prix_chemin(cases: Array, sorte: int) -> Dictionary:
	var total := 0.0
	var ok := true
	for p in cases:
		var etat := etat_case_chemin(p, sorte)
		if etat < 0:
			ok = false
		else:
			total += etat
	return {"prix": total, "ok": ok}


## Coût de poser un chemin sur une case (-1 si impossible)
func etat_case_chemin(p: Vector2i, sorte: int) -> float:
	if p.x < 1 or p.y < 1 or p.x >= Monde.N - 1 or p.y >= Monde.N - 1:
		return -1.0
	if monde.occupation[p.x * Monde.N + p.y] == 2:
		return -1.0
	if monde.pente(p.x, p.y) > 3.5:
		return -1.0
	var actuel := routes[p.x * Monde.N + p.y]
	if actuel >= sorte:
		return 0.0
	var cout: float = CHEMINS[sorte]["cout"] - (CHEMINS[actuel]["cout"] if actuel > 0 else 0)
	cout *= 1.0 + monde.pente(p.x, p.y) * 0.3
	if monde.case_min(p.x, p.y) < 0.3:
		cout *= 4.0                     # pont
	return cout


func construire_chemin(cases: Array, sorte: int) -> String:
	var r := prix_chemin(cases, sorte)
	if not r["ok"]:
		return "Le tracé passe par une case impossible (bâtiment ou trop forte pente)."
	if not peut_payer(r["prix"]):
		return "Pas assez d'écus (%d nécessaires)." % int(r["prix"])
	depenser(r["prix"])
	for p in cases:
		if routes[p.x * Monde.N + p.y] < sorte:
			_poser_route(p.x, p.y, sorte)
			monde.degager(p.x, p.y)
	_construire_routes()
	_recalculer_lignes()
	return ""


func _poser_route(i: int, j: int, sorte: int) -> void:
	if i < 1 or j < 1 or i >= Monde.N - 1 or j >= Monde.N - 1:
		return
	routes[i * Monde.N + j] = sorte
	monde.occupation[i * Monde.N + j] = 1
	zones[i * Monde.N + j] = 0


func demolir(p: Vector2i) -> String:
	if par_case.has(p):
		var b: Dictionary = batiments[par_case[p]]
		if b["sorte"] == "puits":
			return "Le puits du village ne peut pas être démoli."
		depenser(5)
		retirer_batiment(b["id"])
		_recalculer_population()
		return ""
	var k := p.x * Monde.N + p.y
	if routes[k] != 0:
		depenser(2)
		routes[k] = 0
		monde.occupation[k] = 0
		_routes_a_refaire = true
		_recalculer_lignes()
		return ""
	if zones[k] != 0:
		zones[k] = 0
		_construire_zones()
	return ""


func zoner(cases: Array, valeur: int) -> void:
	for p in cases:
		var k: int = p.x * Monde.N + p.y
		if valeur == 0 or monde.occupation[k] == 0:
			zones[k] = valeur
	_construire_zones()


## Monte (+1), baisse (-1) ou aplanit (0) le terrain d'une case
func terrasser(p: Vector2i, sens: int) -> String:
	if p.x < 1 or p.y < 1 or p.x >= Monde.N - 1 or p.y >= Monde.N - 1:
		return "Bord de la carte."
	# Les coins sont partagés avec les cases voisines : on protège les bâtiments
	for di in [-1, 0]:
		for dj in [-1, 0]:
			if monde.occupation[(p.x + di) * Monde.N + p.y + dj] == 2:
				return "Un bâtiment voisin empêche de modifier le terrain ici."
	if not peut_payer(10):
		return "Pas assez d'écus."
	depenser(10)
	var coins := [Vector2i(p.x, p.y), Vector2i(p.x + 1, p.y), Vector2i(p.x, p.y + 1), Vector2i(p.x + 1, p.y + 1)]
	var moyenne := 0.0
	for c in coins:
		moyenne += monde.h_coin(c.x, c.y) * 0.25
	for c in coins:
		var k: int = c.x * (Monde.N + 1) + c.y
		if sens == 0:
			monde.hauteurs[k] = moyenne
		else:
			monde.hauteurs[k] = clampf(monde.hauteurs[k] + sens * 0.6, -3.0, 24.0)
	monde.degager(p.x, p.y)
	return ""


# ================================================================ lignes de charrettes

## Chemin entre deux villages en n'utilisant que les routes
func chemin_par_routes(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var grille := AStarGrid2D.new()
	grille.region = Rect2i(0, 0, Monde.N, Monde.N)
	grille.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grille.update()
	for i in Monde.N:
		for j in Monde.N:
			var s := routes[i * Monde.N + j]
			if s == 0:
				grille.set_point_solid(Vector2i(i, j))
			else:
				grille.set_point_weight_scale(Vector2i(i, j), 1.0 / CHEMINS[s]["vitesse"])
	if grille.is_point_solid(a) or grille.is_point_solid(b):
		return []
	return grille.get_id_path(a, b)


func _tracer_chemin_terrain(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var grille := AStarGrid2D.new()
	grille.region = Rect2i(0, 0, Monde.N, Monde.N)
	grille.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grille.update()
	for i in Monde.N:
		for j in Monde.N:
			var poids := 1.0 + monde.pente(i, j) * 2.5
			if monde.case_min(i, j) < 0.3:
				poids += 12.0
			if monde.occupation[i * Monde.N + j] == 2 or i < 2 or j < 2 or i > Monde.N - 3 or j > Monde.N - 3:
				grille.set_point_solid(Vector2i(i, j))
			elif routes[i * Monde.N + j] != 0:
				poids = 0.5
			grille.set_point_weight_scale(Vector2i(i, j), poids)
	return grille.get_id_path(a, b)


func creer_ligne(a: int, b: int, gratuite := false) -> String:
	if a == b:
		return "Choisis deux villages différents."
	for l in lignes:
		if (l["a"] == a and l["b"] == b) or (l["a"] == b and l["b"] == a):
			return "Cette ligne existe déjà : ajoute une charrette depuis la liste des lignes."
	var chemin := chemin_par_routes(villages[a]["centre"], villages[b]["centre"])
	if chemin.size() < 2:
		return "Aucun chemin ne relie %s et %s. Trace d'abord un chemin." % [villages[a]["nom"], villages[b]["nom"]]
	if not gratuite:
		if not peut_payer(COUT_CHARRETTE):
			return "Pas assez d'écus (%d nécessaires)." % COUT_CHARRETTE
		depenser(COUT_CHARRETTE)
	var l := {"a": a, "b": b, "chemin": chemin, "charrettes": [], "recettes": 0.0}
	lignes.append(l)
	ajouter_charrette(l, true)
	change.emit()
	return ""


func ajouter_charrette(l: Dictionary, gratuite := false) -> String:
	if not gratuite:
		if not peut_payer(COUT_CHARRETTE):
			return "Pas assez d'écus (%d nécessaires)." % COUT_CHARRETTE
		depenser(COUT_CHARRETTE)
	var ch := Charrette.new()
	ch.jeu = self
	ch.ligne = l
	ch.definir_chemin(l["chemin"])
	ch.avance = 0.0 if l["charrettes"].size() % 2 == 0 else float(l["chemin"].size() - 1)
	ch.sens = 1 if l["charrettes"].size() % 2 == 0 else -1
	add_child(ch)
	l["charrettes"].append(ch)
	change.emit()
	return ""


func retirer_charrette(l: Dictionary) -> void:
	if l["charrettes"].is_empty():
		return
	var ch: Charrette = l["charrettes"].pop_back()
	ch.queue_free()
	gagner(COUT_CHARRETTE * 0.4)        # revente
	if l["charrettes"].is_empty():
		lignes.erase(l)
	change.emit()


func _recalculer_lignes() -> void:
	for l in lignes:
		var chemin := chemin_par_routes(villages[l["a"]]["centre"], villages[l["b"]]["centre"])
		l["chemin"] = chemin
		for ch in l["charrettes"]:
			(ch as Charrette).definir_chemin(chemin)


## Une charrette arrive dans un village : elle décharge, encaisse, puis recharge pour l'autre bout.
func arrivee(ch: Charrette, l: Dictionary, ici: int, la_bas: int) -> void:
	var v: Dictionary = villages[ici]
	var livre := 0.0
	for g in ch.chargement:
		v["stock"][g] += ch.chargement[g]
		livre += ch.chargement[g]
	if livre > 0.0:
		var prix: float = livre * (2.0 + 0.12 * l["chemin"].size())
		gagner(prix)
		l["recettes"] += prix
	ch.chargement = {}
	# Ce dont l'autre village a besoin, pris dans le surplus d'ici
	var autre: Dictionary = villages[la_bas]
	var place := Charrette.CAPACITE
	var tri := MARCHANDISES.duplicate()
	tri.sort_custom(func(x, y): return _manque(autre, x) > _manque(autre, y))
	for g in tri:
		if place <= 0.0:
			break
		var surplus: float = v["stock"][g] - maxf(4.0, 2.0 * v["conso"].get(g, 0.0))
		var manque := _manque(autre, g)
		var q := floorf(minf(place, minf(surplus, manque)))
		if q >= 1.0:
			v["stock"][g] -= q
			ch.chargement[g] = q
			place -= q


## Quantité qu'un village aimerait recevoir d'une marchandise
func _manque(v: Dictionary, g: String) -> float:
	var conso: float = v["conso"].get(g, 0.0)
	var cible := conso * 3.0
	if conso <= 0.0 and _quelqu_un_veut(v, g):
		cible = 8.0                     # pour permettre aux maisons de monter de niveau
	return maxf(0.0, cible - v["stock"][g])


func _quelqu_un_veut(v: Dictionary, g: String) -> bool:
	var seuil: int = BESOINS[g][1]
	var k := villages.find(v)
	for id in batiments:
		var b: Dictionary = batiments[id]
		if b["sorte"] == "maison" and b["village"] == k and b["niveau"] + 1 >= seuil:
			return true
	return false


# ================================================================ simulation

func _process(delta: float) -> void:
	if _sol_a_refaire:
		_sol_a_refaire = false
		_routes_a_refaire = true
		monde.reconstruire_sol()
	if _routes_a_refaire:
		_routes_a_refaire = false
		_construire_routes()
	if vitesse == 0:
		return
	_chrono += delta * vitesse
	if _chrono >= DUREE_MOIS:
		_chrono -= DUREE_MOIS
		_mois_suivant()


func date_texte() -> String:
	return "%s %d" % [MOIS[mois % 12].capitalize(), 1000 + mois / 12]


func _mois_suivant() -> void:
	mois += 1
	for k in villages.size():
		_simuler_village(k)
	# Impôts : chaque habitant paie un peu chaque mois
	var impots := population_totale() * IMPOT
	gagner(impots)
	# Entretien des chemins et des charrettes
	var entretien := 0.0
	for s in routes:
		if s > 0:
			entretien += CHEMINS[s]["entretien"]
	for l in lignes:
		entretien += ENTRETIEN_CHARRETTE * l["charrettes"].size()
	argent -= entretien
	bilan["depenses"] += entretien
	bilan_prec = bilan
	bilan = {"recettes": 0.0, "depenses": 0.0}
	if mois % 12 == 0:
		message.emit("Nouvelle année : an %d" % (1000 + mois / 12))
	_recalculer_population()
	change.emit()


func _simuler_village(k: int) -> void:
	var v: Dictionary = villages[k]
	var maisons: Array = []
	var prod := {}
	var travailleurs_requis := 0
	var a_marche := false
	var a_temple := false
	var moulins := 0
	for id in batiments:
		var b: Dictionary = batiments[id]
		if b["village"] != k:
			continue
		match b["sorte"]:
			"maison": maisons.append(b)
			"marche": a_marche = true
			"eglise": a_temple = true
			"moulin": moulins += 1
		var info: Dictionary = BATIMENTS.get(b["sorte"], {})
		if info.get("produit", "") != "":
			prod[info["produit"]] = prod.get(info["produit"], 0.0) + info["qte"]
			travailleurs_requis += 3
	# Production (il faut des bras : 3 habitants par atelier)
	var bras := 1.0 if travailleurs_requis == 0 else minf(1.0, v["habitants"] / float(travailleurs_requis))
	if prod.has("cereales"):
		prod["cereales"] *= 1.0 + 0.15 * mini(moulins, 2)
	for g in prod:
		prod[g] *= bras
		v["stock"][g] += prod[g]
	v["prod"] = prod
	# Consommation
	var conso := {}
	for g in MARCHANDISES:
		var d := 0.0
		for b in maisons:
			if b["niveau"] >= BESOINS[g][1]:
				d += b["pop"] * BESOINS[g][0]
		conso[g] = d
		var pris := minf(v["stock"][g], d)
		v["stock"][g] -= pris
		v["ratio"][g] = 1.0 if d <= 0.0 else pris / d
	v["conso"] = conso
	var nourriture: float = v["ratio"]["cereales"]
	var bonus := 2.0 if v["foire"] > 0 else 1.0
	if v["foire"] > 0:
		v["foire"] -= 1
	# Habitants des maisons, montées et descentes de niveau
	var pleines := 0
	for b in maisons:
		var cap: int = CAPACITE[b["niveau"]]
		if nourriture >= 0.9 and b["pop"] < cap:
			b["pop"] = mini(cap, b["pop"] + alea.randi_range(1, 2) * int(bonus))
		elif nourriture < 0.5 and b["pop"] > 1:
			b["pop"] -= 1
		if b["pop"] >= cap * 0.85:
			pleines += 1
		if b["niveau"] < 5 and b["pop"] >= cap * 0.8 and _peut_monter(v, b["niveau"] + 1, a_marche, a_temple):
			if alea.randf() < 0.12 * bonus:
				changer_niveau(b, b["niveau"] + 1)
				if b["niveau"] == 5:
					message.emit("Une demeure de niveau 5 à %s !" % v["nom"])
		elif b["niveau"] > 1 and _en_manque(v, b["niveau"]) and alea.randf() < 0.08:
			changer_niveau(b, b["niveau"] - 1)
	# Croissance : nouvelle maison quand les maisons sont presque pleines, qu'on mange bien
	# et que la production de céréales dépasse la consommation (sinon il faut plus de champs ou une ligne)
	var excedent: bool = prod.get("cereales", 0.0) + v["stock"]["cereales"] * 0.1 >= conso["cereales"] * 1.05
	if nourriture >= 0.9 and excedent and (maisons.is_empty() or pleines >= maisons.size() * 0.7):
		if alea.randf() < 0.55 * bonus:
			_nouvelle_maison(k)


func _peut_monter(v: Dictionary, cible: int, a_marche: bool, a_temple: bool) -> bool:
	if cible == 5 and not (a_marche and a_temple):
		return false
	for g in MARCHANDISES:
		if BESOINS[g][1] <= cible:
			var d: float = v["conso"].get(g, 0.0)
			if d > 0.0:
				if v["ratio"][g] < 0.95 or v["stock"][g] < d * 0.3:
					return false
			elif v["stock"][g] < 3.0:
				return false
	return true


func _en_manque(v: Dictionary, niveau: int) -> bool:
	for g in MARCHANDISES:
		if BESOINS[g][1] <= niveau and v["ratio"].get(g, 1.0) < 0.4:
			return true
	return false


func changer_niveau(b: Dictionary, niveau: int) -> void:
	b["niveau"] = niveau
	b["pop"] = mini(b["pop"], CAPACITE[niveau])
	_afficher(b)


func _nouvelle_maison(k: int) -> void:
	var c: Vector2i = villages[k]["centre"]
	# 1) les zones d'habitat tracées par le joueur, 2) les cases libres le long des rues
	var choix := []
	for i in range(c.x - 16, c.x + 17):
		for j in range(c.y - 16, c.y + 17):
			if i > 0 and j > 0 and i < Monde.N - 1 and j < Monde.N - 1 and zones[i * Monde.N + j] == 1 and monde.constructible(i, j):
				if village_proche(Vector2i(i, j), 18.0) == k:
					choix.append(Vector2i(i, j))
	if choix.is_empty():
		for p in _cases_le_long_des_routes(c, 9):
			if monde.constructible(p.x, p.y) and village_proche(p) == k:
				choix.append(p)
	if choix.is_empty():
		_prolonger_rue(k)
		return
	var p: Vector2i = choix[alea.randi() % choix.size()]
	var id := _ajouter("maison", p, 1, k)
	if id > 0:
		batiments[id]["pop"] = 2


## Le village trace lui-même une petite rue quand il manque de place
func _prolonger_rue(k: int) -> void:
	var c: Vector2i = villages[k]["centre"]
	for essai in 30:
		var depart := c + Vector2i(alea.randi_range(-8, 8), alea.randi_range(-8, 8))
		if routes[depart.x * Monde.N + depart.y] == 0:
			continue
		var d: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][alea.randi() % 4]
		var poses := 0
		for n in range(1, 4):
			var p := depart + d * n
			if monde.occupation[p.x * Monde.N + p.y] != 0 or monde.case_min(p.x, p.y) < 0.4 or monde.pente(p.x, p.y) > 2.0:
				break
			_poser_route(p.x, p.y, 1)
			monde.degager(p.x, p.y)
			poses += 1
		if poses > 0:
			_routes_a_refaire = true
			return


func _recalculer_population() -> void:
	for v in villages:
		v["habitants"] = 0
	for id in batiments:
		var b: Dictionary = batiments[id]
		if b["sorte"] == "maison" and b["village"] >= 0 and b["village"] < villages.size():
			villages[b["village"]]["habitants"] += b["pop"]
	for v in villages:
		if v["etiquette"] != null:
			(v["etiquette"] as Label3D).text = "%s\n%d habitants" % [v["nom"], v["habitants"]]


func population_totale() -> int:
	var t := 0
	for v in villages:
		t += v["habitants"]
	return t


func organiser_foire(k: int) -> String:
	if villages[k]["foire"] > 0:
		return "Une foire a déjà lieu."
	if not peut_payer(200):
		return "Pas assez d'écus (200 nécessaires)."
	depenser(200)
	villages[k]["foire"] = 6
	return ""


## Investir : le village gagne une maison (ou une maison monte de niveau)
func investir(k: int) -> String:
	if not peut_payer(500):
		return "Pas assez d'écus (500 nécessaires)."
	depenser(500)
	var meilleure: Dictionary = {}
	for id in batiments:
		var b: Dictionary = batiments[id]
		if b["sorte"] == "maison" and b["village"] == k and b["niveau"] < 3:
			if meilleure.is_empty() or b["niveau"] > meilleure["niveau"]:
				meilleure = b
	if not meilleure.is_empty():
		changer_niveau(meilleure, meilleure["niveau"] + 1)
	else:
		_nouvelle_maison(k)
	_recalculer_population()
	return ""


# ================================================================ dessin

func _creer_etiquette(v: Dictionary) -> void:
	var c: Vector2i = v["centre"]
	var e := Label3D.new()
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.no_depth_test = true
	e.fixed_size = true
	e.pixel_size = 0.0011
	e.font_size = 30
	e.outline_size = 10
	e.modulate = Color(1, 0.97, 0.88)
	e.outline_modulate = Color(0.2, 0.14, 0.08, 0.85)
	e.position = monde.centre_case(c.x, c.y) + Vector3(0, 14, 0)
	add_child(e)
	v["etiquette"] = e


func hauteur_route(x: float, z: float) -> float:
	return maxf(monde.hauteur(x, z) + 0.09, 0.32)


func _construire_routes() -> void:
	var g := Geo.new()
	var n := Monde.N
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in n:
		for j in n:
			var s := routes[i * n + j]
			if s == 0:
				continue
			var demi := 1.0 + s * 0.12
			var c := monde.centre_case(i, j)
			var sur_eau := monde.case_min(i, j) < 0.3
			var col: Color = CHEMINS[s]["couleur"] if not sur_eau else Color(0.55, 0.38, 0.22)
			col = col.darkened(r.randf_range(0.0, 0.05))
			_rect_route(g, c.x - demi, c.z - demi, c.x + demi, c.z + demi, col)
			if i + 1 < n and routes[(i + 1) * n + j] != 0:
				_rect_route(g, c.x + demi, c.z - demi, c.x + Monde.T * 0.5, c.z + demi, col)
			if i > 0 and routes[(i - 1) * n + j] != 0:
				_rect_route(g, c.x - Monde.T * 0.5, c.z - demi, c.x - demi, c.z + demi, col)
			if j + 1 < n and routes[i * n + j + 1] != 0:
				_rect_route(g, c.x - demi, c.z + demi, c.x + demi, c.z + Monde.T * 0.5, col)
			if j > 0 and routes[i * n + j - 1] != 0:
				_rect_route(g, c.x - demi, c.z - Monde.T * 0.5, c.x + demi, c.z - demi, col)
			if sur_eau:
				g.boite(Vector3(c.x - demi, -2.0, c.z), Vector3(0.3, 2.3, 0.3), Color(0.45, 0.3, 0.2))
				g.boite(Vector3(c.x + demi, -2.0, c.z), Vector3(0.3, 2.3, 0.3), Color(0.45, 0.3, 0.2))
	if _maillage_routes == null:
		_maillage_routes = MeshInstance3D.new()
		_maillage_routes.name = "Chemins"
		_maillage_routes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_maillage_routes)
	_maillage_routes.mesh = g.fabriquer()


func _rect_route(g: Geo, x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
	for a in 2:
		for b in 2:
			var xa := lerpf(x0, x1, a * 0.5)
			var xb := lerpf(x0, x1, (a + 1) * 0.5)
			var za := lerpf(z0, z1, b * 0.5)
			var zb := lerpf(z0, z1, (b + 1) * 0.5)
			g.quad(Vector3(xa, hauteur_route(xa, za), za), Vector3(xb, hauteur_route(xb, za), za),
				Vector3(xb, hauteur_route(xb, zb), zb), Vector3(xa, hauteur_route(xa, zb), zb), col, Vector3.UP)


func _construire_zones() -> void:
	var g := Geo.new()
	var n := Monde.N
	for i in n:
		for j in n:
			if zones[i * n + j] == 0:
				continue
			var c := monde.centre_case(i, j)
			var d := Monde.T * 0.45
			var y := maxf(c.y, 0.1) + 0.12
			g.quad(Vector3(c.x - d, y, c.z - d), Vector3(c.x + d, y, c.z - d), Vector3(c.x + d, y, c.z + d), Vector3(c.x - d, y, c.z + d), Color(0.45, 0.85, 0.4), Vector3.UP)
	if _maillage_zones == null:
		_maillage_zones = MeshInstance3D.new()
		_maillage_zones.name = "Zones"
		_maillage_zones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1, 1, 1, 0.35)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_maillage_zones.material_override = m
		add_child(_maillage_zones)
	_maillage_zones.mesh = g.fabriquer() if not g.vide else null


func rafraichir_terrain() -> void:
	monde.reconstruire_sol()
	_construire_routes()
	_construire_zones()


# ================================================================ sauvegarde

const FICHIER := "user://partie.json"

func sauvegarder() -> void:
	var donnees := {
		"version": 1, "graine": graine, "argent": argent, "mois": mois, "prochain_id": _prochain_id,
		"hauteurs": Array(monde.hauteurs), "routes": Array(routes), "zones": Array(zones),
		"villages": [], "batiments": [], "lignes": [],
	}
	for v in villages:
		donnees["villages"].append({"nom": v["nom"], "centre": [v["centre"].x, v["centre"].y], "stock": v["stock"], "foire": v["foire"]})
	for id in batiments:
		var b: Dictionary = batiments[id]
		donnees["batiments"].append({"id": b["id"], "sorte": b["sorte"], "case": [b["case"].x, b["case"].y],
			"niveau": b["niveau"], "variante": b["variante"], "angle": b["angle"], "village": b["village"], "pop": b["pop"]})
	for l in lignes:
		donnees["lignes"].append({"a": l["a"], "b": l["b"], "nb": l["charrettes"].size(), "recettes": l["recettes"]})
	var f := FileAccess.open(FICHIER, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(donnees))


static func sauvegarde_existe() -> bool:
	return FileAccess.file_exists(FICHIER)


func charger(p_monde: Monde) -> bool:
	var f := FileAccess.open(FICHIER, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or d.get("version", 0) != 1:
		return false
	monde = p_monde
	graine = int(d["graine"])
	alea.seed = graine + int(d["mois"]) + 5
	monde.generer(graine)
	monde.hauteurs = PackedFloat32Array(d["hauteurs"])
	_preparer_grilles()
	routes = PackedByteArray(d["routes"])
	zones = PackedByteArray(d["zones"])
	argent = float(d["argent"])
	mois = int(d["mois"])
	_prochain_id = int(d["prochain_id"])
	for k in routes.size():
		if routes[k] != 0:
			monde.occupation[k] = 1
	for vd in d["villages"]:
		villages.append({"nom": vd["nom"], "centre": Vector2i(int(vd["centre"][0]), int(vd["centre"][1])),
			"habitants": 0, "stock": vd["stock"], "prod": {}, "conso": {}, "ratio": {}, "foire": int(vd["foire"]), "etiquette": null})
	for bd in d["batiments"]:
		var p := Vector2i(int(bd["case"][0]), int(bd["case"][1]))
		var b := {"id": int(bd["id"]), "sorte": bd["sorte"], "case": p, "niveau": int(bd["niveau"]), "variante": int(bd["variante"]),
			"angle": float(bd["angle"]), "village": int(bd["village"]), "pop": int(bd["pop"]), "noeud": null}
		batiments[b["id"]] = b
		par_case[p] = b["id"]
		monde.occupation[p.x * Monde.N + p.y] = 2
	monde.reconstruire_sol()
	_finir_creation()
	for ld in d["lignes"]:
		var chemin := chemin_par_routes(villages[int(ld["a"])]["centre"], villages[int(ld["b"])]["centre"])
		var l := {"a": int(ld["a"]), "b": int(ld["b"]), "chemin": chemin, "charrettes": [], "recettes": float(ld["recettes"])}
		lignes.append(l)
		for k in int(ld["nb"]):
			ajouter_charrette(l, true)
	return true
