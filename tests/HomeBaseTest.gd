extends Node
## Checks the Home Base and the Training Hall. Not part of the game.
##
##   godot --headless --path . res://tests/HomeBaseTest.tscn
##
## Boots Main the way the game does (into the base), walks through a side
## door into the hall, plays the whole tutorial with the real mechanics,
## leaves, and finally walks through a back door into room 1. Exits 0 only if
## every check holds.

var _gm: GameManager
var _passed := 0
var _failed := 0


func _ready() -> void:
	Engine.time_scale = 2.0
	Engine.physics_ticks_per_second = 120
	Engine.max_physics_steps_per_frame = 32
	GameManager.start_in = "base"
	add_child(load("res://scenes/Main.tscn").instantiate())
	_gm = GameManager.instance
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


## Stand just inside `door` and walk into it until `done` is true (or give up
## after a couple of seconds). Returns whether it happened.
func _walk_through(door_key: String, done: Callable) -> bool:
	var room := _gm.room
	var door := room.doors.get_node_or_null(NodePath("Door" + door_key.capitalize())) as Node2D
	if door == null:
		return false
	var out := room.door_outward(door)
	_gm.player.global_position = door.global_position - out * 30.0
	var action := "move_up"
	if out.x < -0.5:
		action = "move_left"
	elif out.x > 0.5:
		action = "move_right"
	Input.action_press(action)
	var ok := false
	for i in 240:
		await get_tree().physics_frame
		if done.call():
			ok = true
			break
	Input.action_release(action)
	return ok


## Wait (up to `timeout` game seconds) for the tutorial to reach `index`.
func _await_step(t: Training, index: int, timeout: float = 4.0) -> bool:
	var ticks := int(ceil(timeout * Engine.physics_ticks_per_second / Engine.time_scale))
	for i in ticks:
		if not is_instance_valid(t):
			return false
		if t.step == index:
			return true
		await get_tree().physics_frame
	return is_instance_valid(t) and t.step == index


func _run() -> void:
	await _frames(4)
	await _base()
	await _tutorial()
	await _leave_and_start()
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# --------------------------------------------------------------------------

func _base() -> void:
	var room := _gm.room
	_check("the game opens in the Home Base", _gm.hub == "base" and _gm.room_index == 0
			and room.state == RoomManager.State.HUB, "hub '%s' state %d" % [_gm.hub, room.state])
	_check("its title is the Home Base", room.layout_title == "Home Base")
	_check("every door stands open", not room.doors_locked and room.doors.get_child_count() == 4)
	var captions: Array[String] = []
	for d in room.doors.get_children():
		var c := d.get_node_or_null("Caption") as Label
		if c:
			captions.append(c.text)
	_check("each door says where it goes", captions.count("THE DUNGEON") == 2
			and captions.count("TRAINING HALL") == 2, str(captions))
	var hud := _gm.hud
	_check("the HUD names the base and puts up its guide",
			(hud.get("room_label") as Label).text == "HOME BASE" and (hud.get("guide") as Control).visible)
	await _seconds(2.5)
	_check("no enemies come", get_tree().get_nodes_in_group("enemy").is_empty()
			and room.state == RoomManager.State.HUB)
	var hub_drawn := false
	for i in 300:
		var e := RoomLayouts.entry(RoomLayouts.draw_unused([]))
		if e.get("hub", false) or e.get("training", false):
			hub_drawn = true
	_check("the dungeon never draws the base or the hall", not hub_drawn)


func _tutorial() -> void:
	var went := await _walk_through("west", func() -> bool: return _gm.hub == "training")
	_check("a side door leads to the Training Hall", went and _gm.room.layout_title == "Training Hall")
	var t := _gm.training
	_check("the tutorial starts at step 1", is_instance_valid(t) and t.step == 0)
	if not is_instance_valid(t):
		return
	var hud := _gm.hud
	_check("the guide shows the step", (hud.get("guide_title") as Label).text == "MOVE"
			and (hud.get("guide_step") as Label).text == "STEP 1 / %d" % t.step_count())
	var player := _gm.player

	# 1 move
	player.global_position = Training.MOVE_MARK
	_check("1 MOVE: standing on the ring passes it", await _await_step(t, 1))

	# 2 fire
	await _frames(2)
	var targets := get_tree().get_nodes_in_group("enemy")
	_check("2 FIRE: three practice snails, standing still", targets.size() == 3
			and not (targets[0] as Node).is_physics_processing())
	var fired := false
	player.global_position = _gm.room._nearest_open_point(Vector2(560, 430))
	for e in targets:
		# aim and fire real shots until each one falls
		for i in 40:
			if not is_instance_valid(e) or (e as Enemy).hp <= 0:
				break
			player.aim_direction = ((e as Enemy).global_position + Vector2(0, -12)
					- (player.global_position + Vector2(0, -14))).normalized()
			player.set_physics_process(false)
			player._fire()
			fired = true
			await _seconds(0.17)
	player.set_physics_process(true)
	_check("shooting them down passes it", fired and await _await_step(t, 2))

	# 3 dodge
	for i in Training.DODGES_NEEDED:
		player.dodge.set("_cooldown", 0.0)
		player.dodge.try_dodge()
		await _seconds(0.4)
	_check("3 DODGE: two dodges pass it", await _await_step(t, 3))

	# 4 graze - for real: stand on the ring under the stream
	player.global_position = Training.GRAZE_MARK
	var hp_before := player.hp
	_check("4 GRAZE: six real grazes from the stream pass it", await _await_step(t, 4, 12.0),
			"grazes so far %d" % t.get("_grazes"))
	_check("standing on the ring, the stream never hits", player.hp == hp_before, "hp %d" % player.hp)

	# 5 shockwave
	var meter := player.graze_meter as GrazeMeter
	_check("5 SHOCKWAVE: the meter is topped up for it", meter.meter == GrazeMeter.METER_MAX)
	player.shockwave.try_fire()
	_check("pressing Q passes it", await _await_step(t, 5, 4.0))
	await _seconds(1.1)    # the Shockwave's own second of invulnerability
	_check("the stream has stopped", get_tree().get_nodes_in_group("enemy_bullet").is_empty())

	# 6 barrel
	var barrel: EnvObject = null
	for o in get_tree().get_nodes_in_group("env_object"):
		barrel = o
	_check("6 BARRELS: a barrel with a pack of snails", barrel != null
			and get_tree().get_nodes_in_group("enemy").size() == 3)
	if barrel:
		player.global_position = _gm.room._nearest_open_point(Vector2(400, 470))
		for i in EnvObject.BARREL_HITS_TO_DETONATE:
			barrel.take_hit("player")
		await _frames(3)
	_check("blowing it passes it", await _await_step(t, 6))

	# 7 item
	await _frames(3)
	var pickups := get_tree().get_nodes_in_group("item_pickup")
	_check("7 EQUIPMENT: a Blot Bomb lies waiting", pickups.size() == 1
			and (pickups[0] as ItemPickup).item_id == "blot_bomb")
	if pickups.size() == 1:
		player.global_position = (pickups[0] as Node2D).global_position
		await _frames(4)
	_check("walking over it takes it", player.loadout.has("blot_bomb"))
	player.loadout.try_bomb(Training.BOMB_TARGET)
	_check("throwing it finishes the lesson", await _await_step(t, 7))

	# never dies here
	for i in 15:
		player.set("_hit_timer", 0.0)
		player.take_damage(10)
		await _frames(2)
	_check("the knight cannot die in the hall", not player.is_dead and player.hp > 0, "hp %d" % player.hp)


func _leave_and_start() -> void:
	var old_id := _gm.get_instance_id()   # the old Main is freed by the trip
	var back := await _walk_through("east", func() -> bool:
		return GameManager.instance != null and GameManager.instance.get_instance_id() != old_id)
	await _frames(4)
	_gm = GameManager.instance
	_check("a side door of the hall leads back to the base", back and _gm.hub == "base")
	_check("arriving by the door that was used", _gm.player.global_position.x > 900.0,
			str(_gm.player.global_position))
	_check("nothing from training comes along", not _gm.player.loadout.has("blot_bomb")
			and _gm.player.hp == Player.MAX_HP and (_gm.player.graze_meter as GrazeMeter).meter == 0)
	var went := await _walk_through("north", func() -> bool: return _gm.hub == "" and _gm.room_index == 1)
	_check("a back door of the base starts the run at room 1", went)
	await _seconds(2.0)
	_check("and room 1 fights: doors locked, enemies in", _gm.room.doors_locked
			and not get_tree().get_nodes_in_group("enemy").is_empty())
	_check("the HUD shows room 1", (_gm.hud.get("room_label") as Label).text.begins_with("ROOM  1 / 8")
			and not (_gm.hud.get("guide") as Control).visible)
