extends Node2D

const DATA_DIR = "res://data/"
const TELEMETRY_PATH = DATA_DIR + "telemetry.csv"
const SESSIONS_PATH = DATA_DIR + "sessions.csv"
var telemetry_file: FileAccess
var sessions_file: FileAccess
var last_session_id = 0
var completed_sessions = 0

func _ready():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	if not FileAccess.file_exists(DATA_DIR + ".gdignore"):
		var ignore = FileAccess.open(DATA_DIR + ".gdignore", FileAccess.WRITE)
		if ignore != null:
			ignore.close()
	scan_file(SESSIONS_PATH, 7, true)
	scan_file(TELEMETRY_PATH, 19, false)
	telemetry_file = open_csv(TELEMETRY_PATH, PackedStringArray([
		"session_id", "timestamp", "player_x", "player_y", "player_hp",
		"player_vx", "player_vy", "is_shooting", "shots_fired", "damage_taken",
		"boss_x", "boss_y", "boss_hp", "boss_vx", "attack_state", "enemy_bullets",
		"player_bullets", "bullets_spawned", "expected_bullets"
	]))
	sessions_file = open_csv(SESSIONS_PATH, PackedStringArray([
		"session_id", "agent_type", "random_seed", "bug_type", "bug_onset", "duration", "outcome"
	]))

func open_csv(path, headers):
	var file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE_READ)
	if file == null:
		push_error("Could not open " + path)
		get_tree().quit(1)
		return null
	if file.get_length() == 0:
		file.store_csv_line(headers)
	else:
		if file.get_csv_line() != headers:
			push_error("CSV header mismatch: " + path)
			file.close()
			get_tree().quit(1)
			return null
	file.seek_end()
	file.flush()
	return file

func scan_file(path, columns, count_sessions):
	if not FileAccess.file_exists(path):
		return
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	file.get_csv_line()
	while not file.eof_reached():
		var row = file.get_csv_line()
		if row.size() == columns and row[0].is_valid_int():
			last_session_id = maxi(last_session_id, int(row[0]))
			if count_sessions:
				completed_sessions += 1
	file.close()

func record_sample(session_id, timestamp, player, boss):
	if telemetry_file == null:
		return
	telemetry_file.store_csv_line(PackedStringArray([
		str(session_id), str(timestamp), str(player.position.x), str(player.position.y),
		str(player.hp), str(player.velocity.x), str(player.velocity.y), str(int(player.is_shooting)),
		str(player.shots_fired), str(player.damage_taken), str(boss.position.x), str(boss.position.y),
		str(boss.hp), str(boss.velocity.x), str(int(boss.attack_state)),
		str(get_tree().get_nodes_in_group("enemy_bullets").size()),
		str(get_tree().get_nodes_in_group("player_bullets").size()),
		str(boss.bullets_spawned), str(boss.expected_bullets_spawned)
	]))

func record_session(session_id, agent_type, random_seed, bug_type, bug_onset, duration, outcome):
	if sessions_file == null or telemetry_file == null:
		return
	telemetry_file.flush()
	sessions_file.store_csv_line(PackedStringArray([
		str(session_id), str(agent_type), str(random_seed), str(bug_type),
		str(bug_onset), str(duration), outcome
	]))
	sessions_file.flush()
	last_session_id = maxi(last_session_id, session_id)
	completed_sessions += 1

func flush_files():
	if telemetry_file != null:
		telemetry_file.flush()
	if sessions_file != null:
		sessions_file.flush()

func _exit_tree():
	flush_files()
	if telemetry_file != null:
		telemetry_file.close()
	if sessions_file != null:
		sessions_file.close()
