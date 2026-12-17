extends Area2D
class_name Bullet

enum BulletOwner { PLAYER, ENEMY }
@export var speed = 600.0
@export var damage = 1
@export var direction = Vector2.UP
@export var bullet_owner: BulletOwner = BulletOwner.PLAYER
@export var max_lifetime = 10.0
var lifetime = 0.0
var consumed = false

func _ready():
	direction = direction.normalized()
	collision_layer = 0
	collision_mask = 0
	if bullet_owner == BulletOwner.PLAYER:
		set_collision_layer_value(3, true)
		set_collision_mask_value(2, true)
		add_to_group("player_bullets")
		$AnimatedSprite2D.play("player")
	else:
		set_collision_layer_value(4, true)
		set_collision_mask_value(1, true)
		add_to_group("enemy_bullets")
		$AnimatedSprite2D.play("boss")
	add_to_group("bullets")
	body_entered.connect(_on_body_entered)

func _physics_process(delta):
	if consumed:
		return
	position += direction * speed * delta
	lifetime += delta
	if lifetime >= max_lifetime:
		consumed = true
		queue_free()

func _on_body_entered(body):
	if not consumed and body.has_method("take_damage"):
		consumed = true
		body.take_damage(damage)
		queue_free()
