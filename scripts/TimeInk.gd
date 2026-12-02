class_name TimeInk
extends RefCounted
## How fast the enemy side of the world runs. NOT IN THE GDD.
##
## 1.0 normally. The Stilled Hourglass (Items.gd) drops it for a few seconds:
## enemies walk, aim, reload and fly their bullets at this fraction of their
## speed, while the knight and his own shots run at full speed. Enemy.gd and
## EnemyBullet.gd multiply their delta by it; nothing else needs to know.
##
## A static rather than Engine.time_scale, which would slow the knight too.
## Statics outlive a scene reload, so GameManager.start_run() resets it.

static var enemy_scale: float = 1.0


static func is_stilled() -> bool:
	return enemy_scale < 0.999


static func reset() -> void:
	enemy_scale = 1.0
