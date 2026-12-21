class_name RunStats
extends RefCounted

const MAX_CONTINUES_PER_RUN: int = 1

var time_played_sec: float = 0.0
var coins_gained: int = 0
var enemies_killed: int = 0
var bullets_shot: int = 0
var continues_used: int = 0
var last_death_cause: DeathCause = null


func reset() -> void:
	time_played_sec = 0.0
	coins_gained = 0
	enemies_killed = 0
	bullets_shot = 0
	continues_used = 0
	last_death_cause = null


func tick_time(delta: float) -> void:
	if delta > 0.0:
		time_played_sec += delta


func record_coins_gained(amount: int) -> void:
	if amount > 0:
		coins_gained += amount


func record_enemy_killed() -> void:
	enemies_killed += 1


func record_bullet_shot(count: int = 1) -> void:
	if count > 0:
		bullets_shot += count


func can_continue() -> bool:
	return continues_used < MAX_CONTINUES_PER_RUN


func mark_continue_used() -> void:
	continues_used += 1


func set_death_cause(cause: DeathCause) -> void:
	if cause != null:
		last_death_cause = cause.duplicate_cause()
	else:
		last_death_cause = DeathCause.create_unknown()


func get_death_cause() -> DeathCause:
	if last_death_cause != null:
		return last_death_cause
	return DeathCause.create_unknown()


func format_time_played() -> String:
	var total_seconds: int = maxi(0, int(floorf(time_played_sec)))
	var minutes: int = total_seconds / 60
	var seconds: int = total_seconds % 60
	return "%02d:%02d" % [minutes, seconds]
