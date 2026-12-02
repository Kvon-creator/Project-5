class_name Loadout
extends Node2D
## What the knight has picked up this run: extra lives, abilities, and the
## changes to his shots. Created by Player.gd as a child, so it is wiped with
## the scene on restart - the GDD's "nothing carries over between runs".
##
## NOT IN THE GDD. See Items.gd for the catalogue and the numbers.
##
## Player.gd asks this node four things:
##   shot_pattern()      how many bullets, their spread, damage and fire rate
##   decorate(b)         give one PlayerBullet its properties (pierce, homing...)
##   try_revive()        spend a life instead of dying
##   is_charging_lance() walk slower while the Quill Lance is drawn back
##
## Active abilities run here, each on its own key (Items.ACTIVE_KEYS):
##   E   Blot Bomb          R   Stilled Hourglass
##   F   Sentinel Quill     right-click  Quill Lance (QuillLance.gd)
## The dodge is Dodge.gd; the Shadow Step item only upgrades it.
##
## Passive abilities hang off things the knight already does. _wire() hooks
## them up once the knight's other parts exist:
##   dodge   -> Spilled Inkwell   (Dodge.dodged)
##   graze   -> Echoing Margin, and the Hourglass's double graze (GrazeMeter.grazed)
##   hit     -> Vengeful Vellum   (Player.took_damage)
##   Shockwave -> Reflecting Psalm (Shockwave.fired, before it erases the shots)
##   kill    -> Spatter Ink       (Enemy.died, for every enemy that enters the tree)

signal item_added(id: String)
signal lives_changed(lives: int)
## For the HUD's ability slots. `remaining` is 0 when ready.
signal cooldown_changed(id: String, remaining: float, total: float)
signal revived

const FAMILIAR_SCRIPT := preload("res://scripts/Familiar.gd")
const WARD_SCRIPT := preload("res://scripts/WardPage.gd")
const BOMB_SCRIPT := preload("res://scripts/InkBomb.gd")
const PLAYER_BULLET_SCENE: PackedScene = preload("res://scenes/PlayerBullet.tscn")

## Cooldown length of each active, by id.
const COOLDOWNS := {
	"blot_bomb": Items.BOMB_COOLDOWN_SECONDS,
	"stilled_hourglass": Items.HOURGLASS_COOLDOWN_SECONDS,
	"sentinel_quill": Items.SENTINEL_COOLDOWN_SECONDS,
}

var owned: Array[String] = []
var extra_lives: int = 0

var _cd: Dictionary = {}               # active id -> seconds left
var _wards: Array[Node2D] = []
var _ward_angle: float = 0.0
var _lance: QuillLance
var _still_left: float = 0.0           # Stilled Hourglass running
var _still_tint: CanvasModulate
var _echo_wait: float = 0.0
var _crescendo_t: float = 0.0          # seconds of unbroken firing

@onready var player: Player = get_parent() as Player


func _ready() -> void:
	_wire.call_deferred()


func _exit_tree() -> void:
	# The hourglass must not outlive the knight (restart, or a test's reset).
	if _still_left > 0.0:
		TimeInk.reset()
	if is_instance_valid(_still_tint):
		_still_tint.queue_free()


func has(id: String) -> bool:
	return id in owned


## Pick something up. Consumables act at once and are not kept.
func add_item(id: String) -> void:
	if not Items.exists(id):
		push_warning("Loadout: unknown item %s" % id)
		return
	match Items.kind(id):
		Items.Kind.CONSUMABLE:
			if id == "ink_heart":
				player.heal(Items.HEART_HEAL)
			item_added.emit(id)
			return
		Items.Kind.LIFE:
			extra_lives = mini(extra_lives + 1, Items.MAX_EXTRA_LIVES)
			lives_changed.emit(extra_lives)
	if id not in owned or Items.kind(id) == Items.Kind.LIFE:
		owned.append(id)
	match id:
		"warding_pages":
			_spawn_wards()
		"inkling":
			_spawn_familiar()
		"quill_lance":
			if _lance == null:
				_lance = QuillLance.new()
				_lance.name = "QuillLance"
				add_child(_lance)
	if COOLDOWNS.has(id):
		_cd[id] = 0.0
		cooldown_changed.emit(id, 0.0, COOLDOWNS[id])
	item_added.emit(id)


## Hook the passives onto the rest of the knight. Deferred from _ready, so
## the Dodge, the GrazeMeter and the Shockwave all exist by now.
func _wire() -> void:
	if not is_instance_valid(player):
		return
	player.took_damage.connect(_on_hit)
	if is_instance_valid(player.graze_meter) and player.graze_meter.has_signal("grazed"):
		player.graze_meter.grazed.connect(_on_graze)
	if is_instance_valid(player.shockwave) and player.shockwave.has_signal("fired"):
		player.shockwave.fired.connect(_on_shockwave)
	if player.dodge:
		player.dodge.dodged.connect(_on_dodge)
	get_tree().node_added.connect(_on_node_added)
	for e in get_tree().get_nodes_in_group("enemy"):
		_watch_enemy(e)


# --------------------------------------------------------------------------
# Shots
# --------------------------------------------------------------------------

## {count, spread_deg, damage_scale, fire_scale}. Player.gd multiplies its GDD
## numbers (10 damage, 6 shots/s) by these.
func shot_pattern() -> Dictionary:
	var p := {"count": 1, "spread_deg": 0.0, "damage_scale": 1.0, "fire_scale": 1.0}
	if has("split_nib"):
		p["count"] = Items.SPLIT_SHOTS
		p["spread_deg"] = Items.SPLIT_SPREAD_DEG
		p["damage_scale"] *= Items.SPLIT_DAMAGE_SCALE
	if has("quickened_hand"):
		p["fire_scale"] *= Items.RAPID_FIRE_SCALE
	if has("leaden_nib"):
		p["damage_scale"] *= Items.HEAVY_DAMAGE_SCALE
		p["fire_scale"] *= Items.HEAVY_FIRE_SCALE
	if has("crescendo_nib"):
		p["fire_scale"] *= crescendo_scale()
	return p


## Crescendo Nib: 1.0 when firing starts, CRESCENDO_MAX_SCALE after
## CRESCENDO_RAMP_SECONDS of holding the trigger.
func crescendo_scale() -> float:
	var k := clampf(_crescendo_t / Items.CRESCENDO_RAMP_SECONDS, 0.0, 1.0)
	return lerpf(1.0, Items.CRESCENDO_MAX_SCALE, k)


## Hand one bullet the properties the knight's equipment gives it.
func decorate(bullet: PlayerBullet) -> void:
	if has("bodkin_nib"):
		bullet.pierce = Items.PIERCE_COUNT
	if has("seeking_ink"):
		bullet.homing = true
	if has("mirror_ink"):
		bullet.bounces = Items.RICOCHET_BOUNCES
	if has("ember_ink"):
		bullet.burns = true
	if has("storm_quill"):
		bullet.chains = true
	if has("leaden_nib"):
		bullet.knockback_px = Items.HEAVY_KNOCKBACK_PX
		bullet.size_scale = 1.4


# --------------------------------------------------------------------------
# Extra lives
# --------------------------------------------------------------------------

## Called by Player.take_damage when HP hits 0. True if a life was spent.
func try_revive() -> bool:
	if extra_lives <= 0:
		return false
	extra_lives -= 1
	var i := owned.find("phoenix_seal")
	if i >= 0:
		owned.remove_at(i)
	lives_changed.emit(extra_lives)
	# Clear the bullets that killed him, the way the Shockwave does, so the
	# revive is not an instant second death.
	_erase_shots_near(player.global_position, Items.REVIVE_CLEAR_RADIUS_PX)
	_play_ring(Palette.EMBER, Items.REVIVE_CLEAR_RADIUS_PX)
	revived.emit()
	return true


# --------------------------------------------------------------------------
# Active abilities
# --------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if player == null or player.is_dead:
		return
	if event.is_action_pressed("ability"):
		try_bomb(get_global_mouse_position())
	elif event.is_action_pressed("still_time"):
		try_still_time()
	elif event.is_action_pressed("sentinel"):
		try_sentinel(get_global_mouse_position())


func is_ready(id: String) -> bool:
	return has(id) and float(_cd.get(id, 0.0)) <= 0.0


func _spend(id: String) -> void:
	_cd[id] = COOLDOWNS[id]
	cooldown_changed.emit(id, _cd[id], COOLDOWNS[id])


## Blot Bomb: thrown at `target`, at most BOMB_THROW_MAX_PX away.
func try_bomb(target: Vector2) -> bool:
	if not is_ready("blot_bomb"):
		return false
	_spend("blot_bomb")
	var from := player.global_position + Vector2(0, -14)
	var to := target
	if from.distance_to(to) > Items.BOMB_THROW_MAX_PX:
		to = from + (to - from).normalized() * Items.BOMB_THROW_MAX_PX
	var bomb := Node2D.new()
	bomb.set_script(BOMB_SCRIPT)
	bomb.set("from", from)
	bomb.set("to", to)
	get_tree().current_scene.add_child(bomb)
	return true


## Stilled Hourglass: for HOURGLASS_SECONDS every enemy, and every enemy
## shot, runs at HOURGLASS_ENEMY_SCALE (TimeInk.gd). The world cools a shade
## so it is plain that time is held.
func try_still_time() -> bool:
	if not is_ready("stilled_hourglass"):
		return false
	_spend("stilled_hourglass")
	_still_left = Items.HOURGLASS_SECONDS
	TimeInk.enemy_scale = Items.HOURGLASS_ENEMY_SCALE
	if not is_instance_valid(_still_tint):
		_still_tint = CanvasModulate.new()
		_still_tint.color = Color.WHITE
		get_tree().current_scene.add_child(_still_tint)
	var t := _still_tint.create_tween()
	t.tween_property(_still_tint, "color", Color(0.74, 0.74, 0.86), 0.15)
	_play_ring(Palette.GILT, 220.0)
	return true


func is_time_stilled() -> bool:
	return _still_left > 0.0


func _end_still_time() -> void:
	_still_left = 0.0
	TimeInk.reset()
	if is_instance_valid(_still_tint):
		var t := _still_tint.create_tween()
		t.tween_property(_still_tint, "color", Color.WHITE, 0.25)


## Sentinel Quill: planted at `target`, at most SENTINEL_PLACE_MAX_PX away,
## on the nearest floor the knight could stand on.
func try_sentinel(target: Vector2) -> bool:
	if not is_ready("sentinel_quill"):
		return false
	_spend("sentinel_quill")
	var from := player.global_position
	var at := target
	if from.distance_to(at) > Items.SENTINEL_PLACE_MAX_PX:
		at = from + (at - from).normalized() * Items.SENTINEL_PLACE_MAX_PX
	var room := _room()
	if room:
		at = room._nearest_open_point(at)
	var s := SentinelQuill.new()
	s.position = at
	_host().add_child(s)
	return true


func is_charging_lance() -> bool:
	return _lance != null and _lance.is_charging()


## The Quill Lance node, or null before it is picked up.
func lance() -> QuillLance:
	return _lance


func _physics_process(delta: float) -> void:
	for id in _cd.keys():
		if _cd[id] > 0.0:
			_cd[id] = maxf(0.0, _cd[id] - delta)
			cooldown_changed.emit(id, _cd[id], COOLDOWNS[id])
	if _still_left > 0.0:
		_still_left -= delta
		if _still_left <= 0.0:
			_end_still_time()
	_echo_wait = maxf(0.0, _echo_wait - delta)
	if has("crescendo_nib") and Input.is_action_pressed("shoot") and player and not player.is_dead:
		_crescendo_t += delta
	else:
		_crescendo_t = 0.0
	if not _wards.is_empty():
		_ward_angle += Items.WARD_SPIN_RAD_PER_S * delta
		for i in _wards.size():
			var a := _ward_angle + TAU * i / _wards.size()
			# Flattened orbit, to sit in the 3/4 view.
			_wards[i].position = Vector2(cos(a), sin(a) * 0.7) * Items.WARD_ORBIT_PX + Vector2(0, -16)


# --------------------------------------------------------------------------
# Passive abilities
# --------------------------------------------------------------------------

## Spilled Inkwell: a pool where the dodge began.
func _on_dodge(_dir: Vector2) -> void:
	if not has("spilled_inkwell"):
		return
	var pool := InkPuddle.spill()
	pool.position = player.global_position
	_host().add_child.call_deferred(pool)


## Echoing Margin fires back; the Stilled Hourglass doubles the meter gain.
func _on_graze(at: Vector2) -> void:
	if TimeInk.is_stilled() and has("stilled_hourglass") and player.graze_meter:
		player.graze_meter.add_meter(Items.HOURGLASS_GRAZE_BONUS)
	if not has("echoing_margin") or _echo_wait > 0.0:
		return
	_echo_wait = Items.ECHO_MIN_INTERVAL
	var from := player.global_position + Vector2(0, -14)
	var target := _nearest_enemy(from, 600.0)
	var dir := (target.global_position + Vector2(0, -10) - from).normalized() if target \
			else (from - at).normalized()
	_shoot(from, dir, Items.ECHO_DAMAGE, {"homing": true, "size": 0.7})


## Vengeful Vellum: the shots around him go, and a ring of his own goes out.
func _on_hit(_amount: int) -> void:
	if not has("vengeful_vellum") or player.is_dead:
		return
	var from := player.global_position + Vector2(0, -14)
	_erase_shots_near(player.global_position, Items.VELLUM_CLEAR_RADIUS_PX)
	var offset := randf() * TAU
	for i in Items.VELLUM_SHOTS:
		_shoot(from, Vector2.RIGHT.rotated(offset + TAU * i / Items.VELLUM_SHOTS), Items.VELLUM_DAMAGE, {})
	_play_ring(Palette.PARCHMENT, Items.VELLUM_CLEAR_RADIUS_PX)


## Reflecting Psalm: the Shockwave emits `fired` before it erases the shots
## in its radius, so each one can be turned around first.
func _on_shockwave(at: Vector2) -> void:
	if not has("reflecting_psalm"):
		return
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not (b is Node2D) or b.is_queued_for_deletion():
			continue
		var p := (b as Node2D).global_position
		if p.distance_to(at) > Shockwave.RADIUS_PX:
			continue
		var out := (p - at)
		out = out.normalized() if out.length() > 1.0 else Vector2.RIGHT.rotated(randf() * TAU)
		_shoot(p, out, Items.PSALM_DAMAGE, {"homing": true})


func _on_node_added(n: Node) -> void:
	if n is Enemy:
		_watch_enemy(n)


func _watch_enemy(e: Node) -> void:
	if e is Enemy and not (e as Enemy).died.is_connected(_on_enemy_died):
		(e as Enemy).died.connect(_on_enemy_died)


## Spatter Ink: the foe bursts into droplets that cannot hit it again.
func _on_enemy_died(e: Enemy) -> void:
	if not has("spatter_ink") or not is_instance_valid(e) or player == null or player.is_dead:
		return
	var from := e.global_position + Vector2(0, -12)
	var offset := randf() * TAU
	for i in Items.SPATTER_DROPS:
		_shoot(from, Vector2.RIGHT.rotated(offset + TAU * i / Items.SPATTER_DROPS),
				Items.SPATTER_DAMAGE, {"size": 0.6, "life": Items.SPATTER_RANGE_SECONDS, "ignore": e})


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

## A plain PlayerBullet from an ability (none of the knight's equipment
## applies). Added deferred: most of these fire from inside a physics
## callback (a hit, a graze, a death), where an Area2D cannot join the tree.
func _shoot(from: Vector2, dir: Vector2, damage: int, opts: Dictionary) -> void:
	var b := PLAYER_BULLET_SCENE.instantiate() as PlayerBullet
	b.global_position = from
	b.direction = dir
	b.damage = damage
	b.homing = bool(opts.get("homing", false))
	b.size_scale = float(opts.get("size", 0.85))
	b.life_override = float(opts.get("life", -1.0))
	if opts.has("ignore") and is_instance_valid(opts["ignore"]):
		b.ignore(opts["ignore"])
	get_tree().current_scene.add_child.call_deferred(b)


func _erase_shots_near(at: Vector2, radius: float) -> void:
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if b is Node2D and (b as Node2D).global_position.distance_to(at) <= radius:
			b.queue_free()


func _nearest_enemy(from: Vector2, within: float) -> Enemy:
	var best: Enemy = null
	var best_d := within
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Enemy) or (e as Enemy).hp <= 0:
			continue
		var d := from.distance_to((e as Enemy).global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _room() -> RoomManager:
	var gm := GameManager.instance
	return gm.room if gm and is_instance_valid(gm.room) else null


## Where ability leftovers go: the room's objects, so the next room clears
## them, or the scene if there is no room.
func _host() -> Node:
	var room := _room()
	return room.objects if room else get_tree().current_scene


func _spawn_wards() -> void:
	for i in Items.WARD_COUNT:
		var w := Area2D.new()
		w.set_script(WARD_SCRIPT)
		add_child(w)
		_wards.append(w)


func _spawn_familiar() -> void:
	var f := Node2D.new()
	f.set_script(FAMILIAR_SCRIPT)
	f.set("owner_player", player)
	get_tree().current_scene.add_child.call_deferred(f)
	f.set_deferred("global_position", player.global_position + Vector2(-30, -20))


func _play_ring(colour: Color, radius: float) -> void:
	var ring := Line2D.new()
	ring.width = 3.0
	ring.default_color = colour
	ring.z_index = 6
	for i in 49:
		var a := TAU * i / 48.0
		ring.add_point(Vector2(cos(a), sin(a)))
	get_tree().current_scene.add_child(ring)
	ring.global_position = player.global_position
	ring.scale = Vector2(0.1, 0.1)
	var t := ring.create_tween().set_parallel(true)
	t.tween_property(ring, "scale", Vector2(radius, radius), 0.4) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(ring, "modulate:a", 0.0, 0.5)
	t.chain().tween_callback(ring.queue_free)
