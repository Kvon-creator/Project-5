class_name LootDrops
extends Node
## When equipment and hearts appear. NOT IN THE GDD; numbers in Items.gd.
## Created by GameManager.
##
##   Room cleared (rooms 1-7)  ROOM_CLEAR_CHOICES items side by side at the
##                             room's centre; take one, the rest crumble.
##   Elite killed              ELITE_DROP_CHANCE of one item where it fell.
##   Standard enemy killed     STANDARD_HEART_CHANCE of a Heart of Ink, only
##                             while the knight is hurt.
##
## The GDD's own drop - Combat Rewards' damage shell every 5th kill - is
## separate and unchanged. These come on top of it.

## Off: nothing drops. tests/KvonMechanicsTest turns it off so it checks the
## GDD's rules alone.
var enabled: bool = true

var _next_group: int = 1
var _room: RoomManager
var _player: Player

## The room-clear pair currently offered, so a "press E" prompt and the
## read-then-choose menu below know what to show and what 1/2 resolve to.
const PROMPT_RANGE_PX: float = 90.0
var _active_group: Array[ItemPickup] = []
var _menu_open: bool = false
var _prompt: Label
var _menu: PanelContainer
var _menu_rows: VBoxContainer


func setup(room: RoomManager, player: Player) -> void:
	_room = room
	_player = player
	room.room_cleared.connect(_on_room_cleared)
	room.enemy_spawned.connect(func(e: Enemy) -> void: e.died.connect(_on_enemy_died))
	_build_choice_ui()


func _owned() -> Array:
	return _player.loadout.owned if _player and _player.loadout else []


func _lives() -> int:
	return _player.loadout.extra_lives if _player and _player.loadout else 0


func _on_room_cleared(room_index: int) -> void:
	if not enabled or room_index >= RoomManager.BOSS_ROOM:
		return   # the run is won
	var ids := Items.draw(Items.ROOM_CLEAR_CHOICES, _owned(), _lives())
	if ids.is_empty():
		return
	var centre := _room._nearest_open_point(_room.floor_centre())
	# Only a real choice (2+ items) goes through the E + 1/2 prompt, which
	# requires a pair to read between. If the pool only had one item left to
	# offer, it's a plain solo drop - group 0, taken by walking over it like
	# any other - or it would sit uncollectable forever with no partner to
	# show a menu for.
	var group := 0
	if ids.size() > 1:
		group = _next_group
		_next_group += 1
	var spawned: Array[ItemPickup] = []
	for i in ids.size():
		var offset := (i - (ids.size() - 1) * 0.5) * 90.0
		var at := _room._nearest_open_point(centre + Vector2(offset, 0))
		spawned.append(spawn(ids[i], at, group))
	_active_group = spawned if group != 0 else []


func _on_enemy_died(enemy: Enemy) -> void:
	if not enabled or enemy == null or not is_instance_valid(_player) or _player.is_dead:
		return
	match enemy.tier():
		"elite":
			if randf() < Items.ELITE_DROP_CHANCE:
				var ids := Items.draw(1, _owned(), _lives())
				if not ids.is_empty():
					spawn(ids[0], _clear_spot(enemy.global_position))
		"standard":
			if _player.hp < Player.MAX_HP and randf() < Items.STANDARD_HEART_CHANCE:
				spawn("ink_heart", _clear_spot(enemy.global_position))


func _clear_spot(p: Vector2) -> Vector2:
	return _room._nearest_open_point(p) if is_instance_valid(_room) else p


## Put an item on the floor. Deferred: a death is usually inside a physics
## callback, and an Area2D cannot join the tree then.
func spawn(id: String, at: Vector2, group: int = 0) -> ItemPickup:
	var p := ItemPickup.make(id)
	p.group_id = group
	p.position = at
	var parent: Node = _room.objects if is_instance_valid(_room) else get_tree().current_scene
	parent.add_child.call_deferred(p)
	return p


# --------------------------------------------------------------------------
# Room-clear choice: walk up, press E, read both, press 1 or 2
# --------------------------------------------------------------------------

func _build_choice_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_prompt = Label.new()
	_prompt.text = "Press E to choose"
	_prompt.add_theme_color_override("font_color", Palette.PARCHMENT)
	_prompt.add_theme_color_override("font_outline_color", Palette.INK)
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.add_theme_font_size_override("font_size", 16)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt.offset_top = 170
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	layer.add_child(_prompt)

	_menu = PanelContainer.new()
	_menu.set_anchors_preset(Control.PRESET_CENTER)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.070588, 0.054902, 0.101961, 0.95)
	sb.border_color = Palette.GILT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_menu.add_theme_stylebox_override("panel", sb)
	_menu.visible = false
	_menu_rows = VBoxContainer.new()
	_menu_rows.add_theme_constant_override("separation", 10)
	_menu.add_child(_menu_rows)
	layer.add_child(_menu)


func _process(_delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead:
		_close_menu()
		_prompt.visible = false
		return
	# assign(): filter() hands back an untyped Array, which a typed one refuses.
	_active_group.assign(_active_group.filter(
			func(p: ItemPickup) -> bool: return is_instance_valid(p) and not p.is_taken()))
	if _active_group.size() < 2:
		_close_menu()
		_prompt.visible = false
		return
	var centre := Vector2.ZERO
	for p in _active_group:
		centre += p.global_position
	centre /= _active_group.size()
	var near := _player.global_position.distance_to(centre) <= PROMPT_RANGE_PX
	if not near:
		_close_menu()
	_prompt.visible = near and not _menu_open


func _unhandled_input(event: InputEvent) -> void:
	if _active_group.size() < 2:
		return
	if not _menu_open:
		if _prompt.visible and event.is_action_pressed("ability"):
			_open_menu()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ability"):
		_close_menu()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_1:
			_choose(0)
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_2:
			_choose(1)
			get_viewport().set_input_as_handled()


func _open_menu() -> void:
	_menu_open = true
	_prompt.visible = false
	for c in _menu_rows.get_children():
		c.queue_free()
	for i in _active_group.size():
		var p := _active_group[i]
		var row := Label.new()
		row.text = "[%d]  %s  -  %s" % [i + 1, Items.display_name(p.item_id),
				str(Items.info(p.item_id).get("blurb", ""))]
		row.add_theme_color_override("font_color",
				Items.kind_colour(p.item_id).lerp(Palette.PARCHMENT, 0.4))
		row.add_theme_color_override("font_outline_color", Palette.INK)
		row.add_theme_constant_override("outline_size", 3)
		row.add_theme_font_size_override("font_size", 16)
		_menu_rows.add_child(row)
	_menu.visible = true


func _close_menu() -> void:
	_menu_open = false
	_menu.visible = false


func _choose(index: int) -> void:
	if index >= _active_group.size():
		return
	var chosen := _active_group[index]
	if not is_instance_valid(chosen) or chosen.is_taken() or not is_instance_valid(_player):
		return
	chosen.take(_player)
	_active_group.clear()
	_close_menu()
