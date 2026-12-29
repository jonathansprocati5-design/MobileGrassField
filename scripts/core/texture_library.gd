extends Node

## Singleton autoload que gerencia as 15 texturas procedurais sem emenda do jogo.
## Permite alterar em tempo real a resolução das texturas (Baixa / Média / Alta) nas opções gráficas.
## Nota: intencionalmente sem class_name para não colidir com o singleton TextureLibrary.

signal textures_updated(quality_tier: int)

const TEXTURE_PATHS := {
	"terrain_grass": "res://assets/textures/terrain_grass.png",
	"terrain_sand": "res://assets/textures/terrain_sand.png",
	"terrain_rock": "res://assets/textures/terrain_rock.png",
	"terrain_snow": "res://assets/textures/terrain_snow.png",
	"bark": "res://assets/textures/bark.png",
	"leaf_card": "res://assets/textures/leaf_card.png",
	"pine_needle_card": "res://assets/textures/pine_needle_card.png",
	"palm_frond_card": "res://assets/textures/palm_frond_card.png",
	"falling_leaf": "res://assets/textures/falling_leaf.png",
	"grass_blade": "res://assets/textures/grass_blade.png",
	"wood_planks": "res://assets/textures/wood_planks.png",
	"stone_bricks": "res://assets/textures/stone_bricks.png",
	"roof_shingles": "res://assets/textures/roof_shingles.png",
	"cloth_weave": "res://assets/textures/cloth_weave.png",
	"water_normal": "res://assets/textures/water_normal.png",
	"ore_rock": "res://assets/textures/ore_rock.png",
	"workbench_top": "res://assets/textures/workbench_top.png",
}

const SMALL_TEX_KEYS := ["falling_leaf", "grass_blade"]

var current_quality: int = 2 # 0=Baixa, 1=Média, 2=Alta
var _source_images: Dictionary = {}
var _textures: Dictionary = {}
var _initialized: bool = false


func _ready() -> void:
	_load_sources()
	var init_q: int = 2
	if GameState != null:
		init_q = clampi(int(GameState.settings.get("texture_quality", 2)), 0, 2)
		GameState.settings_changed.connect(_on_settings_changed)
	current_quality = -1
	_initialized = true
	set_quality(init_q)


func _load_sources() -> void:
	_source_images.clear()
	for key in TEXTURE_PATHS.keys():
		var path: String = TEXTURE_PATHS[key]
		var res: Resource = load(path)
		var img: Image = null
		if res is Texture2D:
			img = (res as Texture2D).get_image()
		if img == null:
			img = Image.load_from_file(path)
		if img != null:
			if img.is_compressed():
				img.decompress()
			_source_images[key] = img


func _on_settings_changed() -> void:
	if GameState == null or not _initialized:
		return
	var target_q: int = clampi(int(GameState.settings.get("texture_quality", 2)), 0, 2)
	if target_q != current_quality:
		set_quality(target_q)


func get_quality() -> int:
	return current_quality


func get_tex(key: String) -> Texture2D:
	if _textures.has(key):
		return _textures[key]
	return null


func set_quality(tier: int) -> void:
	var clamped: int = clampi(tier, 0, 2)
	if clamped == current_quality and not _textures.is_empty():
		return
	current_quality = clamped

	var base_dim: int = 64
	if clamped == 1:
		base_dim = 128
	elif clamped == 2:
		base_dim = 256

	for key in _source_images.keys():
		var src: Image = _source_images[key]
		var copy: Image = src.duplicate()
		if copy.is_compressed():
			copy.decompress()
		var target_dim: int = base_dim / 2 if SMALL_TEX_KEYS.has(key) else base_dim
		if copy.get_width() != target_dim or copy.get_height() != target_dim:
			var interp := Image.INTERPOLATE_NEAREST if clamped == 0 else Image.INTERPOLATE_TRILINEAR
			copy.resize(target_dim, target_dim, interp)
		copy.generate_mipmaps()
		var tex := ImageTexture.create_from_image(copy)
		_textures[key] = tex

	textures_updated.emit(current_quality)
