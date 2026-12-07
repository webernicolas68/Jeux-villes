class_name Charrette
extends Node3D
## Une charrette à bœuf qui fait l'aller-retour sur un chemin.
## On voit son chargement : des caisses colorées selon la marchandise.

const COULEURS_MARCHANDISES := [Color(0.9, 0.78, 0.35), Color(0.55, 0.38, 0.22), Color(0.72, 0.72, 0.7), Color(0.95, 0.95, 0.92)]

var points: Array[Vector3] = []
var avance := 0.0          # position le long du chemin, en nombre de cases
var sens := 1
var vitesse := 3.0         # mètres par seconde
var pause := 0.0
var _caisses: Array[MeshInstance3D] = []


func _ready() -> void:
	# Charrette (Kenney, CC0) tirée par un cheval (Quaternius, CC0)
	var cart := Ressources.creer(Ressources.VEHICULES + "cart.glb", 1.5)
	add_child(cart)
	var cheval := Ressources.creer(Ressources.ANIMAUX + "horse.glb", 2.0)
	cheval.position = Vector3(0, 0, 1.75)
	add_child(cheval)
	# Emplacements des caisses sur le plateau
	var places := [Vector3(-0.2, 0.62, -0.35), Vector3(0.2, 0.62, -0.35), Vector3(-0.2, 0.62, 0.15), Vector3(0.2, 0.62, 0.15)]
	for k in places.size():
		var c := MeshInstance3D.new()
		c.mesh = Modeles.caisse(COULEURS_MARCHANDISES[k % COULEURS_MARCHANDISES.size()])
		c.position = places[k]
		add_child(c)
		_caisses.append(c)
	charger(randi_range(1, 4))


## Affiche n caisses (0 = charrette vide)
func charger(n: int) -> void:
	for k in _caisses.size():
		_caisses[k].visible = k < n


func _process(delta: float) -> void:
	if points.size() < 2:
		return
	if pause > 0.0:
		pause -= delta
		return
	avance += sens * delta * vitesse / Monde.T
	var dernier := float(points.size() - 1)
	if avance >= dernier:
		avance = dernier
		sens = -1
		pause = 2.0
		charger(randi_range(0, 4))
	elif avance <= 0.0:
		avance = 0.0
		sens = 1
		pause = 2.0
		charger(randi_range(0, 4))
	var i := clampi(int(floor(avance)), 0, points.size() - 2)
	var f := avance - i
	var a := points[i]
	var b := points[i + 1]
	position = a.lerp(b, f)
	# Roule à droite du chemin
	var dir := (b - a) * sens
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
		var cible_angle := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, cible_angle, minf(1.0, delta * 6.0))
		position += Vector3(dir.z, 0, -dir.x) * -0.55
