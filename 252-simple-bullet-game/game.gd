extends Node2D

signal session_ended(result: String)
enum BugType { NONE, BOSS_RESET, EXCESS_BULLETS }
enum ExperimentMode { MIXED, NORMAL_ONLY, RESET_BUG_ONLY, BULLET_BUG_ONLY }
@export var time_limit = 30.0
@export var sample_interval = 0.1
@export var auto_restart = true
@export var max_sessions = 10000
@export var automated_playtesting = true
@export var experiment_mode: ExperimentMode = ExperimentMode.MIXED
@export var bug_trigger_min = 2.0
@export var bug_trigger_max = 5.0
@export var bullet_bug_multiplier = 2
@onready var player = $Player
@onready var boss = $Boss
@onready var player_spawn = $PlayerSpawn
@onready var boss_spawn = $BossSpawn
@onready var telemetry = $Telemetry
@onready var agent = $Agent
var elapsed_time = 0.0
var sample_timer = 0.0
var session_active = false
var outcome = ""
var session_id = 0
var agent_type = -1
var random_seed = 0
var bug_type = BugType.NONE
var bug_onset = -1.0
var bug_trigger_time = -1.0
var has_previous_session = false
var base_player_speed = 300.0
var rng = RandomNumberGenerator.new()

func _ready():
	base_player_speed = player.speed
	player.died.connect(_on_player_died)
	boss.died.connect(_on_boss_died)
	boss.bullet_bug_triggered.connect(_on_bullet_bug_triggered)
	rng.randomize()
	session_id = telemetry.last_session_id
	start_session()

func _physics_process(delta):
	if not session_active:
		return
	elapsed_time += delta
	sample_timer += delta
	if bug_type == BugType.EXCESS_BULLETS and elapsed_time >= bug_trigger_time:
		boss.bullet_bug_enabled = true
	if elapsed_time >= time_limit:
		end_session("timeout")
		return
	if sample_timer >= sample_interval:
		sample_timer -= sample_interval
		record_sample()

func select_bug():
	match experiment_mode:
		ExperimentMode.NORMAL_ONLY:
			return BugType.NONE
		ExperimentMode.RESET_BUG_ONLY:
			return BugType.BOSS_RESET
		ExperimentMode.BULLET_BUG_ONLY:
			return BugType.EXCESS_BULLETS
	var cycle = telemetry.completed_sessions % 10
	if cycle in [1, 6]:
		return BugType.BOSS_RESET
	if cycle in [3, 8]:
		return BugType.EXCESS_BULLETS
	return BugType.NONE

func start_session():
	if session_active:
		return
	if telemetry.telemetry_file == null or telemetry.sessions_file == null:
		get_tree().quit(1)
		return
	if max_sessions > 0 and telemetry.completed_sessions >= max_sessions:
		player.set_physics_process(false)
		boss.set_physics_process(false)
		agent.stop()
		telemetry.flush_files()
		get_tree().quit()
		return
	clear_bullets()
	session_id += 1
	elapsed_time = 0.0
	sample_timer = 0.0
	outcome = ""
	bug_onset = -1.0
	bug_trigger_time = -1.0
	random_seed = rng.randi()
	var session_rng = RandomNumberGenerator.new()
	session_rng.seed = random_seed
	bug_type = select_bug()
	if bug_type == BugType.BOSS_RESET and not has_previous_session:
		bug_type = BugType.NONE
	boss.reset_bug_enabled = bug_type == BugType.BOSS_RESET
	boss.bullet_multiplier = maxi(2, bullet_bug_multiplier)
	if bug_type == BugType.EXCESS_BULLETS:
		bug_trigger_time = session_rng.randf_range(bug_trigger_min, bug_trigger_max)
	var spawn = player_spawn.position
	spawn.x += session_rng.randf_range(-30.0, 30.0)
	player.speed = base_player_speed * session_rng.randf_range(0.8, 1.2)
	player.reset_player(spawn)
	boss.reset_boss(boss_spawn.position)
	if bug_type == BugType.BOSS_RESET and (boss.hp != boss.max_hp or boss.position != boss_spawn.position):
		bug_onset = 0.0
	if automated_playtesting:
		agent_type = telemetry.completed_sessions % 3
		agent.setup(player, boss, agent_type, random_seed)
	else:
		agent.stop()
		player.automated = false
		agent_type = -1
	player.set_physics_process(true)
	boss.set_physics_process(true)
	session_active = true
	if boss.hp <= 0:
		end_session("win")
		return
	record_sample()

func end_session(result):
	if not session_active:
		return
	session_active = false
	outcome = result
	player.set_physics_process(false)
	boss.set_physics_process(false)
	record_sample()
	agent.stop()
	telemetry.record_session(session_id, agent_type, random_seed, int(bug_type), bug_onset, elapsed_time, outcome)
	has_previous_session = true
	if telemetry.completed_sessions % 100 == 0:
		print(telemetry.completed_sessions, "/", max_sessions)
	clear_bullets()
	session_ended.emit(result)
	if auto_restart:
		start_session.call_deferred()

func record_sample():
	telemetry.record_sample(session_id, elapsed_time, player, boss)

func clear_bullets():
	for bullet in get_tree().get_nodes_in_group("bullets"):
		bullet.consumed = true
		bullet.set_physics_process(false)
		for group in ["bullets", "enemy_bullets", "player_bullets"]:
			if bullet.is_in_group(group):
				bullet.remove_from_group(group)
		bullet.queue_free()

func _on_bullet_bug_triggered():
	if session_active and bug_onset < 0.0:
		bug_onset = elapsed_time

func _on_player_died():
	end_session("lose")

func _on_boss_died():
	end_session("win")

func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel") and not session_active:
		start_session()
