class_name MissionTrigger
extends Resource
## One-shot objective, stealth, hull-threshold, or alarm condition executing director actions.

@export var id: StringName
@export_enum(
	"objective_completed",
	"alarm_raised",
	"room_entered",
	"alert_searching",
	"stealth_preserved",
	"hull_threshold"
) var condition: String = "objective_completed"
@export var objective_id: StringName
@export var room: StringName
@export_range(0.0, 1.0, 0.01) var threshold_ratio: float = 0.5
@export var target_actor_name: StringName = &""
@export_enum(
	"release_door",
	"lock_door",
	"start_timer",
	"enable_objective",
	"show_notice",
	"play_radio_beat",
	"spawn_boss_phase",
	"toggle_hazard_lock"
) var action: String = "release_door"
@export var security_id: StringName
@export var target_objective_id: StringName
@export_range(0.0, 86400.0, 0.1) var duration_seconds: float = 0.0
@export var timer_label: String = ""
@export var speaker: String = "SGC COMMAND"
@export_multiline var notice: String = ""
@export var boss_reinforce_count: int = 2
@export var radio_beat: MissionRadioBeat
