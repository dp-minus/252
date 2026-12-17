extends CharacterBody2D

signal died
signal health_changed(current_hp: int)
signal bullet_bug_triggered
@export var max_hp = 10
@export var speed = 100.0
@export var movement_range = 100.0
@export var bullet_scene: PackedScene
@export var bullet_speed = 180.0
@export var shoot_interval = 0.8
@export var pattern_duration = 5.0
@export var muzzle: Marker2D
var hp = 0
var is_dead = false
var spawn_position = Vector2.ZERO
var movement_direction = 1.0
var shoot_cooldown = 0.0
var pattern_timer = 0.0
enum AttackPattern { FAN, RADIAL }
var attack_state = AttackPattern.FAN
var reset_bug_enabled = false
var bullet_bug_enabled = false
var bullet_bug_triggered_once = false
var bullet_multiplier = 2
var bullets_spawned = 0
var expected_bullets_spawned = 0
var damage_taken = 0

func _ready():
	hp = max_hp
	spawn_position = position

func _physics_process(delta):
	if is_dead:
		return
	if position.x >= spawn_position.x + movement_range:
		movement_direction = -1.0
	elif position.x <= spawn_position.x - movement_range:
		movement_direction = 1.0
	velocity = Vector2(movement_direction * speed, 0)
	move_and_slide()
	pattern_timer += delta
	if pattern_timer >= pattern_duration:
		pattern_timer = 0.0
		attack_state = AttackPattern.RADIAL if attack_state == AttackPattern.FAN else AttackPattern.FAN
	shoot_cooldown -= delta
	if shoot_cooldown <= 0.0:
		attack()
		shoot_cooldown = shoot_interval

func attack():
	var count = 5 if attack_state == AttackPattern.FAN else 12
	expected_bullets_spawned += count
	if bullet_bug_enabled:
		count *= bullet_multiplier
	for i in range(count):
		if attack_state == AttackPattern.FAN:
			var angle = deg_to_rad(lerpf(-40.0, 40.0, float(i) / (count - 1)))
			spawn_bullet(Vector2.DOWN.rotated(angle))
		else:
			spawn_bullet(Vector2.RIGHT.rotated(TAU * i / count))
	if bullet_bug_enabled and not bullet_bug_triggered_once and bullets_spawned > expected_bullets_spawned:
		bullet_bug_triggered_once = true
		bullet_bug_triggered.emit()

func spawn_bullet(direction):
	if bullet_scene == null:
		return
	var bullet = bullet_scene.instantiate() as Bullet
	bullet.direction = direction
	bullet.speed = bullet_speed
	bullet.bullet_owner = Bullet.BulletOwner.ENEMY
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullets_spawned += 1

func take_damage(amount = 1):
	if is_dead:
		return
	var old_hp = hp
	hp = maxi(hp - amount, 0)
	damage_taken += old_hp - hp
	health_changed.emit(hp)
	if hp == 0:
		is_dead = true
		velocity = Vector2.ZERO
		died.emit()

func reset_boss(new_position):
	if not reset_bug_enabled:
		hp = max_hp
		position = new_position
	is_dead = hp <= 0
	spawn_position = new_position
	velocity = Vector2.ZERO
	movement_direction = 1.0
	shoot_cooldown = 0.0
	pattern_timer = 0.0
	attack_state = AttackPattern.FAN
	bullets_spawned = 0
	expected_bullets_spawned = 0
	damage_taken = 0
	bullet_bug_enabled = false
	bullet_bug_triggered_once = false
	health_changed.emit(hp)
