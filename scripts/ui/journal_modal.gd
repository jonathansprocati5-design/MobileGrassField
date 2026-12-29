class_name JournalModal
extends Control

## Modal de Diário de Descobertas exibindo progresso de biomas, estruturas, relíquias e distância.

signal closed

var _body_label: RichTextLabel
var _panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.06, 0.56)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.08
	_panel.anchor_bottom = 0.92
	_panel.offset_left = -280
	_panel.offset_right = 280
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.16, 0.96)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.set_border_width_all(1)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "📖 Diário de Exploração"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	close_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	header.add_child(close_btn)

	_body_label = RichTextLabel.new()
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.bbcode_enabled = true
	_body_label.add_theme_font_size_override("normal_font_size", 15)
	vbox.add_child(_body_label)


func open_journal() -> void:
	var vp_w: float = get_viewport().get_visible_rect().size.x
	var half_w: float = minf(290.0, vp_w * 0.44)
	_panel.offset_left = -half_w
	_panel.offset_right = half_w

	var w: Dictionary = GameState.active_world if GameState != null else {}
	var d_biomes: Array = w.get("discovered_biomes", [])
	var d_pois: Array = w.get("discovered_pois", [])
	var inv: Dictionary = w.get("inventory", {})
	var tools: Dictionary = w.get("tools", {})
	var dist_m: int = int(round(float(w.get("distance_walked", 0.0))))

	var lines: PackedStringArray = PackedStringArray()
	lines.append("[b]Mundo:[/b] %s  (Seed: %s)" % [str(w.get("name", "—")), str(w.get("seed_text", "—"))])
	lines.append("[b]Distância percorrida:[/b] %d m" % dist_m)
	lines.append("[b]Estruturas e cavernas descobertas:[/b] %d" % d_pois.size())
	lines.append("[b]Peixes pescados:[/b] %d   •   [b]Minérios extraídos:[/b] %d" % [int(w.get("fish_caught", 0)), int(w.get("ores_mined", 0))])
	lines.append("[b]Relíquias encontradas:[/b] %d" % int(inv.get("relic", 0)))
	lines.append("[b]Ferramentas:[/b] Picareta Nv.%d  •  Pá Nv.%d  •  Vara Nv.%d" % [
		int(tools.get("pickaxe_tier", 1)),
		int(tools.get("shovel_tier", 1)),
		int(tools.get("rod_tier", 1)),
	])
	lines.append("\n[b]Biomas (%d/%d):[/b]" % [d_biomes.size(), WorldGenerator.BIOME_COUNT])
	for i in range(WorldGenerator.BIOME_COUNT):
		var mark: String = "✅" if d_biomes.has(i) else "⬜"
		lines.append("%s  %s" % [mark, WorldGenerator.get_biome_name(i)])
	lines.append("\n[b]Construções (slot 🔨 Construir):[/b]")
	lines.append("🛠 Bancada de Trabalho: 3 Madeira + 1 Pedra")
	lines.append("🔥 Fornalha: 4 Pedra + 1 Madeira")
	lines.append("🏮 Tocha: 1 Tocha (ou 1 Madeira + 1 Carvão)")
	lines.append("🔥 Fogueira: 2 Madeira + 1 Pedra")
	lines.append("⛺ Barraca (Respawn): 3 Madeira + 1 Flor")
	lines.append("🌉 Ponte: 3 Madeira + 1 Pedra")
	lines.append("\n[b]Dicas de Aventura:[/b]")
	lines.append("• [b]Pesca (🎣):[/b] olhe para um rio/lago, lance a boia e toque em PUXAR quando o indicador estiver na zona verde!")
	lines.append("• [b]Cavernas e Ravinas (⛏):[/b] siga os pontos ciano no minimapa/bússola para achar cavernas com ferro, ouro e cristais, ou use Escavar para cavar crateras no solo.")
	lines.append("• [b]Bancada & Fornalha:[/b] também existem prontas nas Vilas e Acampamentos da Floresta!")

	_body_label.text = "\n".join(lines)
	visible = true
