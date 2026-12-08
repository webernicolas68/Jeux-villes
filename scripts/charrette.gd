class_name Charrette
extends Node3D
## Une charrette tirée par un cheval qui fait la navette sur une ligne entre deux villages.
## Elle transporte de vraies marchandises : on voit son chargement (caisses colorées).

const CAPACITE := 8.0

var jeu: Jeu
var ligne: Dictionary
var points: Array[Vector3] = []
var cases: Array = []
var avance := 0.0          # position le long du chemin, en nombre de cases
var sens := 1
var pause := 0.0
var chargement := {}       # marchandise -> quantité
var _caisses: Array[MeshInstance3D] = []


func _ready() -> void:
	# Charrette (Kenney, CC0) tirée par un cheval (Quaternius, CC0)
	add_child(Ressources.creer(Ressources.VEHICULES + "cart.glb", 1.5))
	var cheval := Ressources.creer(Ressources.ANIMAUX + "horse.glb", 2.0)
	cheval.position = Vector3(0, 0, 1.75)
	add_child(cheval)
	var places := [Vector3(-0.2, 0.62, -0.35), Vector3(0.2, 0.62, -0.35), Vector3(-0.2, 0.62, 0.15), Vector3(0.2, 0.62, 0.15)]
	for k in places.size():
		var c := MeshInstance3D.new()
		c.position = places[k]
		c.visible = false
		add_child(c)
		_caisses.append(c)


func definir_chemin(p_cases: Array) -> void:
	cases = p_cases
	points.clear()
	for p in cases:
		var c := jeu.monde.centre_case(p.x, p.y)
		c.y = jeu.hauteur_route(c.x, c.z)
		points.append(c)
	avance = clampf(avance, 0.0, maxf(0.0, points.size() - 1.0))
	visible = points.size() >= 2


## Met à jour les caisses visibles selon le chargement
func _montrer_chargement() -> void:
	var liste := []
	for g in chargement:
		for k in int(ceil(chargement[g] / 2.0)):
			liste.append(g)
	for k in _caisses.size():
		if k < liste.size():
			_caisses[k].mesh = Modeles.caisse(Jeu.COULEURS[liste[k]])
			_caisses[k].visible = true
		else:
			_caisses[k].visible = false


func _process(delta: float) -> void:
	if points.size() < 2 or jeu == null or jeu.vitesse == 0:
		return
	var dt := delta * jeu.vitesse
	if pause > 0.0:
		pause -= dt
		return
	var p: Vector2i = cases[clampi(int(round(avance)), 0, cases.size() - 1)]
	var sorte := maxi(1, jeu.routes[p.x * Monde.N + p.y])
	var vitesse: float = Jeu.CHEMINS[sorte]["vitesse"]
	avance += sens * dt * vitesse / Monde.T
	var dernier := float(points.size() - 1)
	if avance >= dernier:
		avance = dernier
		sens = -1
		pause = 2.0
		jeu.arrivee(self, ligne, ligne["b"], ligne["a"])
		_montrer_chargement()
	elif avance <= 0.0:
		avance = 0.0
		sens = 1
		pause = 2.0
		jeu.arrivee(self, ligne, ligne["a"], ligne["b"])
		_montrer_chargement()
	var i := clampi(int(floor(avance)), 0, points.size() - 2)
	var f := avance - i
	var a := points[i]
	var b := points[i + 1]
	position = a.lerp(b, f)
	var dir := (b - a) * sens
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, dt * 6.0))
		# Roule à droite du chemin
		position += Vector3(-dir.z, 0, dir.x) * 0.55
