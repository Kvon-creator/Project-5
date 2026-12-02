extends Node
## Checks the second wave of items (Dec 2026) and the new room obstacles.
## Not part of the game.
##
##   godot --headless --path . res://tests/AbilitiesTest.tscn
##
## Same harness as ItemsTest: each case starts from an empty loadout on open
## floor with the room's own waves stopped, gives the knight one item, and
## measures what it does. The last section loads the new layouts and checks
## their ink pools, geysers and fixture kinds. Exits 0 only if all hold.

var _gm: GameManager
var _room: RoomManager
var _player: Player
var _passed := 0
var _failed := 0
var _c: Vector2          # open floor centre


func _ready() -> void:
	Engine.time_scale = 2.0
	Engine.physics_ticks_per_second = 120
	Engine.max_physics_steps_per_frame = 32
	GameManager.start_in = "run"   # straight into room 1, past the Home Base
	add_child(load("res://scenes/Main.tscn").instantiate())
	_gm = GameManager.instance
	_room = _gm.room
	_player = _gm.player
	_run.call_deferred()


func _check(rule: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("[%s] %s%s" % ["PASS" if ok else "FAIL", rule, ("  (" + detail + ")") if detail != "" else ""])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(s: float) -> void:
	await _frames(int(ceil(s * Engine.physics_ticks_per_second / Engine.time_scale)))


func _reset() -> void:
	_room.stop()
	for group in ["enemy", "enemy_bullet", "player_bullet", "item_pickup", "familiar",
			"env_object", "sentinel"]:
		for n in get_tree().get_nodes_in_group(group):
			n.get_parent().remove_child(n)
			n.queue_free()
	for n in get_tree().get_nodes_in_group("ink_puddle"):
		if (n as InkPuddle).from_player:
			n.get_parent().remove_child(n)
			n.queue_free()
	_room.enemies_alive = 0
	if _player.loadout:
		_player.remove_child(_player.loadout)
		_player.loadout.queue_free()
	_player.loadout = Loadout.new()
	_player.add_child(_player.loadout)
	_player.hp = Player.MAX_HP
	_player.is_dead = false
	_player.is_invulnerable = false
	_player.set("_hit_timer", 0.0)
	_player.set("_slow_timer", 0.0)
	_player.global_position = _c
	_player.aim_direction = Vector2.RIGHT
	(_player.graze_meter as GrazeMeter).add_meter(-GrazeMeter.METER_MAX)
	await _frames(3)


func _dummy(species: String, at: Vector2, frozen: bool = true) -> Enemy:
	var e := _room.ENEMY_SCENE.instantiate() as Enemy
	e.species = species
	e.global_position = at
	_room.enemies.add_child(e)
	if frozen:
		e.set_physics_process(false)
	return e


func _enemy_shot(at: Vector2, dir: Vector2) -> EnemyBullet:
	var b := load("res://scenes/EnemyBullet.tscn").instantiate() as EnemyBullet
	b.direction = dir
	b.global_position = at
	get_tree().current_scene.add_child(b)
	return b


func _new_player_shots(before: Array) -> Array[PlayerBullet]:
	var out: Array[PlayerBullet] = []
	for b in get_tree().get_nodes_in_group("player_bullet"):
		if b not in before and not b.is_queued_for_deletion():
			out.append(b as PlayerBullet)
	return out


func _layout_named(n: String) -> int:
	for i in RoomLayouts.count():
		if str(RoomLayouts.entry(i).get("name", "")) == n:
			return i
	return -1


func _run() -> void:
	for i in RoomLayouts.count():
		var e := RoomLayouts.entry(i)
		if (e.get("fixtures", []) as Array).is_empty() and not e.get("boss", false) \
				and not e.get("standin", false) and not e.has("ink_pools") and not e.has("geysers"):
			_room.load_layout(i, false)
			break
	_c = _room._nearest_open_point(_room.floor_centre())
	_room.bake_navigation()

	await _hourglass()
	await _lance()
	await _sentinel()
	await _spilled_inkwell()
	await _echo_and_vellum()
	await _psalm()
	await _spatter_and_crescendo()
	await _rooms()
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# --------------------------------------------------------------------------

func _hourglass() -> void:
	await _reset()
	var lo := _player.loadout
	_check("Stilled Hourglass does nothing until picked up", not lo.try_still_time())
	# The HUD wired itself to the knight's first loadout; _reset made a new one.
	lo.item_added.connect(_gm.hud._on_item_added)
	lo.add_item("stilled_hourglass")
	var slot: Dictionary = _gm.hud.get("_ability_slots").get("stilled_hourglass", {})
	_check("it gets an ability slot on R", not slot.is_empty() and (slot["key"] as Label).text == "R")
	var shot := _enemy_shot(_c + Vector2(-300, -150), Vector2.RIGHT)
	await _frames(2)
	var p0 := shot.global_position
	_check("R stills time", lo.try_still_time() and TimeInk.enemy_scale == Items.HOURGLASS_ENEMY_SCALE)
	_check("only once per cooldown", not lo.try_still_time())
	await _seconds(0.5)
	var moved := shot.global_position.distance_to(p0)
	var full := EnemyBullet.SPEED_PX_PER_SECOND * 0.5
	_check("enemy shots crawl at 30%", moved > full * 0.2 and moved < full * 0.4, "%.0f of %.0f px" % [moved, full])
	var meter := _player.graze_meter as GrazeMeter
	var grazed := _enemy_shot(_c + Vector2(0, 250), Vector2.DOWN)
	meter.register_graze(grazed)
	await _frames(1)
	_check("a graze while stilled pays double", meter.meter == 2 * GrazeMeter.METER_GAIN_PER_GRAZE, str(meter.meter))
	await _seconds(Items.HOURGLASS_SECONDS)
	_check("time runs again after 3 s", TimeInk.enemy_scale == 1.0 and not lo.is_time_stilled())
	_check("and the cooldown is still running", not lo.try_still_time())
	lo.try_still_time()
	lo.set("_cd", {"stilled_hourglass": 0.0})
	lo.try_still_time()
	await _reset()
	_check("losing the loadout mid-still lets time run again", TimeInk.enemy_scale == 1.0)


func _lance() -> void:
	await _reset()
	_check("no Quill Lance before it is picked up", _player.loadout.lance() == null)
	_player.loadout.add_item("quill_lance")
	await _frames(2)
	var lance := _player.loadout.lance()
	_check("damage climbs 20 -> 60 with the charge",
			lance.damage_for(0.0) == Items.LANCE_MIN_DAMAGE and lance.damage_for(1.0) == Items.LANCE_MAX_DAMAGE)
	_check("drawing it back slows the walk", lance.start_charge()
			and is_equal_approx(_player.move_scale(), Items.LANCE_CHARGE_MOVE_SCALE))
	await _seconds(Items.LANCE_CHARGE_SECONDS + 0.1)
	_check("it reaches full charge", lance.charge_fraction() >= 1.0)
	lance.set("_charging", false)
	lance.cooldown = 0.0
	# Two foes and two shots on the line, one of each off it.
	var line_y := -2.0     # enemy hitboxes sit 12 px above the feet; the lance 14
	var a := _dummy("grotesque", _c + Vector2(120, line_y))
	var b := _dummy("grotesque", _c + Vector2(260, line_y))
	var off := _dummy("grotesque", _c + Vector2(180, 110))
	var s_on := _enemy_shot(_c + Vector2(200, -14), Vector2.LEFT)
	var s_off := _enemy_shot(_c + Vector2(200, 90), Vector2.DOWN)
	await _frames(2)
	var r := lance.fire(_player.global_position + Vector2(0, -14), Vector2.RIGHT, 1.0)
	await _frames(2)
	_check("the lance strikes every foe along it", a.hp == 120 - 60 and b.hp == 120 - 60,
			"hp %d %d" % [a.hp, b.hp])
	_check("and nothing off it", off.hp == 120)
	_check("it erases the shots along it", not is_instance_valid(s_on) and is_instance_valid(s_off),
			str(r))
	_check("then rests for its cooldown", not lance.start_charge())
	await _seconds(Items.LANCE_COOLDOWN_SECONDS + 0.1)
	_check("and can be drawn again after 3 s", lance.start_charge())
	lance.set("_charging", false)


func _sentinel() -> void:
	await _reset()
	_check("Sentinel Quill does nothing until picked up", not _player.loadout.try_sentinel(_c))
	_player.loadout.add_item("sentinel_quill")
	var foe := _dummy("grotesque", _c + Vector2(220, -120))
	_check("F plants it", _player.loadout.try_sentinel(_c + Vector2(0, -40)))
	_check("only once per cooldown", not _player.loadout.try_sentinel(_c + Vector2(0, -40)))
	await _frames(2)
	_check("one quill stands in the room", get_tree().get_nodes_in_group("sentinel").size() == 1)
	await _seconds(2.0)
	_check("it shoots the nearest foe", foe.hp < 120 and (120 - foe.hp) % Items.SENTINEL_DAMAGE == 0,
			"hp %d" % foe.hp)
	await _seconds(Items.SENTINEL_SECONDS)
	_check("and is gone after 7 s", get_tree().get_nodes_in_group("sentinel").is_empty())


func _spilled_inkwell() -> void:
	await _reset()
	_player.loadout.add_item("spilled_inkwell")
	await _frames(2)
	_player.dodge.try_dodge()
	await _frames(2)
	var pool: InkPuddle = null
	for n in get_tree().get_nodes_in_group("ink_puddle"):
		if (n as InkPuddle).from_player:
			pool = n
	_check("Spilled Inkwell: a dodge leaves a pool", pool != null)
	if pool == null:
		return
	var foe := _dummy("grotesque", pool.global_position)
	var outside := _dummy("snail", pool.global_position + Vector2(0, 120))
	await _frames(3)
	_check("foes in it are slowed", foe.move_scale() < 0.5 and is_equal_approx(outside.move_scale(), 1.0),
			"%.2f / %.2f" % [foe.move_scale(), outside.move_scale()])
	await _seconds(1.05)
	_check("and burn", foe.hp == 120 - 2 * Items.SPILL_TICK_DAMAGE and outside.hp == 40, "hp %d" % foe.hp)
	_check("the knight is not slowed by his own ink", is_equal_approx(_player.move_scale(), 1.0))
	await _seconds(Items.SPILL_SECONDS)
	_check("it dries after 3 s", not is_instance_valid(pool))


func _echo_and_vellum() -> void:
	await _reset()
	_player.loadout.add_item("echoing_margin")
	_dummy("snail", _c + Vector2(220, 0))
	await _frames(2)
	var before := get_tree().get_nodes_in_group("player_bullet")
	(_player.graze_meter as GrazeMeter).register_graze(_enemy_shot(_c + Vector2(0, 250), Vector2.DOWN))
	await _frames(2)
	var darts := _new_player_shots(before)
	_check("Echoing Margin: a graze fires one seeking dart", darts.size() == 1
			and darts[0].homing and darts[0].damage == Items.ECHO_DAMAGE)

	await _reset()
	_player.loadout.add_item("vengeful_vellum")
	await _frames(2)
	var near := _enemy_shot(_c + Vector2(70, 0), Vector2.RIGHT)
	var far := _enemy_shot(_c + Vector2(0, 220), Vector2.DOWN)
	await _frames(1)
	before = get_tree().get_nodes_in_group("player_bullet")
	_player.take_damage(10)
	await _frames(2)
	var ring := _new_player_shots(before)
	_check("Vengeful Vellum: a hit bursts into 12 shots", ring.size() == Items.VELLUM_SHOTS, str(ring.size()))
	_check("and erases the shots around him, not the far ones", not is_instance_valid(near) and is_instance_valid(far))


func _psalm() -> void:
	await _reset()
	_player.loadout.add_item("reflecting_psalm")
	await _frames(2)
	var inside: Array = []
	for i in 3:
		inside.append(_enemy_shot(_c + Vector2.RIGHT.rotated(TAU * i / 3.0) * 100.0, Vector2.UP))
	var outside := _enemy_shot(_c + Vector2(0, 250), Vector2.DOWN)
	(_player.graze_meter as GrazeMeter).add_meter(GrazeMeter.METER_MAX)
	await _frames(2)
	var before := get_tree().get_nodes_in_group("player_bullet")
	_check("the Shockwave fires", _player.shockwave.try_fire())
	await _frames(2)
	var made := _new_player_shots(before)
	_check("Reflecting Psalm: each shot it erases comes back as the knight's", made.size() == 3, str(made.size()))
	_check("pointing away from him", made.size() == 3
			and made[0].direction.dot((made[0].global_position - _player.global_position).normalized()) > 0.9)
	_check("shots outside the ring are left alone", is_instance_valid(outside))
	await _seconds(Shockwave.ACTIVATION_SECONDS + 0.1)


func _spatter_and_crescendo() -> void:
	await _reset()
	_player.loadout.add_item("spatter_ink")
	await _frames(2)
	var centre := _c + Vector2(0, -120)
	var doomed := _dummy("snail", centre)
	var ring: Array[Enemy] = []
	for i in 6:
		ring.append(_dummy("snail", centre + Vector2.RIGHT.rotated(TAU * i / 6.0) * 70.0))
	await _frames(2)
	var before := get_tree().get_nodes_in_group("player_bullet")
	doomed.take_damage(40, "player")
	await _frames(2)
	var drops := _new_player_shots(before)
	_check("Spatter Ink: a kill bursts into 6 droplets", drops.size() == Items.SPATTER_DROPS, str(drops.size()))
	await _seconds(0.5)
	var hurt := 0
	for e in ring:
		if e.hp < 40:
			hurt += 1
	_check("which hit the foes around it", hurt >= 2, "%d of 6 hit" % hurt)

	await _reset()
	_player.loadout.add_item("crescendo_nib")
	_check("Crescendo Nib starts at the normal rate", is_equal_approx(_player.loadout.shot_pattern()["fire_scale"], 1.0))
	_player.set_physics_process(false)    # hold the trigger without spraying the room
	Input.action_press("shoot")
	await _seconds(Items.CRESCENDO_RAMP_SECONDS + 0.1)
	_check("and climbs to +70% while the trigger is held",
			is_equal_approx(_player.loadout.shot_pattern()["fire_scale"], Items.CRESCENDO_MAX_SCALE))
	Input.action_release("shoot")
	await _frames(2)
	_check("letting go resets it", is_equal_approx(_player.loadout.shot_pattern()["fire_scale"], 1.0))
	_player.set_physics_process(true)


# --------------------------------------------------------------------------

func _rooms() -> void:
	await _reset()
	var dungeon := 0
	for i in RoomLayouts.count():
		var e := RoomLayouts.entry(i)
		if not e.get("hub", false) and not e.get("training", false):
			dungeon += 1
	_check("the dungeon pool now holds 16 layouts", dungeon == 16, str(dungeon))

	# Flooded Cellar: ink pools slow everyone
	var cellar := _layout_named("room_11")
	_room.load_layout(cellar, false)
	await _frames(3)
	var pools: Array[InkPuddle] = []
	for n in _room.features.get_children():
		if n is InkPuddle:
			pools.append(n)
	_check("Flooded Cellar lays out its 5 ink pools", pools.size() == 5)
	_player.global_position = pools[0].global_position
	await _frames(3)
	_check("wading slows the knight", is_equal_approx(_player.move_scale(), InkPuddle.ROOM_POOL_SLOW))
	var wader := _dummy("snail", pools[1].global_position)
	await _frames(3)
	_check("and the enemies", is_equal_approx(wader.move_scale(), InkPuddle.ROOM_POOL_SLOW))
	_player.global_position = _room._nearest_open_point(_room.floor_centre() + Vector2(0, 160))
	_player.set("_slow_timer", 0.0)
	await _frames(3)

	# Candle Vault: candle fixtures and a geyser
	await _reset()
	_room.load_layout(_layout_named("room_12"), false)
	await _frames(3)
	var candles := 0
	for f in _room.fixtures.get_children():
		if f.get_meta("kind", "") == "candle":
			candles += 1
	_check("Candle Vault stands 6 great candles", candles == 6)
	var vents: Array[InkGeyser] = []
	for n in _room.features.get_children():
		if n is InkGeyser:
			vents.append(n)
	_check("and one ink vent", vents.size() == 1)
	var vent := vents[0]
	_check("nothing spawns on a vent", not _room._is_open_floor(vent.global_position, 10.0))
	var victim := _dummy("snail", vent.global_position + Vector2(10, 0))
	victim.hp = 20
	var bystander := _dummy("snail", vent.global_position + Vector2(0, 90))
	var energy: Array = []
	var on_energy := func(amount: int, env: bool) -> void: energy.append([amount, env])
	CombatRewards.energy_awarded.connect(on_energy)
	_player.global_position = vent.global_position + Vector2(-12, 4)
	await _frames(2)
	vent.erupt()
	await _frames(2)
	CombatRewards.energy_awarded.disconnect(on_energy)
	_check("an eruption hurts the knight on it", _player.hp == 100 - InkGeyser.KNIGHT_DAMAGE, "hp %d" % _player.hp)
	_check("kills the foe on it as a trap kill, for double energy", victim.hp == 0 and [10, true] in energy, str(energy))
	_check("and spares anyone off it", bystander.hp == 40)
	_player.set("_hit_timer", 0.0)
	_player.dodge.set("_cooldown", 0.0)
	_player.dodge.try_dodge()
	_player.global_position = vent.global_position
	vent.erupt()
	await _frames(1)
	_check("a dodge's i-frames ride it out", _player.hp == 100 - InkGeyser.KNIGHT_DAMAGE)
	await _seconds(0.5)
	# the cycle warns before it blows
	var saw_warning := false
	var cycle_erupted := [false]
	vent.erupted.connect(func(_at: Vector2) -> void: cycle_erupted[0] = true)
	_player.global_position = _room._nearest_open_point(_room.floor_centre() + Vector2(0, 200))
	for i in int(ceil(InkGeyser.PERIOD_SECONDS * Engine.physics_ticks_per_second / Engine.time_scale)) + 4:
		await get_tree().physics_frame
		if vent.is_warning():
			saw_warning = true
		if cycle_erupted[0]:
			break
	_check("on its own cycle, it warns, then erupts", saw_warning and cycle_erupted[0])

	# Sunken Rotunda: stacked pillars on the arena
	await _reset()
	_room.load_layout(_layout_named("room_14"), false)
	await _frames(2)
	var stacks := 0
	for f in _room.fixtures.get_children():
		if f.get_meta("kind", "") == "stack" and f.get_child_count() > 3:
			stacks += 1
	_check("Sunken Rotunda raises two tome pillars", stacks == 2)
	_check("its vents and pools are down", _room.features.get_child_count() == 4)

	# A layout without features leaves none behind
	_room.load_layout(_layout_named("room_02"), false)
	await _frames(2)
	_check("changing room clears the last room's features", _room.features.get_child_count() == 0)
