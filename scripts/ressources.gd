class_name Ressources
extends RefCounted
## Chargement des modèles 3D (.glb) rangés dans assets/.
## Chaque modèle est « normalisé » : centré, posé au sol (y = 0) et mis à l'échelle
## pour tenir dans une emprise donnée (en mètres). On garde en cache les maillages
## et leurs positions pour créer très vite autant de copies que nécessaire.

const BATIMENTS := "res://assets/models/buildings/medieval/rts/"
const NATURE := "res://assets/models/nature/medieval/"
const VEHICULES := "res://assets/models/vehicles/medieval/"
const ANIMAUX := "res://assets/models/animals/medieval/"

static var _cache := {}


## Renvoie {"morceaux": [[Mesh, Transform3D], …], "boite": AABB} pour un fichier .glb
static func lire(chemin: String) -> Dictionary:
	if _cache.has(chemin):
		return _cache[chemin]
	var info := {"morceaux": [], "boite": AABB()}
	var scene := load(chemin) as PackedScene
	if scene == null:
		push_warning("Modèle introuvable : " + chemin)
		_cache[chemin] = info
		return info
	var racine := scene.instantiate()
	var premiere := true
	var boite := AABB()
	for mi in _maillages(racine):
		var t := _transform_relative(mi, racine)
		info["morceaux"].append([mi.mesh, t])
		var b := t * mi.mesh.get_aabb()
		if premiere:
			boite = b
			premiere = false
		else:
			boite = boite.merge(b)
	info["boite"] = boite
	racine.free()
	_cache[chemin] = info
	return info


static func _maillages(n: Node) -> Array[MeshInstance3D]:
	var liste: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		liste.append(n)
	for e in n.get_children():
		liste.append_array(_maillages(e))
	return liste


static func _transform_relative(n: Node3D, racine: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var courant: Node = n
	while courant != null and courant != racine:
		if courant is Node3D:
			t = (courant as Node3D).transform * t
		courant = courant.get_parent()
	return t


## Transformation qui centre le modèle, le pose au sol et le fait tenir dans « emprise » mètres
static func normalisation(chemin: String, emprise: float) -> Transform3D:
	var b: AABB = lire(chemin)["boite"]
	var cote := maxf(maxf(b.size.x, b.size.z), 0.001)
	var s := emprise / cote
	var centre := b.get_center()
	var decalage := Vector3(-centre.x, -b.position.y, -centre.z) * s
	return Transform3D(Basis().scaled(Vector3(s, s, s)), decalage)


## Crée un nœud 3D avec le modèle normalisé
static func creer(chemin: String, emprise: float) -> Node3D:
	var n := Node3D.new()
	var norm := normalisation(chemin, emprise)
	for m in lire(chemin)["morceaux"]:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.transform = norm * (m[1] as Transform3D)
		n.add_child(mi)
	return n


## Premier maillage du modèle et sa transformation normalisée (pour les MultiMesh : arbres…)
static func maillage_simple(chemin: String, emprise: float) -> Array:
	var info := lire(chemin)
	if info["morceaux"].is_empty():
		return [null, Transform3D.IDENTITY]
	var m: Array = info["morceaux"][0]
	return [m[0], normalisation(chemin, emprise) * (m[1] as Transform3D)]
