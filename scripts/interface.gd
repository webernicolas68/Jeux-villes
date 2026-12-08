class_name Interface
extends CanvasLayer
## Interface tactile : bandeau du haut (écus, date, habitants, vitesse),
## barre d'outils en bas avec sous-menus, fiche d'information et liste des lignes.
## Gros boutons pour les doigts.

signal nouvelle_partie_demandee

var jeu: Jeu
var outils: Outils

var _ecus: Label
var _date: Label
var _pop: Label
var _boutons_vitesse := []
var _sous_barre: HBoxContainer
var _boutons_outils := {}
var _fiche: PanelContainer
var _fiche_texte: RichTextLabel
var _fiche_boutons: HBoxContainer
var _toast: Label
var _toast_temps := 0.0
var _apercu: Label
var _categorie := "regarder"
var _fiche_village := -1
var _fiche_lignes := false
var _theme := Theme.new()


func construire() -> void:
	_preparer_theme()
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme
	add_child(racine)
	_bandeau(racine)
	_barre_outils(racine)
	_creer_fiche(racine)
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 80
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast.add_theme_constant_override("outline_size", 10)
	racine.add_child(_toast)
	_apercu = Label.new()
	_apercu.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_apercu.position.y = 120
	_apercu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_apercu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apercu.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	_apercu.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_apercu.add_theme_constant_override("outline_size", 10)
	racine.add_child(_apercu)
	jeu.change.connect(rafraichir)
	jeu.message.connect(montrer)
	outils.message.connect(montrer)
	outils.apercu.connect(func(t): _apercu.text = t)
	outils.info_case.connect(_info_case)
	rafraichir()


func _preparer_theme() -> void:
	_theme.default_font_size = 20
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.25, 0.19, 0.14, 0.92)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var survol := normal.duplicate() as StyleBoxFlat
	survol.bg_color = Color(0.35, 0.27, 0.19, 0.95)
	var appuye := normal.duplicate() as StyleBoxFlat
	appuye.bg_color = Color(0.82, 0.62, 0.28, 0.98)
	_theme.set_stylebox("normal", "Button", normal)
	_theme.set_stylebox("hover", "Button", survol)
	_theme.set_stylebox("pressed", "Button", appuye)
	_theme.set_stylebox("hover_pressed", "Button", appuye)
	_theme.set_stylebox("disabled", "Button", normal)
	_theme.set_color("font_pressed_color", "Button", Color(0.15, 0.1, 0.05))
	_theme.set_color("font_hover_pressed_color", "Button", Color(0.15, 0.1, 0.05))
	var panneau := StyleBoxFlat.new()
	panneau.bg_color = Color(0.16, 0.12, 0.09, 0.9)
	panneau.set_corner_radius_all(14)
	panneau.content_margin_left = 16
	panneau.content_margin_right = 16
	panneau.content_margin_top = 10
	panneau.content_margin_bottom = 10
	_theme.set_stylebox("panel", "PanelContainer", panneau)


func _bouton(texte: String, action: Callable, bascule := false) -> Button:
	var b := Button.new()
	b.text = texte
	b.custom_minimum_size = Vector2(0, 56)
	b.toggle_mode = bascule
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


# ---------------------------------------------------------------- bandeau du haut

func _bandeau(racine: Control) -> void:
	var haut := PanelContainer.new()
	haut.set_anchors_preset(Control.PRESET_TOP_WIDE)
	racine.add_child(haut)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 22)
	haut.add_child(ligne)
	var titre := Label.new()
	titre.text = "Odyssée des Cités"
	titre.add_theme_font_size_override("font_size", 24)
	titre.add_theme_color_override("font_color", Color(1, 0.86, 0.55))
	ligne.add_child(titre)
	_ecus = Label.new()
	_ecus.add_theme_color_override("font_color", Color(1, 0.85, 0.35))
	ligne.add_child(_ecus)
	_date = Label.new()
	ligne.add_child(_date)
	_pop = Label.new()
	ligne.add_child(_pop)
	var espace := Control.new()
	espace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(espace)
	var textes := ["II", ">", ">>", ">>>"]
	var valeurs := [0, 1, 2, 4]
	for k in 4:
		var v: int = valeurs[k]
		var b := _bouton(textes[k], func(): _vitesse(v), true)
		b.custom_minimum_size = Vector2(58, 48)
		ligne.add_child(b)
		_boutons_vitesse.append(b)
	ligne.add_child(_bouton("Lignes", _ouvrir_lignes))
	ligne.add_child(_bouton("Menu", _ouvrir_menu))


func _vitesse(v: int) -> void:
	jeu.vitesse = v
	rafraichir()


# ---------------------------------------------------------------- barre d'outils

const CATEGORIES := [["regarder", "Regarder"], ["chemins", "Chemins"], ["zones", "Zones"], ["batir", "Bâtir"], ["terrain", "Terrain"], ["lignes", "Lignes"], ["demolir", "Démolir"]]

func _barre_outils(racine: Control) -> void:
	var bas := VBoxContainer.new()
	bas.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bas.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bas.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bas.position.y -= 12
	bas.alignment = BoxContainer.ALIGNMENT_END
	racine.add_child(bas)
	_sous_barre = HBoxContainer.new()
	_sous_barre.alignment = BoxContainer.ALIGNMENT_CENTER
	_sous_barre.add_theme_constant_override("separation", 8)
	bas.add_child(_sous_barre)
	var barre := HBoxContainer.new()
	barre.alignment = BoxContainer.ALIGNMENT_CENTER
	barre.add_theme_constant_override("separation", 8)
	bas.add_child(barre)
	for c in CATEGORIES:
		var cle: String = c[0]
		var b := _bouton(c[1], func(): _choisir_categorie(cle), true)
		b.custom_minimum_size = Vector2(110, 64)
		barre.add_child(b)
		_boutons_outils[cle] = b
	_choisir_categorie("regarder")


func _choisir_categorie(cle: String) -> void:
	_categorie = cle
	for k in _boutons_outils:
		(_boutons_outils[k] as Button).set_pressed_no_signal(k == cle)
	for e in _sous_barre.get_children():
		e.queue_free()
	match cle:
		"regarder":
			outils.choisir("regarder")
		"chemins":
			for s in range(1, 4):
				var sorte := s
				_option("%s (%d)" % [Jeu.CHEMINS[s]["nom"], Jeu.CHEMINS[s]["cout"]], _choisir_chemin.bind(sorte), s == 1)
			outils.sorte_chemin = 1
			outils.choisir("chemin")
			montrer("Glisse le doigt pour tracer un chemin.")
		"zones":
			_option("Habitat", func(): outils.choisir("zone"), true)
			_option("Effacer", func(): outils.choisir("dezone"))
			outils.choisir("zone")
			montrer("Glisse pour délimiter une zone d'habitat : le village y construira ses maisons.")
		"batir":
			var premier := true
			for sorte in Jeu.BATIMENTS:
				var s: String = sorte
				_option("%s (%d)" % [Jeu.BATIMENTS[s]["nom"], Jeu.BATIMENTS[s]["cout"]], _choisir_batiment.bind(s), premier)
				premier = false
			outils.sorte_batiment = "champ"
			outils.choisir("batir")
		"terrain":
			_option("Monter", func(): outils.choisir("monter"), true)
			_option("Baisser", func(): outils.choisir("baisser"))
			_option("Aplanir", func(): outils.choisir("aplanir"))
			outils.choisir("monter")
			montrer("Touche ou glisse sur le terrain (10 écus par case).")
		"lignes":
			outils.choisir("ligne")
		"demolir":
			outils.choisir("demolir")


## Bouton d'option dans la sous-barre (un seul enfoncé à la fois)
func _option(texte: String, action: Callable, actif := false) -> void:
	var b := Button.new()
	b.text = texte
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 52)
	b.set_pressed_no_signal(actif)
	b.pressed.connect(_option_appuyee.bind(b, action))
	_sous_barre.add_child(b)


func _option_appuyee(b: Button, action: Callable) -> void:
	for e in _sous_barre.get_children():
		(e as Button).set_pressed_no_signal(e == b)
	action.call()


func _choisir_chemin(sorte: int) -> void:
	outils.sorte_chemin = sorte
	outils.choisir("chemin")


func _choisir_batiment(sorte: String) -> void:
	outils.sorte_batiment = sorte
	outils.choisir("batir")


# ---------------------------------------------------------------- fiche d'information

func _creer_fiche(racine: Control) -> void:
	_fiche = PanelContainer.new()
	_fiche.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_fiche.offset_left = -430
	_fiche.offset_top = 70
	_fiche.offset_bottom = -170
	_fiche.offset_right = -10
	_fiche.visible = false
	racine.add_child(_fiche)
	var col := VBoxContainer.new()
	_fiche.add_child(col)
	_fiche_texte = RichTextLabel.new()
	_fiche_texte.bbcode_enabled = true
	_fiche_texte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fiche_texte.scroll_active = true
	col.add_child(_fiche_texte)
	_fiche_boutons = HBoxContainer.new()
	_fiche_boutons.add_theme_constant_override("separation", 8)
	col.add_child(_fiche_boutons)


func _fermer_fiche() -> void:
	_fiche.visible = false
	_fiche_village = -1
	_fiche_lignes = false


func _boutons_fiche(liste: Array) -> void:
	for e in _fiche_boutons.get_children():
		e.queue_free()
	for paire in liste:
		_fiche_boutons.add_child(_bouton(paire[0], paire[1]))
	_fiche_boutons.add_child(_bouton("Fermer", _fermer_fiche))


func _info_case(p: Vector2i) -> void:
	if jeu.par_case.has(p):
		var b: Dictionary = jeu.batiments[jeu.par_case[p]]
		if b["sorte"] == "maison":
			_fiche_village = -1
			_fiche_lignes = false
			var v: Dictionary = jeu.villages[b["village"]]
			var t := "[font_size=26][b]%s[/b][/font_size]\nNiveau %d sur 5 · %s\n%d / %d habitants\n\n" % [Jeu.NOMS_NIVEAUX[b["niveau"]], b["niveau"], v["nom"], b["pop"], Jeu.CAPACITE[b["niveau"]]]
			if b["niveau"] < 5:
				t += "[b]Pour monter au niveau %d :[/b]\n" % (b["niveau"] + 1)
				for g in Jeu.MARCHANDISES:
					if Jeu.BESOINS[g][1] <= b["niveau"] + 1:
						t += "· %s\n" % Jeu.NOMS_MARCHANDISES[g]
				if b["niveau"] == 4:
					t += "· un marché et un temple au village\n"
				t += "· une maison presque pleine\n"
			_fiche_texte.text = t
			_boutons_fiche([["Voir le village", func(): _montrer_village(b["village"])]])
			_fiche.visible = true
			return
		_montrer_village(b["village"])
		return
	var v := jeu.village_proche(p, 10.0)
	if v >= 0:
		_montrer_village(v)
	else:
		_fermer_fiche()


func _montrer_village(k: int) -> void:
	_fiche_village = k
	_fiche_lignes = false
	_remplir_village()
	_boutons_fiche([["Foire (200)", _foire.bind(k)], ["Investir (500)", _investir.bind(k)]])
	_fiche.visible = true


func _foire(k: int) -> void:
	montrer_erreur(jeu.organiser_foire(k))
	_remplir_village()


func _investir(k: int) -> void:
	montrer_erreur(jeu.investir(k))
	_remplir_village()


func _remplir_village() -> void:
	if _fiche_village < 0:
		return
	var v: Dictionary = jeu.villages[_fiche_village]
	var niveaux := [0, 0, 0, 0, 0, 0]
	for id in jeu.batiments:
		var b: Dictionary = jeu.batiments[id]
		if b["sorte"] == "maison" and b["village"] == _fiche_village:
			niveaux[b["niveau"]] += 1
	var t := "[font_size=28][b]%s[/b][/font_size]\n%d habitants" % [v["nom"], v["habitants"]]
	if v["foire"] > 0:
		t += "  ·  [color=#ffd36b]Foire en cours (%d mois)[/color]" % v["foire"]
	t += "\nMaisons : "
	for n in range(1, 6):
		if niveaux[n] > 0:
			t += "%d de niv. %d  " % [niveaux[n], n]
	t += "\n\n[b]Marchandises[/b]  (stock · production · consommation par mois)\n"
	for g in Jeu.MARCHANDISES:
		var ratio: float = v["ratio"].get(g, 1.0)
		var couleur := "#9be37a" if ratio >= 0.95 else ("#ffd36b" if ratio >= 0.5 else "#ff7a6b")
		t += "[color=%s]●[/color] %s : %d · +%.1f · -%.1f\n" % [couleur, Jeu.NOMS_MARCHANDISES[g], int(v["stock"][g]), v["prod"].get(g, 0.0), v["conso"].get(g, 0.0)]
	t += "\n[i]Ce qui manque peut venir d'un autre village par une ligne de charrettes.[/i]"
	_fiche_texte.text = t


func _ouvrir_lignes() -> void:
	_fiche_village = -1
	_fiche_lignes = true
	_remplir_lignes()
	_fiche.visible = true


func _remplir_lignes() -> void:
	var t := "[font_size=28][b]Lignes de charrettes[/b][/font_size]\n"
	if jeu.lignes.is_empty():
		t += "\nAucune ligne. Choisis « Lignes » en bas, puis touche deux villages reliés par un chemin."
	for e in _fiche_boutons.get_children():
		e.queue_free()
	var k := 0
	for l in jeu.lignes:
		k += 1
		t += "\n[b]%d. %s ↔ %s[/b]\n%d charrette(s) · %d cases · %d écus gagnés\n" % [k, jeu.villages[l["a"]]["nom"], jeu.villages[l["b"]]["nom"], l["charrettes"].size(), l["chemin"].size(), int(l["recettes"])]
	_fiche_texte.text = t
	var liste := []
	k = 0
	for l in jeu.lignes:
		k += 1
		var ligne: Dictionary = l
		liste.append(["+%d" % k, _plus_charrette.bind(ligne)])
		liste.append(["-%d" % k, _moins_charrette.bind(ligne)])
	_boutons_fiche(liste)


func _plus_charrette(l: Dictionary) -> void:
	montrer_erreur(jeu.ajouter_charrette(l))
	_remplir_lignes()


func _moins_charrette(l: Dictionary) -> void:
	jeu.retirer_charrette(l)
	_remplir_lignes()


func _sauvegarder() -> void:
	jeu.sauvegarder()
	montrer("Partie sauvegardée.")


func _ouvrir_menu() -> void:
	_fiche_village = -1
	_fiche_lignes = false
	_fiche_texte.text = "[font_size=28][b]Menu[/b][/font_size]\n\nLa partie est sauvegardée toute seule chaque minute et quand tu quittes.\n\n[b]Bilan du mois dernier[/b]\nRecettes : %d écus\nDépenses : %d écus" % [int(jeu.bilan_prec["recettes"]), int(jeu.bilan_prec["depenses"])]
	_boutons_fiche([["Sauvegarder", _sauvegarder], ["Nouvelle partie", func(): nouvelle_partie_demandee.emit()]])
	_fiche.visible = true


# ---------------------------------------------------------------- mise à jour

func rafraichir() -> void:
	_ecus.text = "%d écus" % int(jeu.argent)
	_date.text = jeu.date_texte()
	_pop.text = "%d habitants" % jeu.population_totale()
	var valeurs := [0, 1, 2, 4]
	for k in 4:
		(_boutons_vitesse[k] as Button).set_pressed_no_signal(jeu.vitesse == valeurs[k])
	if _fiche.visible:
		if _fiche_village >= 0:
			_remplir_village()


func montrer(texte: String) -> void:
	_toast.text = texte
	_toast.modulate.a = 1.0
	_toast_temps = 4.0


func montrer_erreur(err: String) -> void:
	if err != "":
		montrer(err)


func _process(delta: float) -> void:
	if _toast_temps > 0.0:
		_toast_temps -= delta
		_toast.modulate.a = clampf(_toast_temps, 0.0, 1.0)
