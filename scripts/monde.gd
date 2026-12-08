class_name Monde
extends Node3D
## La carte : relief, rivière, eau, couleurs du sol et forêts.
## Le terrain est une grille de N × N cases de T mètres. Les hauteurs sont
## stockées aux coins des cases ((N+1) × (N+1) valeurs).

const N := 96
const T := 4.0
const NIVEAU_EAU := 0.0

var hauteurs := PackedFloat32Array()
var graine := 1
var alea := RandomNumberGenerator.new()
var maillage_sol: MeshInstance3D
var arbres: Array[MultiMeshInstance3D] = []
## Cases occupées (route, bâtiment…) : 0 = libre
var occupation := PackedByteArray()

var _bruit := FastNoiseLite.new()
var _bruit_foret := FastNoiseLite.new()
var _bruit_couleur := FastNoiseLite.new()


func generer(p_graine: int) -> void:
	graine = p_graine
	alea.seed = graine
	_bruit.seed = graine
	_bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_bruit.frequency = 0.022
	_bruit.fractal_octaves = 5
	_bruit_foret.seed = graine + 7
	_bruit_foret.frequency = 0.05
	_bruit_couleur.seed = graine + 13
	_bruit_couleur.frequency = 0.08
	occupation.resize(N * N)
	occupation.fill(0)
	_calculer_relief()
	_construire_sol()
	_construire_eau()


# ---------------------------------------------------------------- relief

func _calculer_relief() -> void:
	hauteurs.resize((N + 1) * (N + 1))
	# Tracé de la rivière : elle traverse la carte du nord au sud en serpentant
	var depart := alea.randf_range(N * 0.3, N * 0.7)
	var phase := alea.randf() * TAU
	var montagne := Vector2(alea.randf_range(0.15, 0.85) * N, alea.randf_range(0.1, 0.3) * N)
	if alea.randf() < 0.5:
		montagne.y = N - montagne.y
	for i in N + 1:
		for j in N + 1:
			var n := _bruit.get_noise_2d(i, j)
			var h := 2.2 + n * 9.0
			# Massif montagneux d'un côté de la carte
			var dm := Vector2(i, j).distance_to(montagne) / (N * 0.35)
			h += maxf(0.0, 1.0 - dm) * 14.0 * (0.7 + 0.3 * _bruit.get_noise_2d(i * 3.0, j * 3.0))
			# Plaines plus douces : on écrase les petites hauteurs
			if h > 0.0 and h < 4.0:
				h = lerpf(h, 1.6 + h * 0.4, 0.5)
			# Rivière
			var rx := depart + sin(j * 0.07 + phase) * N * 0.12 + _bruit.get_noise_2d(50.0, j * 0.6) * 6.0
			var d := absf(i - rx)
			if d < 4.5:
				var lit := -1.6
				var t := smoothstep(1.2, 4.5, d)
				h = lerpf(lit, minf(h, 1.4 + d * 0.5), t)
			# Bord de carte : la terre descend doucement vers la mer
			var bord := minf(minf(i, j), minf(N - i, N - j))
			if bord < 6:
				h = lerpf(-3.0, h, smoothstep(0.0, 6.0, bord))
			hauteurs[i * (N + 1) + j] = snappedf(h, 0.05)


func h_coin(i: int, j: int) -> float:
	i = clampi(i, 0, N)
	j = clampi(j, 0, N)
	return hauteurs[i * (N + 1) + j]


## Position monde du coin (i, j)
func coin(i: int, j: int) -> Vector3:
	return Vector3((i - N * 0.5) * T, h_coin(i, j), (j - N * 0.5) * T)


## Hauteur du sol en un point quelconque (interpolation dans la case)
func hauteur(x: float, z: float) -> float:
	var fi := x / T + N * 0.5
	var fj := z / T + N * 0.5
	var i := clampi(int(floor(fi)), 0, N - 1)
	var j := clampi(int(floor(fj)), 0, N - 1)
	var u := clampf(fi - i, 0.0, 1.0)
	var v := clampf(fj - j, 0.0, 1.0)
	var h00 := h_coin(i, j)
	var h10 := h_coin(i + 1, j)
	var h01 := h_coin(i, j + 1)
	var h11 := h_coin(i + 1, j + 1)
	return lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)


## Centre d'une case, posé sur le sol
func centre_case(i: int, j: int) -> Vector3:
	var x := (i + 0.5 - N * 0.5) * T
	var z := (j + 0.5 - N * 0.5) * T
	return Vector3(x, hauteur(x, z), z)


## Pente d'une case : écart entre le coin le plus haut et le plus bas
func pente(i: int, j: int) -> float:
	var a := h_coin(i, j)
	var b := h_coin(i + 1, j)
	var c := h_coin(i, j + 1)
	var d := h_coin(i + 1, j + 1)
	return maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d))


func case_min(i: int, j: int) -> float:
	return minf(minf(h_coin(i, j), h_coin(i + 1, j)), minf(h_coin(i, j + 1), h_coin(i + 1, j + 1)))


func constructible(i: int, j: int) -> bool:
	if i < 1 or j < 1 or i >= N - 1 or j >= N - 1:
		return false
	return occupation[i * N + j] == 0 and case_min(i, j) > 0.25 and pente(i, j) < 1.6


## Aplanit une case (et ses voisines reçoivent les coins partagés).
## Renvoie vrai si le relief a changé (il faudra redessiner le sol).
func aplanir(i: int, j: int) -> bool:
	var m := (h_coin(i, j) + h_coin(i + 1, j) + h_coin(i, j + 1) + h_coin(i + 1, j + 1)) * 0.25
	m = maxf(m, 0.4)
	var change := false
	for di in 2:
		for dj in 2:
			var k := (i + di) * (N + 1) + (j + dj)
			if absf(hauteurs[k] - m) > 0.01:
				change = true
			hauteurs[k] = m
	return change


# ---------------------------------------------------------------- dessin du sol

func _couleur_sol(y: float, raideur: float, x: float, z: float) -> Color:
	var var_c := _bruit_couleur.get_noise_2d(x, z) * 0.06 + alea.randf_range(-0.025, 0.025)
	var c: Color
	if y < -0.3:
		c = Color(0.55, 0.5, 0.38)            # fond de rivière
	elif y < 0.55:
		c = Color(0.74, 0.66, 0.46)           # sable des berges
	elif raideur > 0.42:
		c = Color(0.55, 0.53, 0.5)            # roche
	elif y > 17.0:
		c = Color(0.95, 0.96, 0.98)           # neige
	elif y > 12.0:
		c = Color(0.5, 0.56, 0.38)            # alpages
	else:
		var f := _bruit_foret.get_noise_2d(x * 0.25, z * 0.25)
		c = Color(0.36, 0.55, 0.22).lerp(Color(0.26, 0.44, 0.18), clampf(f + 0.5, 0.0, 1.0))
	return Color(clampf(c.r + var_c, 0, 1), clampf(c.g + var_c, 0, 1), clampf(c.b + var_c * 0.5, 0, 1))


func _construire_sol() -> void:
	var g := Geo.new()
	for i in N:
		for j in N:
			var a := coin(i, j)
			var b := coin(i + 1, j)
			var c := coin(i + 1, j + 1)
			var d := coin(i, j + 1)
			# On coupe la case selon la diagonale la plus naturelle
			if absf(a.y - c.y) < absf(b.y - d.y):
				_tri_sol(g, a, b, c, i, j)
				_tri_sol(g, a, c, d, i, j)
			else:
				_tri_sol(g, a, b, d, i, j)
				_tri_sol(g, b, c, d, i, j)
	if maillage_sol == null:
		maillage_sol = MeshInstance3D.new()
		maillage_sol.name = "Sol"
		add_child(maillage_sol)
	maillage_sol.mesh = g.fabriquer()


func _tri_sol(g: Geo, a: Vector3, b: Vector3, c: Vector3, i: int, j: int) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0:
		n = -n
	var y := (a.y + b.y + c.y) / 3.0
	g.tri(a, b, c, _couleur_sol(y, 1.0 - n.y, i, j), Vector3.UP)


func reconstruire_sol() -> void:
	alea.seed = graine
	_construire_sol()


func _construire_eau() -> void:
	var eau := MeshInstance3D.new()
	eau.name = "Eau"
	var plan := PlaneMesh.new()
	plan.size = Vector2(N * T + 1200.0, N * T + 1200.0)
	eau.mesh = plan
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.36, 0.55, 0.82)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.12
	m.metallic = 0.15
	m.metallic_specular = 0.8
	eau.material_override = m
	eau.position.y = NIVEAU_EAU
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eau)


# ---------------------------------------------------------------- forêts

func planter_forets() -> void:
	# Modèles d'arbres du pack Quaternius (CC0) : [maillage, transformation de base]
	# Feuillus ronds dessinés par le code (les arbres du pack ont une forme d'acacia)
	var feuillu := [_modele_feuillu(), Transform3D.IDENTITY]
	var feuillu2 := [_modele_feuillu2(), Transform3D.IDENTITY]
	var sapin := Ressources.maillage_simple(Ressources.NATURE + "resource-pinetree.glb", 2.2)
	var buisson := [_modele_buisson(), Transform3D.IDENTITY]
	var listes := [[], [], [], []]
	for i in range(2, N - 2):
		for j in range(2, N - 2):
			if occupation[i * N + j] != 0:
				continue
			var y := case_min(i, j)
			if y < 0.7 or pente(i, j) > 3.0 or y > 16.0:
				continue
			var f := _bruit_foret.get_noise_2d(i, j)
			var nb := 0
			if f > 0.12:
				nb = 3 + int((f - 0.12) * 10.0)
			elif alea.randf() < 0.06:
				nb = 1
			for k in mini(nb, 5):
				var x := (i + alea.randf_range(0.1, 0.9) - N * 0.5) * T
				var z := (j + alea.randf_range(0.1, 0.9) - N * 0.5) * T
				var hy := hauteur(x, z)
				var sorte := 0
				if hy > 8.0 or (f > 0.35 and alea.randf() < 0.5):
					sorte = 1
				elif alea.randf() < 0.18:
					sorte = 2
				elif alea.randf() < 0.4:
					sorte = 3
				var s := alea.randf_range(0.75, 1.3)
				var tr := Transform3D(Basis(Vector3.UP, alea.randf() * TAU).scaled(Vector3(s, s * alea.randf_range(0.9, 1.15), s)), Vector3(x, hy - 0.05, z))
				listes[sorte].append(tr)
	var modeles := [feuillu, sapin, buisson, feuillu2]
	for t in 4:
		if modeles[t][0] == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = modeles[t][0]
		var base: Transform3D = modeles[t][1]
		mm.instance_count = listes[t].size()
		for k in listes[t].size():
			mm.set_instance_transform(k, (listes[t][k] as Transform3D) * base)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = ["Feuillus", "Sapins", "Buissons", "Feuillus2"][t]
		add_child(mmi)
		arbres.append(mmi)


func _modele_feuillu() -> ArrayMesh:
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 3
	g.cylindre(Vector3.ZERO, 0.18, 1.3, 5, Color(0.42, 0.3, 0.2))
	g.boule(Vector3(0, 2.3, 0), Vector3(1.25, 1.2, 1.25), Color(0.36, 0.62, 0.26), 7, 4, r)
	g.boule(Vector3(0.45, 2.9, 0.2), Vector3(0.75, 0.7, 0.75), Color(0.42, 0.68, 0.3), 6, 3, r)
	return g.fabriquer()


func _modele_feuillu2() -> ArrayMesh:
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 11
	g.cylindre(Vector3.ZERO, 0.2, 1.1, 5, Color(0.4, 0.29, 0.2))
	g.boule(Vector3(0, 2.0, 0), Vector3(1.4, 1.0, 1.4), Color(0.48, 0.66, 0.27), 7, 4, r)
	g.boule(Vector3(-0.3, 2.6, -0.2), Vector3(0.9, 0.7, 0.9), Color(0.55, 0.72, 0.3), 6, 3, r)
	return g.fabriquer()


func _modele_sapin() -> ArrayMesh:
	var g := Geo.new()
	g.cylindre(Vector3.ZERO, 0.16, 0.9, 5, Color(0.38, 0.27, 0.18))
	g.cone(Vector3(0, 0.7, 0), 1.15, 1.9, 7, Color(0.2, 0.42, 0.25))
	g.cone(Vector3(0, 1.7, 0), 0.9, 1.6, 7, Color(0.23, 0.47, 0.28), 0.3)
	g.cone(Vector3(0, 2.6, 0), 0.6, 1.3, 7, Color(0.26, 0.52, 0.3), 0.6)
	return g.fabriquer()


func _modele_buisson() -> ArrayMesh:
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = 5
	g.boule(Vector3(0, 0.35, 0), Vector3(0.7, 0.5, 0.7), Color(0.4, 0.6, 0.28), 6, 3, r)
	g.boule(Vector3(0.4, 0.3, 0.3), Vector3(0.4, 0.35, 0.4), Color(0.5, 0.65, 0.3), 5, 3, r)
	return g.fabriquer()


## Retire les arbres posés sur une case (quand on construit dessus)
func degager(i: int, j: int) -> void:
	var x0 := (i - N * 0.5) * T
	var z0 := (j - N * 0.5) * T
	for mmi in arbres:
		var mm := mmi.multimesh
		for k in mm.instance_count:
			var o := mm.get_instance_transform(k).origin
			if o.x >= x0 - 0.6 and o.x <= x0 + T + 0.6 and o.z >= z0 - 0.6 and o.z <= z0 + T + 0.6:
				mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0, -50, 0)))
