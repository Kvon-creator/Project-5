class_name Training
extends Node
## The tutorial in the Training Hall. NOT IN THE GDD.
##
## GameManager makes one when the knight walks into the hall from the Home
## Base. It walks him through the game one thing at a time, using the real
## mechanics - real enemies (frozen, so they never fight back), real enemy
## shots, a real barrel and a real item - so what he learns here is exactly
## what the dungeon does:
##
##   1 MOVE        walk onto the marker
##   2 FIRE        aim and shoot down three practice snails
##   3 DODGE       dodge twice
##   4 GRAZE       stand on the marker beside a stream of shots; graze six
##   5 SHOCKWAVE   the meter is topped up; press Q
##   6 BARRELS     shoot a lamp-oil barrel beside a pack of snails
##   7 ITEMS       pick up the Blot Bomb and throw it with E
##   8 READY       leave by either side door
##
## The knight cannot die here: below SAFE_HP he is healed to full. He can
## leave whenever he likes; GameManager reloads the base on the way out, so
## nothing from the hall (the bomb, kills, meter) comes with him.

signal step_started(index: int)
signal finished

const SAFE_HP := 50
const STEP_PAUSE_SECONDS := 1.2
const GRAZES_NEEDED := 6
const DODGES_NEEDED := 2
const STREAM_INTERVAL := 0.42
const ENEMY_BULLET_SCENE: PackedScene = preload("res://scenes/EnemyBullet.tscn")

## Where things go, in the hall's floor (the mirrored painted room).
const MOVE_MARK := Vector2(330, 470)
const TARGETS: Array[Vector2] = [Vector2(780, 360), Vector2(870, 450), Vector2(700, 480)]
const GRAZE_MARK := Vector2(576, 470)
const STREAM_FROM_X := 270.0   # clear of the west door and its caption
const BARREL_AT := Vector2(820, 420)
const BARREL_PACK: Array[Vector2] = [Vector2(880, 390), Vector2(870, 460), Vector2(770, 470)]
const BOMB_TARGET := Vector2(820, 380)

const STEPS := [
	["MOVE", "WASD to walk. Walk onto the gold ring."],
	["AIM AND FIRE", "Aim with the mouse and hold LEFT-CLICK to fire. Shoot down the three practice snails - they won't fight back."],
	["DODGE", "Press SPACE to dodge the way you are walking. For a moment nothing can hurt you, and shots pass right through. Dodge twice."],
	["GRAZE", "Stand on the ring, just under the stream of shots. A shot that passes close without hitting you fills the GRAZE meter (bottom). Graze %d shots; getting hit costs meter." % GRAZES_NEEDED],
	["SHOCKWAVE", "Your meter is full. Press Q: the Shockwave wipes out nearby shots, hurts foes and knocks them back. It spends the whole meter, so you will have to graze again."],
	["THE ROOM FIGHTS TOO", "Shoot the lamp-oil barrel (two hits; the first lights its fuse) to blow up the snails beside it. Foes killed by barrels and traps give double energy. Keep away from the blast yourself."],
	["EQUIPMENT", "Cleared rooms offer two items: walk up to them, press E and choose with 1 or 2. A single drop like this one you just walk over. Take the Blot Bomb, aim at the brute and press E to throw it."],
	["READY", "That's everything. Leave by either side door to return to the Home Base, then take a back door into the dungeon. Nothing from training comes with you."],
]

var step: int = -1
var _gm: GameManager
var _room: RoomManager
var _player: Player
var _hud: Node
var _spawned: Array[Node] = []
var _advancing: bool = false
var _dodges: int = 0
var _grazes: int = 0
var _shockwave_fired: bool = false
var _barrel_blown: bool = false
var _stream: Node2D
var _stream_t: float = 0.0
var _lane_y: float = 0.0


func setup(gm: GameManager) -> void:
	_gm = gm
	_room = gm.room
	_player = gm.player
	_hud = gm.hud
	_player.hp_changed.connect(_on_hp_changed)
	_player.dodge.dodged.connect(func(_d: Vector2) -> void: _dodges += 1)
	(_player.graze_meter as GrazeMeter).grazed.connect(func(_at: Vector2) -> void: _grazes += 1)
	_player.shockwave.fired.connect(func(_at: Vector2) -> void: _shockwave_fired = true)
	_begin(0)


func step_count() -> int:
	return STEPS.size()


## Never let the knight die in the hall.
func _on_hp_changed(hp: int, _max_hp: int) -> void:
	if hp <= SAFE_HP and hp > 0:
		_player.heal.call_deferred(Player.MAX_HP)


func _begin(index: int) -> void:
	_clear_spawned(index)
	step = index
	_advancing = false
	var s: Array = STEPS[index]
	if _hud and _hud.has_method("show_guide"):
		_hud.show_guide(s[0], s[1], "STEP %d / %d" % [index + 1, STEPS.size()])
	match index:
		0:
			_marker(MOVE_MARK)
		1:
			for p in TARGETS:
				_dummy("snail", p)
		2:
			_dodges = 0
		3:
			_grazes = 0
			_marker(GRAZE_MARK)
			_start_stream()
		4:
			_shockwave_fired = false
			(_player.graze_meter as GrazeMeter).add_meter(GrazeMeter.METER_MAX)
			_dummy("snail", _player.global_position + Vector2(100, 20))
			_dummy("snail", _player.global_position + Vector2(-100, 20))
		5:
			_barrel_blown = false
			var barrel := _room.OBJECT_SCENES[0].instantiate() as EnvObject
			barrel.global_position = BARREL_AT
			barrel.detonated.connect(func(_at: Vector2, _r: float) -> void: _barrel_blown = true)
			_room.objects.add_child(barrel)
			_spawned.append(barrel)
			for p in BARREL_PACK:
				_dummy("snail", p)
		6:
			var pickup := ItemPickup.make("blot_bomb")
			pickup.position = _room._nearest_open_point(_player.global_position + Vector2(0, -80))
			_room.objects.add_child(pickup)
			_spawned.append(pickup)
			_dummy("grotesque", BOMB_TARGET)
		7:
			finished.emit()
	step_started.emit(index)


## Is the current step's goal met?
func is_step_done() -> bool:
	match step:
		0:
			return _player.global_position.distance_to(MOVE_MARK) <= 28.0
		1:
			return _alive_dummies() == 0
		2:
			return _dodges >= DODGES_NEEDED
		3:
			return _grazes >= GRAZES_NEEDED
		4:
			return _shockwave_fired
		5:
			return _barrel_blown
		6:
			var lo := _player.loadout
			return lo != null and lo.has("blot_bomb") and not lo.is_ready("blot_bomb")
	return false


func _physics_process(delta: float) -> void:
	if step < 0 or not is_instance_valid(_player):
		return
	if _stream:
		_stream_t -= delta
		if _stream_t <= 0.0:
			_stream_t = STREAM_INTERVAL
			_fire_stream()
	if _advancing or step >= STEPS.size() - 1:
		return
	if is_step_done():
		_advancing = true
		if _hud and _hud.has_method("tick_guide"):
			_hud.tick_guide()
		# A bound method, not a lambda: if the knight walks out during the
		# pause and this node is freed, the connection goes with it.
		get_tree().create_timer(STEP_PAUSE_SECONDS).timeout.connect(_after_pause.bind(step + 1))


func _after_pause(next: int) -> void:
	if step == next - 1:
		_begin(next)


# --------------------------------------------------------------------------
# Props
# --------------------------------------------------------------------------

## A practice foe: a real enemy that never moves, aims or strikes. Put
## straight into the room rather than through RoomManager, so it is not a
## wave, drops no loot and holds no door.
func _dummy(species: String, at: Vector2) -> Enemy:
	var e := _room.ENEMY_SCENE.instantiate() as Enemy
	e.species = species
	e.global_position = _room._nearest_open_point(at)
	_room.enemies.add_child(e)
	e.set_physics_process(false)
	_spawned.append(e)
	return e


func _alive_dummies() -> int:
	var n := 0
	for s in _spawned:
		if is_instance_valid(s) and s is Enemy and (s as Enemy).hp > 0:
			n += 1
	return n


## A gold ring on the floor: stand here.
func _marker(at: Vector2) -> void:
	var ring := Line2D.new()
	ring.width = 3.0
	ring.closed = true
	ring.default_color = Palette.GILT
	for i in 32:
		var a := TAU * i / 32.0
		ring.add_point(Vector2(cos(a) * 26.0, sin(a) * 16.0))
	ring.position = at
	ring.z_index = -3
	_room.objects.add_child(ring)
	_spawned.append(ring)
	var t := ring.create_tween().set_loops()
	t.tween_property(ring, "modulate:a", 0.4, 0.5)
	t.tween_property(ring, "modulate:a", 1.0, 0.5)


## An ink font at the left wall that sends a steady line of shots across the
## hall, just over the head of a knight standing on GRAZE_MARK.
func _start_stream() -> void:
	var hb := _player.get_node_or_null("SpriteHitbox") as SpriteHitbox
	var top_above_feet := -84.0
	if hb:
		top_above_feet = hb.global_rect().position.y - _player.global_position.y
	_lane_y = GRAZE_MARK.y + top_above_feet - 12.0
	_stream = Node2D.new()
	_stream.position = Vector2(STREAM_FROM_X, _lane_y)
	var font := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * 14.0, sin(a) * 9.0))
	font.polygon = pts
	font.color = Palette.INK_BLACK
	_stream.add_child(font)
	var rim := Line2D.new()
	rim.width = 2.0
	rim.closed = true
	rim.default_color = Palette.STONE_SHADOW
	for p in pts:
		rim.add_point(p)
	_stream.add_child(rim)
	_room.objects.add_child(_stream)
	_spawned.append(_stream)
	_stream_t = 0.3


func _fire_stream() -> void:
	var b := ENEMY_BULLET_SCENE.instantiate()
	b.set("direction", Vector2.RIGHT)
	b.global_position = Vector2(STREAM_FROM_X + 16.0, _lane_y)
	get_tree().current_scene.add_child(b)


func _clear_spawned(next: int) -> void:
	# The stream runs on from the graze step into the Shockwave step, so there
	# is something for the Shockwave to wipe out; it stops after that.
	var keep_stream := step == 3 and next == 4
	for s in _spawned:
		if not is_instance_valid(s) or (keep_stream and s == _stream):
			continue
		if s.get_parent():
			s.get_parent().remove_child(s)
		s.queue_free()
	_spawned.clear()
	if keep_stream and is_instance_valid(_stream):
		_spawned.append(_stream)
	else:
		_stream = null
		for b in get_tree().get_nodes_in_group("enemy_bullet"):
			b.queue_free()
