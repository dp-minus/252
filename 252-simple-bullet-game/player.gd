extends CharacterBody2D

signal died
signal health_changed(current_hp: int)
@export var speed = 300.0
@export var max_hp = 5
@export var bullet_scene: PackedScene
@export var bullet_speed = 600.0
@export var shoot_interval = 0.15
@export var muzzle: Marker2D
var hp = 0
var is_dead = false
var is_shooting = false
var shoot_cooldown = 0.0
var automated = false
var agent_direction = Vector2.ZERO
var agent_shooting = false
var shots_fired = 0
var damage_taken = 0

func _ready():
	hp = max_hp

func _physics_process(delta):
	if is_dead:
		return
	var direction: Vector2
	if automated:
		direction = agent_direction.limit_length()
		is_shooting = agent_shooting
	else:
		direction = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		is_shooting = Input.is_action_pressed("ui_accept")
	velocity = direction * speed
	move_and_slide()
	shoot_cooldown = maxf(shoot_cooldown - delta, 0.0)
	if is_shooting and shoot_cooldown <= 0.0:
		shoot()
		shoot_cooldown = shoot_interval

func shoot():
	if bullet_scene == null:
		return
	var bullet = bullet_scene.instantiate() as Bullet
	bullet.direction = Vector2.UP
	bullet.speed = bullet_speed
	bullet.bullet_owner = Bullet.BulletOwner.PLAYER
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	shots_fired += 1

func take_damage(amount = 1):
	if is_dead:
		return
	var old_hp = hp
	hp = maxi(hp - amount, 0)
	damage_taken += old_hp - hp
	health_changed.emit(hp)
	if hp == 0:
		is_dead = true
		is_shooting = false
		velocity = Vector2.ZERO
		died.emit()

func reset_player(spawn_position):
	hp = max_hp
	is_dead = false
	is_shooting = false
	velocity = Vector2.ZERO
	agent_direction = Vector2.ZERO
	agent_shooting = false
	shoot_cooldown = 0.0
	shots_fired = 0
	damage_taken = 0
	position = spawn_position
	health_changed.emit(hp)
