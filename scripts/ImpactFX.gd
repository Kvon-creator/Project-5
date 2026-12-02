class_name ImpactFX
extends RefCounted
## A small hand-built burst played where a bullet stops existing, so the end
## of its flight is as readable as the flight itself.
##
## Same technique as GrazeMeter's graze spark (Line2D ring + scale/fade
## tween) rather than a particle system, matching the project's deliberate
## no-particles visual language.


static func burst(parent: Node, at: Vector2, colour: Color, radius: float = 10.0) -> void:
	var spark := Line2D.new()
	spark.width = 2.0
	spark.default_color = colour
	spark.z_index = 5
	for i in range(9):
		var a := TAU * float(i) / 8.0
		spark.add_point(Vector2(cos(a), sin(a)) * radius * 0.5)
	parent.add_child(spark)
	spark.global_position = at

	var tween := spark.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spark, "scale", Vector2(2.2, 2.2), 0.16)
	tween.tween_property(spark, "modulate:a", 0.0, 0.16)
	tween.chain().tween_callback(spark.queue_free)
