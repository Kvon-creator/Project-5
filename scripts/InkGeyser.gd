class_name InkGeyser
extends Node2D
## An ink vent in the floor that erupts on a cycle. Room obstacle, listed per
## layout in layouts.json as "geysers": [[x, y], ...]. NOT IN THE GDD.
##
##   quiet      PERIOD_SECONDS minus the warning, a dark vent in the stone
##   warning    WARN_SECONDS: the vent bubbles and a Blood Rust ring (the
##              palette's trap colour) fills in over the blast area
##   eruption   one hit on everything standing in it, then a column of ink
##
## It hurts both sides. The knight takes KNIGHT_DAMAGE (a dodge's i-frames
## cover it, like any trap). Enemies take ENEMY_DAMAGE as source "trap", so a
## kill pays double energy under the GDD's Environmental Combat rule - luring
## a crowd onto a vent is the point. Enemies do not path around vents; they
## are too busy chasing.

const RADIUS_PX := 54.0
const FLATTEN := 0.62
const PERIOD_SECONDS := 4.5
const WARN_SECONDS := 1.0
const KNIGHT_DAMAGE := 15
const ENEMY_DAMAGE := 30
const KNOCKBACK_PX := 30.0

signal erupted(at: Vector2)

## Seconds into the cycle at the start, so neighbouring vents stagger.
var phase: float = 0.0

var _t: float = 0.0
var _warn: Polygon2D
var _ring: Line2D
var _vent: Polygon2D
var _warning: bool = false


func _ready() -> void:
	add_to_group("ink_geyser")
	z_index = -4
	_t = fposmod(phase, PERIOD_SECONDS)
	# The vent: a cracked stone lip around a well of ink.
	var lip := Polygon2D.new()
	lip.polygon = _ellipse(20.0, 28)
	lip.color = Palette.STONE_SHADOW
	add_child(lip)
	_vent = Polygon2D.new()
	_vent.polygon = _ellipse(14.0, 28)
	_vent.color = Palette.INK_BLACK
	add_child(_vent)
	var crack := Line2D.new()
	crack.width = 1.5
	crack.default_color = Palette.INK_VIOLET
	for p in [Vector2(-30, 4), Vector2(-20, 1), Vector2(20, -3), Vector2(31, -7)]:
		crack.add_point(p)
	add_child(crack)
	# The warning: a disc over the blast area and its rim.
	_warn = Polygon2D.new()
	_warn.polygon = _ellipse(RADIUS_PX, 40)
	_warn.color = Color(Palette.BLOOD_RUST, 0.0)
	add_child(_warn)
	_ring = Line2D.new()
	_ring.width = 2.0
	_ring.closed = true
	_ring.default_color = Color(Palette.BLOOD_RUST, 0.0)
	for p in _ellipse(RADIUS_PX, 40):
		_ring.add_point(p)
	add_child(_ring)


func contains(p: Vector2) -> bool:
	var d := p - global_position
	return (d.x * d.x) / (RADIUS_PX * RADIUS_PX) \
			+ (d.y * d.y) / (RADIUS_PX * RADIUS_PX * FLATTEN * FLATTEN) <= 1.0


func is_warning() -> bool:
	return _warning


func _physics_process(delta: float) -> void:
	_t += delta
	var warn_from := PERIOD_SECONDS - WARN_SECONDS
	if _t >= PERIOD_SECONDS:
		_t -= PERIOD_SECONDS
		_warning = false
		erupt()
	elif _t >= warn_from:
		_warning = true
		var k := (_t - warn_from) / WARN_SECONDS
		_warn.color = Color(Palette.BLOOD_RUST, 0.12 + 0.28 * k)
		_warn.scale = Vector2.ONE * (0.4 + 0.6 * k)
		_ring.default_color = Color(Palette.BLOOD_RUST, 0.5 + 0.4 * sin(_t * 30.0))
		_vent.scale = Vector2.ONE * (1.0 + 0.15 * sin(_t * 40.0))
	else:
		_warning = false
		_warn.color.a = 0.0
		_ring.default_color.a = 0.0
		_vent.scale = Vector2.ONE


## The blast: one hit on everything inside, and the column of ink.
func erupt() -> void:
	var at := global_position
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and contains((p as Player).global_position):
			(p as Player).take_damage(KNIGHT_DAMAGE)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Enemy and (e as Enemy).hp > 0 and contains((e as Enemy).global_position):
			var away := ((e as Enemy).global_position - at)
			away = away.normalized() if away.length() > 0.5 else Vector2.RIGHT.rotated(randf() * TAU)
			(e as Enemy).apply_knockback(away * KNOCKBACK_PX)
			(e as Enemy).take_damage(ENEMY_DAMAGE, "trap")
	erupted.emit(at)
	_warn.color.a = 0.0
	_ring.default_color.a = 0.0
	_play_column()


func _play_column() -> void:
	var parent := get_parent()
	if parent == null:
		return
	# a splash ring on the floor
	var splash := Line2D.new()
	splash.width = 3.0
	splash.closed = true
	splash.default_color = Color(Palette.INK_VIOLET, 0.9)
	for p in _ellipse(RADIUS_PX, 32):
		splash.add_point(p)
	splash.position = position
	splash.z_index = 3
	splash.scale = Vector2(0.3, 0.3)
	parent.add_child(splash)
	var st := splash.create_tween().set_parallel(true)
	st.tween_property(splash, "scale", Vector2.ONE * 1.1, 0.3)
	st.tween_property(splash, "modulate:a", 0.0, 0.4)
	st.chain().tween_callback(splash.queue_free)
	# droplets that fly up and fall back
	for i in 14:
		var drop := Polygon2D.new()
		var r := randf_range(3.0, 7.0)
		drop.polygon = PackedVector2Array([Vector2(-r, 0), Vector2(0, -r * 1.4), Vector2(r, 0), Vector2(0, r)])
		drop.color = Palette.INK_BLACK if i % 3 else Palette.INK_VIOLET
		drop.position = position + Vector2(randf_range(-10, 10), 0)
		drop.z_index = 7
		parent.add_child(drop)
		var up := drop.position + Vector2(randf_range(-RADIUS_PX, RADIUS_PX), -randf_range(60, 120))
		var down := Vector2(up.x * 1.0, position.y + randf_range(-RADIUS_PX, RADIUS_PX) * FLATTEN)
		var t := drop.create_tween()
		t.tween_property(drop, "position", up, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(drop, "position", down, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(drop, "modulate:a", 0.0, 0.2)
		t.tween_callback(drop.queue_free)
	if GameManager.instance:
		GameManager.instance.shake(2.0)


func _ellipse(r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(Vector2(cos(a), sin(a) * FLATTEN) * r)
	return pts
