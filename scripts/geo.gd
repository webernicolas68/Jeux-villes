class_name Geo
extends RefCounted
## Petit constructeur de géométrie « low-poly » à facettes, avec couleurs par sommet.
## Chaque face a sa propre normale : on obtient le rendu à facettes du style du jeu.
## On donne toujours une direction « extérieure » à chaque face : le constructeur
## remet les sommets dans le bon sens tout seul (Godot affiche les faces en sens horaire).

var st := SurfaceTool.new()
var vide := true

static var _materiau: StandardMaterial3D


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


## Matériau commun à tous les modèles : la couleur vient des sommets.
static func materiau() -> StandardMaterial3D:
	if _materiau == null:
		_materiau = StandardMaterial3D.new()
		_materiau.vertex_color_use_as_albedo = true
		# Les couleurs écrites dans le code sont des couleurs « écran » (sRGB)
		_materiau.vertex_color_is_srgb = true
		_materiau.roughness = 0.95
		_materiau.metallic_specular = 0.2
	return _materiau


## Triangle : « ext » indique de quel côté la face doit être visible.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, ext: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(ext) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	vide = false
	st.set_color(col)
	st.set_normal(n)
	# Ordre horaire pour Godot : a, c, b
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, ext: Vector3) -> void:
	tri(a, b, c, col, ext)
	tri(a, c, d, col, ext)


## Pavé posé au sol : « base » est le centre du dessous.
func boite(base: Vector3, taille: Vector3, col: Color, col_dessus = null) -> void:
	var x0 := base.x - taille.x * 0.5
	var x1 := base.x + taille.x * 0.5
	var z0 := base.z - taille.z * 0.5
	var z1 := base.z + taille.z * 0.5
	var y0 := base.y
	var y1 := base.y + taille.y
	var dessus: Color = col if col_dessus == null else col_dessus
	quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), dessus, Vector3.UP)
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), col, Vector3.BACK)
	quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), col.darkened(0.06), Vector3.FORWARD)
	quad(Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), col.darkened(0.03), Vector3.RIGHT)
	quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), col.darkened(0.09), Vector3.LEFT)


## Toit à deux pans. « le_long_x » : faîtage parallèle à l'axe X.
func toit_pignon(base: Vector3, larg: float, prof: float, haut: float, col: Color, col_pignon: Color, le_long_x: bool, debord := 0.25) -> void:
	var hx := larg * 0.5 + debord
	var hz := prof * 0.5 + debord
	var y0 := base.y
	var y1 := base.y + haut
	var cx := base.x
	var cz := base.z
	if le_long_x:
		var a := Vector3(cx - hx, y0, cz - hz)
		var b := Vector3(cx + hx, y0, cz - hz)
		var c := Vector3(cx + hx, y0, cz + hz)
		var d := Vector3(cx - hx, y0, cz + hz)
		var f0 := Vector3(cx - hx, y1, cz)
		var f1 := Vector3(cx + hx, y1, cz)
		quad(a, b, f1, f0, col.darkened(0.08), Vector3(0, 1, -1))
		quad(d, c, f1, f0, col, Vector3(0, 1, 1))
		# Pignons (triangles des murs), légèrement en retrait du débord
		var gx := larg * 0.5
		tri(Vector3(cx - gx, y0, cz - prof * 0.5), Vector3(cx - gx, y0, cz + prof * 0.5), Vector3(cx - gx, y1 - debord * 0.5, cz), col_pignon.darkened(0.08), Vector3.LEFT)
		tri(Vector3(cx + gx, y0, cz - prof * 0.5), Vector3(cx + gx, y0, cz + prof * 0.5), Vector3(cx + gx, y1 - debord * 0.5, cz), col_pignon, Vector3.RIGHT)
	else:
		var a := Vector3(cx - hx, y0, cz - hz)
		var b := Vector3(cx - hx, y0, cz + hz)
		var c := Vector3(cx + hx, y0, cz + hz)
		var d := Vector3(cx + hx, y0, cz - hz)
		var f0 := Vector3(cx, y1, cz - hz)
		var f1 := Vector3(cx, y1, cz + hz)
		quad(a, b, f1, f0, col.darkened(0.1), Vector3(-1, 1, 0))
		quad(d, c, f1, f0, col, Vector3(1, 1, 0))
		var gz := prof * 0.5
		tri(Vector3(cx - larg * 0.5, y0, cz - gz), Vector3(cx + larg * 0.5, y0, cz - gz), Vector3(cx, y1 - debord * 0.5, cz - gz), col_pignon.darkened(0.06), Vector3.FORWARD)
		tri(Vector3(cx - larg * 0.5, y0, cz + gz), Vector3(cx + larg * 0.5, y0, cz + gz), Vector3(cx, y1 - debord * 0.5, cz + gz), col_pignon, Vector3.BACK)


## Toit en pyramide (tours, petites cabanes).
func pyramide(base: Vector3, larg: float, prof: float, haut: float, col: Color) -> void:
	var hx := larg * 0.5
	var hz := prof * 0.5
	var s := base + Vector3(0, haut, 0)
	var a := base + Vector3(-hx, 0, -hz)
	var b := base + Vector3(hx, 0, -hz)
	var c := base + Vector3(hx, 0, hz)
	var d := base + Vector3(-hx, 0, hz)
	tri(a, b, s, col.darkened(0.08), Vector3(0, 0.5, -1))
	tri(b, c, s, col.darkened(0.03), Vector3(1, 0.5, 0))
	tri(c, d, s, col, Vector3(0, 0.5, 1))
	tri(d, a, s, col.darkened(0.12), Vector3(-1, 0.5, 0))


## Cône (sapins, flèches de clocher).
func cone(base: Vector3, r: float, haut: float, seg: int, col: Color, rot := 0.0) -> void:
	var s := base + Vector3(0, haut, 0)
	for i in seg:
		var a0 := rot + TAU * i / seg
		var a1 := rot + TAU * (i + 1) / seg
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var milieu := Vector3(cos((a0 + a1) * 0.5), 0.4, sin((a0 + a1) * 0.5))
		tri(p0, p1, s, col.darkened(0.05 * (i % 3)), milieu)


## Cylindre sans fond (troncs, tours, roues).
func cylindre(base: Vector3, r: float, haut: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var milieu := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		quad(p0, p1, p1 + Vector3(0, haut, 0), p0 + Vector3(0, haut, 0), col.darkened(0.04 * (i % 2)), milieu)
		tri(base + Vector3(0, haut, 0), p0 + Vector3(0, haut, 0), p1 + Vector3(0, haut, 0), col.lightened(0.05), Vector3.UP)


## Roue verticale (disque épais) dont l'axe est X.
func roue(centre: Vector3, r: float, epais: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(0, cos(a0) * r, sin(a0) * r)
		var p1 := Vector3(0, cos(a1) * r, sin(a1) * r)
		var g := Vector3(-epais * 0.5, 0, 0)
		var dr := Vector3(epais * 0.5, 0, 0)
		quad(centre + p0 + g, centre + p1 + g, centre + p1 + dr, centre + p0 + dr, col, p0 + p1)
		tri(centre + g, centre + p0 + g, centre + p1 + g, col.lightened(0.1), Vector3.LEFT)
		tri(centre + dr, centre + p0 + dr, centre + p1 + dr, col.lightened(0.1), Vector3.RIGHT)


## Boule à facettes (feuillages, buissons).
func boule(centre: Vector3, r: Vector3, col: Color, seg := 6, anneaux := 4, alea: RandomNumberGenerator = null) -> void:
	var pts := []
	for j in anneaux + 1:
		var phi := PI * j / anneaux
		var ligne := []
		for i in seg:
			var th := TAU * i / seg + (0.5 if j % 2 == 1 else 0.0) * TAU / seg
			var k := 1.0
			if alea != null and j > 0 and j < anneaux:
				k = alea.randf_range(0.85, 1.12)
			ligne.append(centre + Vector3(sin(phi) * cos(th) * r.x * k, cos(phi) * r.y * k, sin(phi) * sin(th) * r.z * k))
		pts.append(ligne)
	for j in anneaux:
		for i in seg:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % seg]
			var c: Vector3 = pts[j + 1][(i + 1) % seg]
			var d: Vector3 = pts[j + 1][i]
			var teinte := col.darkened(0.1 * float(j) / anneaux + 0.03 * (i % 2))
			tri(a, b, c, teinte, (a + b + c) / 3.0 - centre)
			tri(a, c, d, teinte, (a + c + d) / 3.0 - centre)


## Termine et renvoie le maillage (avec le matériau commun).
func fabriquer() -> ArrayMesh:
	var m := st.commit()
	if m.get_surface_count() > 0:
		m.surface_set_material(0, materiau())
	return m
