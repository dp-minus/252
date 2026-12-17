extends Node2D

enum PlayStyle { AGGRESSIVE, DEFENSIVE, RANDOM }
var play_style = PlayStyle.AGGRESSIVE
var player
var boss
var active = false
var reaction_timer = 0.0
var reaction_interval = 0.1
var dodge_distance = 100.0
var rng = RandomNumberGenerator.new()

func setup(player_node, boss_node, selected_style, session_seed):
	player = player_node
	boss = boss_node
	play_style = selected_style
	rng.seed = session_seed
	reaction_timer = 0.0
	dodge_distance = rng.randf_range(70.0, 130.0)
	reaction_interval = rng.randf_range(0.2, 0.6) if play_style == PlayStyle.RANDOM else rng.randf_range(0.05, 0.15)
	player.automated = true
	active = true
	update_behavior()

func _physics_process(delta):
	if not active or player.is_dead or boss.is_dead:
		return
	reaction_timer += delta
	if reaction_timer >= reaction_interval:
		reaction_timer = 0.0
		update_behavior()

func update_behavior():
	match play_style:
		PlayStyle.AGGRESSIVE:
			player.agent_direction = follow_boss()
			player.agent_shooting = true
		PlayStyle.DEFENSIVE:
			defend()
		PlayStyle.RANDOM:
			player.agent_direction = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length()
			player.agent_shooting = rng.randf() < 0.5

func follow_boss():
	var dx = boss.position.x - player.position.x
	return Vector2(sign(dx), 0) if abs(dx) > 10.0 else Vector2.ZERO

func defend():
	var avoidance = Vector2.ZERO
	var nearby = 0
	for bullet in get_tree().get_nodes_in_group("enemy_bullets"):
		if bullet.consumed:
			continue
		var offset = player.global_position - bullet.global_position
		var distance = offset.length()
		if distance < dodge_distance:
			avoidance += offset.normalized() * (1.0 - distance / dodge_distance)
			nearby += 1
	player.agent_direction = avoidance.normalized() if nearby > 0 else follow_boss() * 0.5
	player.agent_shooting = nearby == 0

func stop():
	active = false
	if is_instance_valid(player):
		player.agent_direction = Vector2.ZERO
		player.agent_shooting = false
