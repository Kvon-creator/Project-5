class_name SentinelQuill
extends Node2D
## The Sentinel Quill: F plants a quill upright in a pot of ink at the cursor,
## and for SENTINEL_SECONDS it fires at the nearest foe in range. NOT IN THE
## GDD. Like the Inkling, its shots are plain PlayerBullets: the knight's
## equipment does not apply to them.
##
## Drawn in code - a parchment feather in an ink pot, the nib lit in Nib Teal
## so it reads as the knight's - so there is no scene to regenerate.

const PLAYER_BULLET_SCENE: PackedScene = preload("res://scenes/PlayerBullet.tscn")
const MUZZLE := Vector2(0, -38)

var _life: float = Items.SENTINEL_SECONDS
var _cooldown: float = 0.25
var _quill: Node2D
var _tip: Polygon2D


func _ready() -> void:
	add_to_group("sentinel")
	z_index = 3
	var shadow := Polygon2D.new()
	shadow.polygon = _ellipse(14, 5)
	shadow.color = Color(0, 0, 0, 0.45)
	add_child(shadow)
	var pot := Polygon2D.new()
	pot.polygon = PackedVector2Array([Vector2(-10, 0), Vector2(-8, -12), Vector2(8, -12), Vector2(10, 0)])
	pot.color = Palette.INK_BLACK
	add_child(pot)
	var pot_rim := Line2D.new()
	pot_rim.width = 2.0
	pot_rim.default_color = Palette.GILT
	pot_rim.add_point(Vector2(-9, -12))
	pot_rim.add_point(Vector2(9, -12))
	add_child(pot_rim)
	_quill = Node2D.new()
	_quill.position = Vector2(0, -12)
	add_child(_quill)
	var vane := Polygon2D.new()
	vane.polygon = PackedVector2Array([Vector2(0, 0), Vector2(-7, -14), Vector2(-6, -30),
			Vector2(0, -44), Vector2(5, -28), Vector2(4, -10)])
	vane.color = Palette.PARCHMENT
	_quill.add_child(vane)
	var shaft := Line2D.new()
	shaft.width = 1.5
	shaft.default_color = Palette.INK_VIOLET
	shaft.add_point(Vector2(0, 2))
	shaft.add_point(Vector2(0, -42))
	_quill.add_child(shaft)
	var outline := Line2D.new()
	outline.width = 1.5
	outline.closed = true
	outline.default_color = Palette.INK_BLACK
	for p in vane.polygon:
		outline.add_point(p)
	_quill.add_child(outline)
	_tip = Polygon2D.new()
	_tip.polygon = _ellipse(4, 4)
	_tip.position = MUZZLE + Vector2(0, 12)
	_tip.color = Palette.NIB_TEAL
	_quill.add_child(_tip)
	# planted with a little drop-in
	_quill.position.y -= 30.0
	_quill.modulate.a = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(_quill, "position:y", -12.0, 0.16).set_ease(Tween.EASE_IN)
	t.tween_property(_quill, "modulate:a", 1.0, 0.1)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		set_physics_process(false)
		var t := create_tween()
		t.tween_property(self, "modulate:a", 0.0, 0.3)
		t.tween_callback(queue_free)
		return
	if _life < 1.0:
		modulate.a = 0.4 + 0.6 * absf(sin(_life * 12.0))   # about to go
	_tip.scale = Vector2.ONE * (1.0 + 0.2 * sin(_life * 8.0))
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	var target := _nearest_enemy()
	if target == null:
		return
	_cooldown = Items.SENTINEL_FIRE_INTERVAL
	var from := global_position + MUZZLE
	var b := PLAYER_BULLET_SCENE.instantiate() as PlayerBullet
	b.direction = (target.global_position + Vector2(0, -10) - from).normalized()
	b.damage = Items.SENTINEL_DAMAGE
	b.size_scale = 0.75
	b.global_position = from
	get_tree().current_scene.add_child(b)
	_quill.rotation = clampf(b.direction.x * 0.3, -0.3, 0.3)
	create_tween().tween_property(_quill, "rotation", 0.0, 0.15)


func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d := Items.SENTINEL_RANGE_PX
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Enemy) or (e as Enemy).hp <= 0:
			continue
		var d := global_position.distance_to((e as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts
