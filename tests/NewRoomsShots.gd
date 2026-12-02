extends Node
## Visual check for the Dec 2026 layouts and abilities. Not part of the game.
## Run windowed: godot --path . res://tests/NewRoomsShots.tscn
## Saves build/shots/new_<room>.png for each new layout (mid-fight, a vent
## warning, the knight's new toys out), then quits.

const OUT_DIR := "res://build/shots/"
const ROOMS := ["room_11", "room_12", "room_13", "room_14", "room_15", "room_16"]

var _main: GameManager


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	GameManager.start_in = "run"   # straight into room 1, past the Home Base
	_main = load("res://scenes/Main.tscn").instantiate()
	add_child(_main)
	_go.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _go() -> void:
	await _wait(10)
	var room := _main.room
	var player := _main.player
	for id in ["sentinel_quill", "quill_lance", "spilled_inkwell", "warding_pages"]:
		player.loadout.add_item(id)
	for n in ROOMS:
		room.stop()
		for e in room.enemies.get_children():
			e.queue_free()
		for b in get_tree().get_nodes_in_group("enemy_bullet"):
			b.queue_free()
		for o in room.objects.get_children():   # last room's barrels, quills and spills
			room.objects.remove_child(o)
			o.queue_free()
		var idx := -1
		for i in RoomLayouts.count():
			if RoomLayouts.entry(i).get("name", "") == n:
				idx = i
		room.load_layout(idx, false)
		room.place_objects()
		room.bake_navigation()
		player.global_position = room._nearest_open_point(room.floor_centre() + Vector2(0, 90))
		room.lock_and_show(true)
		var pts := room.spawn_points_for(4, player.global_position)
		for i in 4:
			room._spawn_enemy("hare" if i % 2 else "snail", pts[i])
		await _wait(50)
		# a vent about to go, if the room has one
		for v in room.features.get_children():
			if v is InkGeyser:
				v.set("_t", InkGeyser.PERIOD_SECONDS - 0.4)
		player.loadout.set("_cd", {"sentinel_quill": 0.0})
		player.loadout.try_sentinel(player.global_position + Vector2(-140, -60))
		player.dodge.set("_cooldown", 0.0)
		player.dodge.try_dodge()
		await _wait(20)
		var lance := player.loadout.lance()
		lance.cooldown = 0.0
		lance.fire(player.global_position + Vector2(0, -14), Vector2(1, -0.5).normalized(), 1.0)
		await _wait(3)
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(OUT_DIR + "new_%s.png" % n))
		print("saved ", n)
	get_tree().quit()
