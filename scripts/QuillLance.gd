class_name QuillLance
extends Node2D
## The Quill Lance: hold right-click to draw it back, release to loose a
## lance of ink along the aim. NOT IN THE GDD; numbers in Items.gd.
##
## Damage climbs from LANCE_MIN_DAMAGE to LANCE_MAX_DAMAGE over
## LANCE_CHARGE_SECONDS. The lance runs until it meets a wall or a tome wall,
## strikes EVERY foe along it once, erases every enemy shot along it, and
## lands one hit on cover (and sets barrels off, like the bomb). While it is
## drawn back the knight walks at LANCE_CHARGE_MOVE_SCALE - the price of the
## big shot is standing in the fire a little longer, which is where the
## grazes are.
##
## A child of Loadout, made when the item is picked up.

signal fired(damage: int, hits: int, erased: int)

const WALL_MASK: int = 32

var cooldown: float = 0.0
var _charging: bool = false
var _charge: float = 0.0
var _guide: Line2D

@onready var loadout: Loadout = get_parent() as Loadout


func _ready() -> void:
	top_level = true          # draws in world space, not offset by the knight
	z_index = 6
	_guide = Line2D.new()
	_guide.width = 2.0
	_guide.default_color = Color(Palette.NIB_TEAL, 0.0)
	add_child(_guide)


func is_charging() -> bool:
	return _charging


## 0..1, how far it is drawn back.
func charge_fraction() -> float:
	return clampf(_charge / Items.LANCE_CHARGE_SECONDS, 0.0, 1.0)


func damage_for(fraction: float) -> int:
	return int(round(lerpf(Items.LANCE_MIN_DAMAGE, Items.LANCE_MAX_DAMAGE, clampf(fraction, 0.0, 1.0))))


func _unhandled_input(event: InputEvent) -> void:
	var p := _player()
	if p == null or p.is_dead:
		return
	if event.is_action_pressed("lance"):
		start_charge()
	elif event.is_action_released("lance"):
		release()


func start_charge() -> bool:
	if cooldown > 0.0 or _charging:
		return false
	_charging = true
	_charge = 0.0
	return true


## Loose it at whatever charge it has. Returns false if it was not drawn.
func release() -> bool:
	if not _charging:
		return false
	_charging = false
	var p := _player()
	if p == null:
		return false
	fire(p.global_position + Vector2(0, -14), p.aim_direction, charge_fraction())
	return true


## The lance itself. Public so tests can fire one without the mouse.
func fire(from: Vector2, dir: Vector2, fraction: float) -> Dictionary:
	dir = dir.normalized()
	cooldown = Items.LANCE_COOLDOWN_SECONDS
	_guide.default_color.a = 0.0
	var to := from + dir * Items.LANCE_LENGTH_PX
	var q := PhysicsRayQueryParameters2D.create(from + dir * 10.0, to, WALL_MASK)
	q.collide_with_areas = false
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		to = hit["position"]
	var dmg := damage_for(fraction)
	var hits := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Enemy) or (e as Enemy).hp <= 0:
			continue
		var at := (e as Enemy).global_position + Vector2(0, -12)
		if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) <= Items.LANCE_HALF_WIDTH_PX:
			(e as Enemy).apply_knockback(dir * 12.0)
			(e as Enemy).take_damage(dmg, "player")
			hits += 1
	var erased := 0
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not (b is Node2D) or b.is_queued_for_deletion():
			continue
		var at := (b as Node2D).global_position
		if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) <= Items.LANCE_ERASE_HALF_WIDTH_PX:
			b.queue_free()
			erased += 1
	for o in get_tree().get_nodes_in_group("env_object"):
		if not (o is EnvObject) or (o as EnvObject).is_spent():
			continue
		var at := (o as EnvObject).global_position
		if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) <= Items.LANCE_HALF_WIDTH_PX + 10.0:
			if (o as EnvObject).kind == EnvObject.Kind.BARREL:
				(o as EnvObject).detonate()
			else:
				(o as EnvObject).take_hit("player")
	_draw_beam(from, to, fraction)
	if GameManager.instance:
		GameManager.instance.shake(2.0 + 4.0 * fraction)
	fired.emit(dmg, hits, erased)
	if loadout:
		loadout.cooldown_changed.emit("quill_lance", cooldown, Items.LANCE_COOLDOWN_SECONDS)
	return {"damage": dmg, "hits": hits, "erased": erased, "to": to}


func _physics_process(delta: float) -> void:
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
		if loadout:
			loadout.cooldown_changed.emit("quill_lance", cooldown, Items.LANCE_COOLDOWN_SECONDS)
	var p := _player()
	if not _charging or p == null:
		_guide.default_color.a = 0.0
		return
	if p.is_dead:
		_charging = false
		return
	_charge += delta
	# The aiming guide: a thin line that lengthens and brightens as it draws.
	var k := charge_fraction()
	var from := p.global_position + Vector2(0, -14)
	_guide.clear_points()
	_guide.add_point(from + p.aim_direction * 16.0)
	_guide.add_point(from + p.aim_direction * (60.0 + 200.0 * k))
	_guide.width = 1.0 + 3.0 * k
	_guide.default_color = Color(Palette.NIB_TEAL, 0.25 + 0.5 * k)
	if k >= 1.0:
		_guide.default_color = Color(Palette.NIB_TEAL.lerp(Palette.PARCHMENT, 0.5), 0.6 + 0.3 * sin(_charge * 30.0))


func _draw_beam(from: Vector2, to: Vector2, fraction: float) -> void:
	var host := get_tree().current_scene
	for layer in [[10.0 + 14.0 * fraction, Color(Palette.NIB_TEAL, 0.55)],
			[3.0 + 4.0 * fraction, Color(Palette.PARCHMENT, 0.95)]]:
		var beam := Line2D.new()
		beam.width = layer[0]
		beam.default_color = layer[1]
		beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
		beam.end_cap_mode = Line2D.LINE_CAP_ROUND
		beam.add_point(from)
		beam.add_point(to)
		beam.z_index = 6
		host.add_child(beam)
		var t := beam.create_tween().set_parallel(true)
		t.tween_property(beam, "width", 0.0, 0.28).set_ease(Tween.EASE_IN)
		t.tween_property(beam, "modulate:a", 0.0, 0.28)
		t.chain().tween_callback(beam.queue_free)


func _player() -> Player:
	return loadout.player if loadout and is_instance_valid(loadout.player) else null
