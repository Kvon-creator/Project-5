class_name InkPuddle
extends Node2D
## A pool of ink on the floor. NOT IN THE GDD.
##
## Two uses, one script:
##   room obstacle   InkPuddle.room_pool(r)  - permanent, listed per layout
##                   in layouts.json as "ink_pools": [[x, y, radius], ...].
##                   Wading through it slows EVERYONE, the knight included,
##                   so it is terrain to fight around. Bullets fly over it.
##   Spilled Inkwell InkPuddle.spill()       - left by the knight's dodge.
##                   Short-lived, slows and burns enemies only, rimmed in
##                   Nib Teal so it reads as his.
##
## The pool is an ellipse squashed to the 3/4 view (FLATTEN), and "in it"
## means the feet are inside that ellipse.

const FLATTEN := 0.62
## How long a slow lingers after stepping out. Re-applied every tick inside.
const SLOW_LINGER_SECONDS := 0.15

## Room pools: everyone wades at this fraction of their speed.
const ROOM_POOL_SLOW := 0.55

var radius: float = 46.0
var lifetime: float = -1.0           ## < 0: permanent
var enemy_slow: float = 1.0          ## 1.0 = no slow
var player_slow: float = 1.0
var tick_damage: int = 0
var tick_seconds: float = 0.5
var from_player: bool = false

var _age: float = 0.0
var _tick: float = 0.0


static func room_pool(r: float) -> InkPuddle:
	var p := InkPuddle.new()
	p.radius = r
	p.enemy_slow = ROOM_POOL_SLOW
	p.player_slow = ROOM_POOL_SLOW
	return p


static func spill() -> InkPuddle:
	var p := InkPuddle.new()
	p.radius = Items.SPILL_RADIUS_PX
	p.lifetime = Items.SPILL_SECONDS
	p.enemy_slow = Items.SPILL_SLOW
	p.tick_damage = Items.SPILL_TICK_DAMAGE
	p.tick_seconds = Items.SPILL_TICK_SECONDS
	p.from_player = true
	return p


func _ready() -> void:
	add_to_group("ink_puddle")
	z_index = -4   # over the painted room and the door seals, under anything that stands
	_tick = tick_seconds
	_build()
	if lifetime > 0.0:
		scale = Vector2(0.3, 0.3)
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.18) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Is the point `p` (feet, in global space) standing in this pool?
func contains(p: Vector2) -> bool:
	var d := p - global_position
	return (d.x * d.x) / (radius * radius) + (d.y * d.y) / (radius * radius * FLATTEN * FLATTEN) <= 1.0


func _physics_process(delta: float) -> void:
	_age += delta
	if lifetime > 0.0:
		if _age >= lifetime:
			queue_free()
			return
		modulate.a = clampf((lifetime - _age) / 0.5, 0.0, 1.0)
	var hurt := false
	if tick_damage > 0:
		_tick -= delta
		if _tick <= 0.0:
			_tick = tick_seconds
			hurt = true
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Enemy) or (e as Enemy).hp <= 0 or not contains((e as Enemy).global_position):
			continue
		if enemy_slow < 1.0:
			(e as Enemy).apply_slow(enemy_slow, SLOW_LINGER_SECONDS)
		if hurt:
			(e as Enemy).take_damage(tick_damage, "player")
	if player_slow < 1.0:
		for p in get_tree().get_nodes_in_group("player"):
			if p is Player and contains((p as Player).global_position):
				(p as Player).apply_slow(player_slow, SLOW_LINGER_SECONDS)


## An irregular blot with a few satellite drops and a violet sheen where the
## top-left key light catches it. Seeded by position so a room's pools look
## the same every time it comes up.
func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(global_position)) if not from_player else randi()
	var body := Polygon2D.new()
	body.polygon = _blot(rng, radius, 22, 0.22)
	body.color = Color(Palette.INK_BLACK, 0.82)
	add_child(body)
	var sheen := Polygon2D.new()
	sheen.polygon = _blot(rng, radius * 0.5, 14, 0.15)
	sheen.position = Vector2(-radius * 0.22, -radius * 0.12)
	sheen.color = Color(Palette.INK_VIOLET, 0.55)
	add_child(sheen)
	var glint := Polygon2D.new()
	glint.polygon = _blot(rng, radius * 0.12, 8, 0.1)
	glint.position = Vector2(-radius * 0.38, -radius * 0.2)
	glint.color = Color(Palette.CANDLE_WARM, 0.35)
	add_child(glint)
	for i in 4:
		var drop := Polygon2D.new()
		var a := rng.randf() * TAU
		drop.polygon = _blot(rng, radius * rng.randf_range(0.08, 0.15), 8, 0.2)
		drop.position = Vector2(cos(a), sin(a) * FLATTEN) * radius * rng.randf_range(1.05, 1.3)
		drop.color = body.color
		add_child(drop)
	if from_player:
		var rim := Line2D.new()
		rim.width = 2.0
		rim.closed = true
		rim.default_color = Color(Palette.NIB_TEAL, 0.55)
		for p in _blot(rng, radius, 22, 0.0):
			rim.add_point(p)
		add_child(rim)


func _blot(rng: RandomNumberGenerator, r: float, points: int, wobble: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var phase := rng.randf() * TAU
	for i in points:
		var a := TAU * i / points
		var k := 1.0 + wobble * (0.6 * sin(a * 3.0 + phase) + 0.4 * rng.randf_range(-1.0, 1.0))
		pts.append(Vector2(cos(a), sin(a) * FLATTEN) * r * k)
	return pts
