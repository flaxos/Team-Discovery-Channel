extends RefCounted
## Shared MissionDefinition builder for Sprint 65 Show-Like Director & Destructible Objectives tests.

const BASE_MISSION_PATH := "res://resources/missions/goauld_infiltration.tres"


static func build_director_definition() -> MissionDefinition:
	var base := load(BASE_MISSION_PATH) as MissionDefinition
	var def := MissionAuthoring._copy_mission(base)

	var gen_obj := MissionObjective.new()
	gen_obj.id = &"sabotage_generator"
	gen_obj.kind = "destructible"
	gen_obj.room = &"generator"
	gen_obj.attachment = &"console"
	gen_obj.radius = 2.5
	gen_obj.max_hull = 200.0
	gen_obj.allow_c4_instant = false
	gen_obj.initially_enabled = true
	gen_obj.text = "DESTROY THE NAQUADAH GENERATOR CORE"
	gen_obj.prompt = "DESTROY CORE"

	var cmd_obj := MissionObjective.new()
	cmd_obj.id = &"download_records"
	cmd_obj.kind = "destructible"
	cmd_obj.room = &"cmd_command"
	cmd_obj.attachment = &"main_console"
	cmd_obj.radius = 2.5
	cmd_obj.max_hull = 250.0
	cmd_obj.allow_c4_instant = true
	cmd_obj.initially_enabled = true
	cmd_obj.text = "PLANT C4 OR DESTROY COMMAND ARCHIVE"
	cmd_obj.prompt = "DESTROY ARCHIVE"

	var extract_obj := MissionObjective.new()
	extract_obj.id = &"extract"
	extract_obj.kind = "extract"
	extract_obj.room = &"gate"
	extract_obj.attachment = &"dialling"
	extract_obj.radius = 4.0
	extract_obj.initially_enabled = true
	extract_obj.text = "EXTRACT THROUGH STARGATE"

	def.objectives = [gen_obj, cmd_obj, extract_obj]

	var t_release := MissionTrigger.new()
	t_release.id = &"generator_releases_command"
	t_release.condition = "objective_completed"
	t_release.objective_id = &"sabotage_generator"
	t_release.action = "release_door"
	t_release.security_id = &"cmd_command"
	t_release.notice = "GENERATOR DESTROYED — COMMAND ACCESS OPEN"

	var t_half_beat := MissionTrigger.new()
	t_half_beat.id = &"core_half_radio_beat"
	t_half_beat.condition = "hull_threshold"
	t_half_beat.objective_id = &"sabotage_generator"
	t_half_beat.threshold_ratio = 0.5
	t_half_beat.action = "play_radio_beat"
	t_half_beat.speaker = "SAM CARTER"
	t_half_beat.notice = "Reactor containment dropping — sustain fire on that console!"
	t_half_beat.duration_seconds = 2.0

	var beat_res := MissionRadioBeat.new()
	beat_res.id = &"hammond_stealth_ok"
	beat_res.speaker = "GEN. HAMMOND"
	beat_res.text = "Stealth maintained across generator breach. Stay sharp up top, SG-1."
	beat_res.duration_seconds = 2.0

	var t_stealth_ok := MissionTrigger.new()
	t_stealth_ok.id = &"stealth_preserved_gen"
	t_stealth_ok.condition = "stealth_preserved"
	t_stealth_ok.objective_id = &"sabotage_generator"
	t_stealth_ok.action = "play_radio_beat"
	t_stealth_ok.radio_beat = beat_res

	var t_stealth_cmd_blocked := MissionTrigger.new()
	t_stealth_cmd_blocked.id = &"stealth_preserved_cmd"
	t_stealth_cmd_blocked.condition = "stealth_preserved"
	t_stealth_cmd_blocked.objective_id = &"download_records"
	t_stealth_cmd_blocked.action = "show_notice"
	t_stealth_cmd_blocked.notice = "STEALTH CMD BONUS"

	var t_boss_phase := MissionTrigger.new()
	t_boss_phase.id = &"system_lord_phase_two"
	t_boss_phase.condition = "hull_threshold"
	t_boss_phase.threshold_ratio = 0.5
	t_boss_phase.target_actor_name = &"goauld_lord"
	t_boss_phase.action = "spawn_boss_phase"
	t_boss_phase.room = &"cmd_command"
	t_boss_phase.boss_reinforce_count = 2
	t_boss_phase.notice = "APOPHIS RESTORES SHIELD — HORUS ESCORT INBOUND!"

	var t_hazard := MissionTrigger.new()
	t_hazard.id = &"hazard_cycle_command"
	t_hazard.condition = "objective_completed"
	t_hazard.objective_id = &"download_records"
	t_hazard.action = "toggle_hazard_lock"
	t_hazard.security_id = &"cmd_command"
	t_hazard.duration_seconds = 0.25

	def.triggers = [
		t_release,
		t_half_beat,
		t_stealth_ok,
		t_stealth_cmd_blocked,
		t_boss_phase,
		t_hazard,
	]
	return def
