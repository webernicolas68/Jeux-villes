class_name Modeles
extends RefCounted
## Fabrique par le code tous les modèles 3D du Moyen Âge.
## Chaque bâtiment est assemblé à partir de pièces (murs, étages, toits,
## colombages, fenêtres, cheminées). Plusieurs variantes par niveau pour
## que deux maisons voisines ne se ressemblent pas.
## Convention : le bâtiment tient dans une case de 4 m, sa façade (porte) regarde vers +Z.

const MURS := [
	Color(0.93, 0.9, 0.82), Color(0.94, 0.86, 0.68), Color(0.88, 0.73, 0.5),
	Color(0.9, 0.76, 0.7), Color(0.8, 0.77, 0.7), Color(0.86, 0.82, 0.74),
]
const PIERRE := Color(0.7, 0.68, 0.63)
const PIERRE_CLAIRE := Color(0.8, 0.77, 0.7)
const CHAUME := Color(0.8, 0.67, 0.38)
const CHAUME_SOMBRE := Color(0.66, 0.55, 0.32)
const TUILES := [Color(0.74, 0.34, 0.24), Color(0.64, 0.3, 0.22), Color(0.8, 0.45, 0.28)]
const ARDOISE := Color(0.35, 0.39, 0.47)
const BOIS := Color(0.36, 0.24, 0.16)
const VITRE := Color(0.2, 0.23, 0.3)
const PORTE := Color(0.42, 0.27, 0.16)

static var _cache := {}


## Modèle d'une maison : niveau 1 à 5, variante 0 à 3
static func maison(niveau: int, variante: int) -> ArrayMesh:
	var cle := "maison_%d_%d" % [niveau, variante]
	if _cache.has(cle):
		return _cache[cle]
	var r := RandomNumberGenerator.new()
	r.seed = niveau * 101 + variante * 17 + 5
	var g := Geo.new()
	match niveau:
		1: _chaumiere(g, r)
		2: _maisonnette(g, r)
		3: _colombages(g, r)
		4: _maison_de_ville(g, r)
		_: _manoir(g, r)
	var m := g.fabriquer()
	_cache[cle] = m
	return m


# ---------------------------------------------------------------- pièces communes

## Fenêtres sur les quatre façades d'un volume (ou seulement devant/derrière)
static func _fenetres(g: Geo, larg: float, prof: float, y: float, nb_face: int, nb_cote: int, h := 0.45) -> void:
	for k in nb_face:
		var x := -larg * 0.5 + larg * (k + 0.5) / nb_face
		g.boite(Vector3(x, y, prof * 0.5), Vector3(0.36, h, 0.06), VITRE)
		g.boite(Vector3(x, y, -prof * 0.5), Vector3(0.36, h, 0.06), VITRE)
	for k in nb_cote:
		var z := -prof * 0.5 + prof * (k + 0.5) / nb_cote
		g.boite(Vector3(larg * 0.5, y, z), Vector3(0.06, h, 0.36), VITRE)
		g.boite(Vector3(-larg * 0.5, y, z), Vector3(0.06, h, 0.36), VITRE)


static func _porte(g: Geo, x: float, prof: float, h := 0.9) -> void:
	g.boite(Vector3(x, 0.0, prof * 0.5), Vector3(0.5, h, 0.08), PORTE)


static func _cheminee(g: Geo, x: float, z: float, y: float, h: float) -> void:
	g.boite(Vector3(x, y, z), Vector3(0.36, h, 0.36), PIERRE, Color(0.25, 0.22, 0.2))


## Socle de pierre qui rattrape la pente du terrain sous le bâtiment
static func _socle(g: Geo, larg: float, prof: float) -> void:
	g.boite(Vector3(0, -1.2, 0), Vector3(larg + 0.2, 1.25, prof + 0.2), PIERRE.darkened(0.1))


## Colombages : poutres sombres sur les façades d'un étage
static func _poutres(g: Geo, larg: float, prof: float, y: float, h: float) -> void:
	var e := 0.1
	for cote in [-1, 1]:
		var z: float = prof * 0.5 * cote
		g.boite(Vector3(0, y, z), Vector3(larg, e, 0.05), BOIS)
		g.boite(Vector3(0, y + h - e, z), Vector3(larg, e, 0.05), BOIS)
		for k in 4:
			var x := -larg * 0.5 + larg * k / 3.0
			g.boite(Vector3(clampf(x, -larg * 0.5 + e * 0.5, larg * 0.5 - e * 0.5), y, z), Vector3(e, h, 0.05), BOIS)
	for cote in [-1, 1]:
		var x: float = larg * 0.5 * cote
		g.boite(Vector3(x, y + h * 0.5 - e * 0.5, 0), Vector3(0.05, e, prof), BOIS)
		g.boite(Vector3(x, y, 0), Vector3(0.05, h, e), BOIS)


# ---------------------------------------------------------------- niveaux

## Niveau 1 : chaumière en torchis et toit de chaume
static func _chaumiere(g: Geo, r: RandomNumberGenerator) -> void:
	var l := r.randf_range(2.0, 2.4)
	var p := r.randf_range(1.6, 1.9)
	var h := r.randf_range(1.15, 1.35)
	_socle(g, l, p)
	g.boite(Vector3(0, 0, 0), Vector3(l, h, p), Color(0.82, 0.72, 0.55).darkened(r.randf_range(0, 0.08)))
	g.toit_pignon(Vector3(0, h, 0), l, p, r.randf_range(1.2, 1.45), CHAUME if r.randf() < 0.6 else CHAUME_SOMBRE, Color(0.82, 0.72, 0.55), true, 0.3)
	_porte(g, r.randf_range(-0.4, 0.4), p, 0.85)
	g.boite(Vector3(l * 0.3 * (1 if r.randf() < 0.5 else -1), 0.5, p * 0.5), Vector3(0.3, 0.3, 0.06), VITRE)
	# Tas de bois contre le pignon
	g.boite(Vector3(-l * 0.5 - 0.35, 0, 0), Vector3(0.4, 0.5, 0.9), Color(0.55, 0.38, 0.22))


## Niveau 2 : maisonnette chaulée, cheminée
static func _maisonnette(g: Geo, r: RandomNumberGenerator) -> void:
	var l := r.randf_range(2.4, 2.8)
	var p := r.randf_range(1.9, 2.2)
	var h := r.randf_range(1.6, 1.8)
	var mur: Color = MURS[r.randi() % MURS.size()] if r.randf() < 0.7 else PIERRE_CLAIRE
	_socle(g, l, p)
	g.boite(Vector3.ZERO, Vector3(l, h, p), mur)
	var toit: Color = CHAUME if r.randf() < 0.4 else TUILES[r.randi() % TUILES.size()].darkened(0.1)
	g.toit_pignon(Vector3(0, h, 0), l, p, r.randf_range(1.3, 1.6), toit, mur, true, 0.28)
	_porte(g, -l * 0.2, p)
	_fenetres(g, l, p, 0.75, 2, 1, 0.42)
	_cheminee(g, l * 0.32 * (1 if r.randf() < 0.5 else -1), 0.0, h + 0.4, 1.3)


## Niveau 3 : maison à colombages sur rez-de-chaussée en pierre
static func _colombages(g: Geo, r: RandomNumberGenerator) -> void:
	var l := r.randf_range(2.7, 3.0)
	var p := r.randf_range(2.3, 2.6)
	var h1 := 1.5
	var h2 := 1.45
	var mur: Color = MURS[r.randi() % MURS.size()]
	_socle(g, l, p)
	g.boite(Vector3.ZERO, Vector3(l, h1, p), PIERRE_CLAIRE.darkened(r.randf_range(0, 0.08)))
	g.boite(Vector3(0, h1, 0), Vector3(l + 0.25, h2, p + 0.25), mur)
	_poutres(g, l + 0.25, p + 0.27, h1, h2)
	var le_long_x := r.randf() < 0.6
	g.toit_pignon(Vector3(0, h1 + h2, 0), l + 0.25, p + 0.25, r.randf_range(1.8, 2.2), TUILES[r.randi() % TUILES.size()], mur, le_long_x, 0.3)
	_porte(g, r.randf_range(-0.6, 0.6), p, 1.0)
	_fenetres(g, l, p, 0.75, 2, 1)
	_fenetres(g, l + 0.25, p + 0.25, h1 + 0.45, 3, 2)
	_cheminee(g, -l * 0.3, p * 0.2, h1 + h2 + 0.6, 1.6)


## Niveau 4 : maison de ville à étages en encorbellement, pignon sur rue
static func _maison_de_ville(g: Geo, r: RandomNumberGenerator) -> void:
	var l := r.randf_range(2.6, 2.9)
	var p := r.randf_range(2.6, 3.0)
	var mur: Color = MURS[r.randi() % MURS.size()]
	var mur2: Color = MURS[r.randi() % MURS.size()]
	_socle(g, l, p)
	g.boite(Vector3.ZERO, Vector3(l, 1.5, p), PIERRE_CLAIRE)
	g.boite(Vector3(0, 1.5, 0), Vector3(l + 0.2, 1.3, p + 0.2), mur)
	g.boite(Vector3(0, 2.8, 0), Vector3(l + 0.4, 1.3, p + 0.4), mur2)
	_poutres(g, l + 0.4, p + 0.42, 2.8, 1.3)
	g.toit_pignon(Vector3(0, 4.1, 0), l + 0.4, p + 0.4, 2.3, TUILES[r.randi() % TUILES.size()].darkened(0.05) if r.randf() < 0.7 else ARDOISE, mur2, false, 0.3)
	# Lucarne
	g.boite(Vector3(l * 0.25, 4.3, 0), Vector3(0.5, 0.6, 0.6), mur2)
	g.toit_pignon(Vector3(l * 0.25, 4.9, 0), 0.5, 0.6, 0.35, ARDOISE, mur2, true, 0.08)
	# Auvent d'échoppe en façade
	var toile: Color = [Color(0.75, 0.25, 0.22), Color(0.25, 0.45, 0.7), Color(0.85, 0.7, 0.25), Color(0.3, 0.55, 0.35)][r.randi() % 4]
	g.boite(Vector3(0, 1.15, p * 0.5 + 0.35), Vector3(l * 0.8, 0.08, 0.7), toile)
	_porte(g, -l * 0.3, p, 1.05)
	_fenetres(g, l, p, 0.6, 1, 1, 0.55)
	_fenetres(g, l + 0.2, p + 0.2, 1.9, 2, 2)
	_fenetres(g, l + 0.4, p + 0.4, 3.2, 2, 2)
	_cheminee(g, l * 0.35, -p * 0.25, 4.6, 1.6)


## Niveau 5 : manoir de pierre avec tour ronde
static func _manoir(g: Geo, r: RandomNumberGenerator) -> void:
	var l := 3.1
	var p := r.randf_range(2.3, 2.6)
	var h := 3.0
	var mur: Color = PIERRE_CLAIRE.lightened(r.randf_range(0, 0.1))
	_socle(g, l, p)
	g.boite(Vector3(-0.2, 0, 0), Vector3(l, h, p), mur)
	g.boite(Vector3(-0.2, 1.45, 0), Vector3(l + 0.06, 0.12, p + 0.06), PIERRE.darkened(0.05))
	var toit: Color = ARDOISE if r.randf() < 0.6 else TUILES[r.randi() % TUILES.size()].darkened(0.15)
	g.toit_pignon(Vector3(-0.2, h, 0), l, p, 2.0, toit, mur, true, 0.25)
	# Tour d'angle
	var tx := l * 0.5 - 0.1
	var tz := p * 0.5 - 0.1
	g.cylindre(Vector3(tx, -1.0, tz), 0.75, h + 2.6, 8, mur.darkened(0.04))
	g.cone(Vector3(tx, h + 1.6, tz), 0.95, 2.2, 8, ARDOISE)
	g.boite(Vector3(tx, h + 0.6, tz + 0.72), Vector3(0.3, 0.5, 0.06), VITRE)
	_porte(g, -0.6, p, 1.2)
	_fenetres(g, l, p, 0.7, 3, 1, 0.55)
	_fenetres(g, l, p, 2.0, 3, 1, 0.55)
	_cheminee(g, -l * 0.55, 0.0, h + 0.8, 1.5)
	# Muret et jardin
	g.boite(Vector3(-0.2, 0, p * 0.5 + 0.7), Vector3(l + 0.4, 0.35, 0.15), PIERRE)
	g.boule(Vector3(-1.2, 0.3, p * 0.5 + 0.35), Vector3(0.35, 0.3, 0.25), Color(0.35, 0.58, 0.28), 5, 3, r)


# ---------------------------------------------------------------- bâtiments uniques

static func eglise() -> ArrayMesh:
	if _cache.has("eglise"):
		return _cache["eglise"]
	var g := Geo.new()
	_socle(g, 2.6, 3.8)
	# Nef
	g.boite(Vector3(0, 0, -0.5), Vector3(2.3, 2.5, 2.9), PIERRE_CLAIRE)
	g.toit_pignon(Vector3(0, 2.5, -0.5), 2.3, 2.9, 1.6, ARDOISE, PIERRE_CLAIRE, false, 0.2)
	for k in 3:
		var z := -1.6 + k * 0.9
		g.boite(Vector3(1.15, 1.0, z), Vector3(0.06, 0.9, 0.3), Color(0.35, 0.45, 0.65))
		g.boite(Vector3(-1.15, 1.0, z), Vector3(0.06, 0.9, 0.3), Color(0.35, 0.45, 0.65))
	# Abside arrondie
	g.cylindre(Vector3(0, -1.0, -1.95), 0.9, 3.0, 8, PIERRE_CLAIRE.darkened(0.04))
	g.cone(Vector3(0, 2.0, -1.95), 1.0, 1.0, 8, ARDOISE)
	# Clocher et flèche
	g.boite(Vector3(0, 0, 1.25), Vector3(1.3, 5.0, 1.2), PIERRE_CLAIRE.lightened(0.04))
	g.boite(Vector3(0, 3.7, 1.25), Vector3(1.36, 0.1, 1.26), PIERRE)
	for d in [Vector3(0, 0, 0.62), Vector3(0, 0, -0.62), Vector3(0.67, 0, 0), Vector3(-0.67, 0, 0)]:
		var t := Vector3(0.06, 0.7, 0.3) if d.x != 0.0 else Vector3(0.3, 0.7, 0.06)
		g.boite(Vector3(0, 4.0, 1.25) + d, t, Color(0.15, 0.13, 0.12))
	g.pyramide(Vector3(0, 5.0, 1.25), 1.45, 1.35, 2.8, ARDOISE)
	g.boite(Vector3(0, 7.8, 1.25), Vector3(0.06, 0.6, 0.06), Color(0.85, 0.7, 0.3))
	g.boite(Vector3(0, 8.1, 1.25), Vector3(0.36, 0.06, 0.06), Color(0.85, 0.7, 0.3))
	g.boite(Vector3(0, 0, 1.86), Vector3(0.6, 1.3, 0.06), PORTE)
	var m := g.fabriquer()
	_cache["eglise"] = m
	return m


static func marche() -> ArrayMesh:
	if _cache.has("marche"):
		return _cache["marche"]
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 9
	g.boite(Vector3(0, -1.0, 0), Vector3(3.4, 1.15, 3.4), PIERRE)
	for x in [-1.4, 1.4]:
		for z in [-1.4, 1.4]:
			g.boite(Vector3(x, 0.15, z), Vector3(0.22, 1.7, 0.22), BOIS)
	g.pyramide(Vector3(0, 1.85, 0), 3.7, 3.7, 1.5, TUILES[0])
	var couleurs := [Color(0.8, 0.25, 0.2), Color(0.25, 0.45, 0.75), Color(0.9, 0.75, 0.25), Color(0.35, 0.6, 0.35)]
	for k in 4:
		var x := -0.75 + (k % 2) * 1.5
		var z := -0.75 + (k / 2) * 1.5
		g.boite(Vector3(x, 0.15, z), Vector3(0.9, 0.55, 0.5), Color(0.6, 0.42, 0.25))
		g.boite(Vector3(x, 0.7, z), Vector3(0.75, 0.18, 0.4), couleurs[k])
	var m := g.fabriquer()
	_cache["marche"] = m
	return m


static func puits() -> ArrayMesh:
	if _cache.has("puits"):
		return _cache["puits"]
	var g := Geo.new()
	g.cylindre(Vector3(0, -0.3, 0), 0.55, 0.85, 8, PIERRE)
	g.boite(Vector3(0.45, 0.5, 0), Vector3(0.1, 1.0, 0.1), BOIS)
	g.boite(Vector3(-0.45, 0.5, 0), Vector3(0.1, 1.0, 0.1), BOIS)
	g.toit_pignon(Vector3(0, 1.45, 0), 1.0, 0.7, 0.45, TUILES[1], BOIS, true, 0.1)
	var m := g.fabriquer()
	_cache["puits"] = m
	return m


## Champ de céréales (couleur selon la culture)
static func champ(variante: int) -> ArrayMesh:
	var cle := "champ_%d" % variante
	if _cache.has(cle):
		return _cache[cle]
	var g := Geo.new()
	var cultures := [Color(0.88, 0.75, 0.35), Color(0.62, 0.72, 0.32), Color(0.8, 0.62, 0.3), Color(0.55, 0.6, 0.3)]
	var c: Color = cultures[variante % cultures.size()]
	g.boite(Vector3(0, -0.6, 0), Vector3(3.8, 0.66, 3.8), Color(0.5, 0.36, 0.22))
	for k in 7:
		var x := -1.6 + k * 0.533
		g.boite(Vector3(x, 0.06, 0), Vector3(0.34, 0.3, 3.5), c.darkened(0.06 * (k % 2)), c.lightened(0.08))
	var m := g.fabriquer()
	_cache[cle] = m
	return m


static func bucheron() -> ArrayMesh:
	if _cache.has("bucheron"):
		return _cache["bucheron"]
	var g := Geo.new()
	_socle(g, 2.4, 2.0)
	g.boite(Vector3(-0.3, 0, -0.3), Vector3(2.2, 1.5, 1.8), Color(0.55, 0.38, 0.24))
	g.toit_pignon(Vector3(-0.3, 1.5, -0.3), 2.2, 1.8, 1.1, Color(0.45, 0.32, 0.2), Color(0.55, 0.38, 0.24), true, 0.3)
	g.boite(Vector3(-0.3, 0, 0.6), Vector3(0.5, 0.95, 0.06), PORTE)
	for k in 3:
		g.boite(Vector3(1.2, k * 0.28, 0.9), Vector3(1.4, 0.26, 0.26), Color(0.62, 0.45, 0.28), Color(0.85, 0.72, 0.5))
		g.boite(Vector3(1.2, k * 0.28, 1.25), Vector3(1.4, 0.26, 0.26), Color(0.58, 0.42, 0.26), Color(0.85, 0.72, 0.5))
	var m := g.fabriquer()
	_cache["bucheron"] = m
	return m


## Charrette tirée par un bœuf, orientée vers +Z
static func charrette() -> ArrayMesh:
	if _cache.has("charrette"):
		return _cache["charrette"]
	var g := Geo.new()
	var pelage := Color(0.55, 0.38, 0.25)
	g.boite(Vector3(0, 0.45, 1.25), Vector3(0.6, 0.6, 1.1), pelage)
	g.boite(Vector3(0, 0.75, 1.95), Vector3(0.4, 0.4, 0.4), pelage.darkened(0.1))
	g.boite(Vector3(0, 0.95, 1.95), Vector3(0.7, 0.08, 0.08), Color(0.9, 0.88, 0.8))
	for x in [-0.2, 0.2]:
		for z in [0.85, 1.6]:
			g.boite(Vector3(x, 0, z), Vector3(0.14, 0.45, 0.14), pelage.darkened(0.2))
	g.boite(Vector3(0, 0.6, 0.45), Vector3(0.08, 0.08, 1.0), BOIS)
	g.boite(Vector3(0, 0.45, -0.3), Vector3(1.05, 0.12, 1.3), Color(0.6, 0.44, 0.28))
	g.boite(Vector3(0.5, 0.57, -0.3), Vector3(0.06, 0.3, 1.3), Color(0.55, 0.4, 0.25))
	g.boite(Vector3(-0.5, 0.57, -0.3), Vector3(0.06, 0.3, 1.3), Color(0.55, 0.4, 0.25))
	g.boite(Vector3(0, 0.57, -0.93), Vector3(1.05, 0.3, 0.06), Color(0.55, 0.4, 0.25))
	g.roue(Vector3(0.6, 0.4, -0.3), 0.4, 0.1, 8, BOIS)
	g.roue(Vector3(-0.6, 0.4, -0.3), 0.4, 0.1, 8, BOIS)
	var m := g.fabriquer()
	_cache["charrette"] = m
	return m


## Caisse de marchandise (posée sur la charrette quand elle est chargée)
static func caisse(couleur: Color) -> ArrayMesh:
	var cle := "caisse_" + couleur.to_html()
	if _cache.has(cle):
		return _cache[cle]
	var g := Geo.new()
	g.boite(Vector3.ZERO, Vector3(0.42, 0.34, 0.42), couleur, couleur.lightened(0.15))
	var m := g.fabriquer()
	_cache[cle] = m
	return m
