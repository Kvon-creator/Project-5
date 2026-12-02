class_name GameManager
extends Node2D
## Run state: Win and lose.
##
## OWNER: K'von Gates, by Nov 18.
## GDD architecture box: "GameManager.gd / Main.tscn, autoload / Win and lose:
## run state, room index 1-8".
## Reads: RoomManager, Player
##        ("Room cleared -> next room; HP 0 -> lose").
##
## A note on "Main.tscn, autoload". In Godot a script cannot be both a scene
## root's script and an autoload singleton - those are two different things.
## The GDD box asks for both, so this resolves it the normal Godot way: the
## script lives on Main.tscn's root (which IS the main scene, so it is always
## present), and exposes a `static var instance` so any script can reach it
## like an autoload, via `GameManager.instance`. Only CombatRewards and
## Palette are true autoloads.
##
## WHAT IS BUILT: scene wiring, the room counter 1-8, advancing when the
## player walks through an open door, the +10 HP room-clear heal, the
## victory and defeat screens, and run reset.

## "Rooms per run 8"
const ROOMS_PER_RUN: int = 8
const BOSS_ROOM: int = 8

signal run_started
signal room_changed(room_index: int)
signal run_won
signal run_lost

static var instance: GameManager

## Where Main.tscn starts (NOT IN THE GDD, which starts at room 1):
##   "base"      the Home Base, outside the run - the game's default
##   "training"  the Training Hall (the tutorial)
##   "run"       room 1, straight in - what the test harnesses use
## A static, so it survives the scene reload that every return to the base
## uses to wipe the slate clean (nothing from training or from a lost run
## comes back with the knight).
static var start_in: String = "base"
## Which door of the Home Base to stand by on arrival ("" for the middle).
static var arrive_by: String = ""

## Which room outside the run the knight is in: "base", "training", or ""
## while a run is on.
var hub: String = ""
var training: Training

signal hub_entered(kind: String)

var room_index: int = 1
var is_run_over: bool = false

## A little camera shake on big hits. Decays on its own; callers just add.
var _shake: float = 0.0
const SHAKE_DECAY_PER_SECOND: float = 22.0


func shake(amount: float) -> void:
	_shake = minf(_shake + amount, 18.0)

@onready var player: Player = $Player
@onready var room: RoomManager = $Room
@onready var hud: CanvasLayer = $HUD
@onready var camera: Camera2D = $Player/Camera

## Equipment and heart drops (not in the GDD; see Items.gd).
var loot: LootDrops


func _ready() -> void:
	instance = self
	Palette.check_no_magenta(self)

	# Built wiring. These are the two links the GDD names for this script, and
	# getting them connected is the scaffold's job even though the handlers
	# are stubs.
	if player:
		player.died.connect(_on_player_died)
	if room:
		room.room_cleared.connect(_on_room_cleared)
		room.door_crossed.connect(_on_door_crossed)
	loot = LootDrops.new()
	loot.name = "LootDrops"
	add_child(loot)
	loot.setup(room, player)

	var where := start_in
	start_in = "base"   # whatever happens next, a reload comes back to the base
	match where:
		"run":
			start_run()
		"training":
			enter_training()
		_:
			enter_base(arrive_by)
	arrive_by = ""


## The Home Base: no enemies, every door open. The back doors start a run;
## the side doors lead to the Training Hall.
func enter_base(near_door: String = "") -> void:
	is_run_over = false
	room_index = 0
	hub = "base"
	CombatRewards.reset_for_new_run()
	TimeInk.reset()
	room.start_hub("base", near_door)
	player.global_position = room.entry_point
	room_changed.emit(room_index)
	hub_entered.emit(hub)


## The Training Hall. The tutorial runs as a child of this node.
func enter_training() -> void:
	is_run_over = false
	room_index = 0
	hub = "training"
	CombatRewards.reset_for_new_run()
	TimeInk.reset()
	room.start_hub("training")
	player.global_position = room.entry_point
	training = Training.new()
	training.name = "Training"
	add_child(training)
	training.setup(self)
	room_changed.emit(room_index)
	hub_entered.emit(hub)


## Back to the Home Base from the training hall: a reload, so the items, HP,
## meter and kills of the tutorial stay behind.
func leave_training(via_door: String) -> void:
	start_in = "base"
	arrive_by = via_door.trim_prefix("Door").to_lower()
	_reload_main.call_deferred()


func _on_door_crossed(door_name: String) -> void:
	match hub:
		"base":
			if door_name.begins_with("DoorNorth"):
				start_run()
			else:
				enter_training()   # nothing to wipe on the way in
		"training":
			leave_training(door_name)
		_:
			_advance_room(door_name)



func start_run() -> void:
	is_run_over = false
	hub = ""
	room_index = 1
	# GDD, Win and lose: "HP, Graze Meter and damage boost reset; nothing
	# carries over between runs."
	CombatRewards.reset_for_new_run()
	TimeInk.reset()   # a static: it would survive the scene reload
	run_started.emit()
	room_changed.emit(room_index)
	room.start_room(room_index)
	# Stand the player on the floor of whichever layout came up.
	player.global_position = room.entry_point


func _process(delta: float) -> void:
	if is_instance_valid(camera):
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - SHAKE_DECAY_PER_SECOND * delta)
			camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		else:
			camera.offset = Vector2.ZERO


## The player walked through `through_door` of a cleared room.
## GDD: "WASD to walk through a door. Crossing the threshold starts the
## room." The new room locks behind them and they come in on the far side.
func _advance_room(through_door: String) -> void:
	if is_run_over or room_index >= ROOMS_PER_RUN:
		return
	room_index += 1
	room_changed.emit(room_index)
	room.start_room(room_index, through_door)
	player.global_position = room.entry_point
	var meter := player.get_node_or_null("GrazeMeter")
	if meter:
		meter.reset_for_new_room()


func _on_room_cleared(_cleared_index: int) -> void:
	if is_run_over:
		return

	# GDD: "Room-clear heal +10 HP, capped at 100 (proposed)".
	player.heal_room_clear()

	if room_index >= BOSS_ROOM:
		win()
		return
	# Otherwise the doors are open now. RoomManager emits `door_crossed`
	# when the player walks through one, and _advance_room takes it from
	# there.


func _on_player_died() -> void:
	lose()


## GDD: "Win: defeat the boss in room 8 (1,200 HP (proposed)). The run ends
## with a victory screen."
func win() -> void:
	if is_run_over:
		return
	is_run_over = true
	room.stop()
	run_won.emit()
	hud.show_end_screen(true)


## GDD: "Lose: player HP reaches 0 in any room. The run ends and the player
## restarts at room 1 with a new random set of layouts and objects."
func lose() -> void:
	if is_run_over:
		return
	is_run_over = true
	room.stop()
	player.is_dead = true
	player.play_death()
	run_lost.emit()
	hud.show_end_screen(false)


## Called by the end screen's button: back to the Home Base, with nothing
## carried over (GDD: "nothing carries over between runs").
func restart() -> void:
	start_in = "base"
	_reload_main()


## A fresh Main. Normally that is reloading the scene; when Main sits inside
## another scene (a test harness), only Main itself is swapped for a new one.
func _reload_main() -> void:
	if get_tree().current_scene == self:
		get_tree().reload_current_scene()
		return
	var parent := get_parent()
	var fresh := (load(scene_file_path) as PackedScene).instantiate()
	parent.remove_child(self)
	if instance == self:
		instance = null
	queue_free()
	parent.add_child(fresh)
