class_name TacticalHUD
extends CanvasLayer
## In-game Tactical HUD for Project SGC.
## Displays operative vitals, weapon ammo, wave status, Helldivers-style DHD chords, and extraction victory.

const SGCDialingConsoleScript = preload("res://scripts/props/SGCDialingConsole.gd")
const SGCIrisConsoleScript = preload("res://scripts/props/SGCIrisConsole.gd")
const RadialCommandWheelScript = preload("res://scripts/ui/RadialCommandWheel.gd")
const DevConsoleScript = preload("res://scripts/ui/DevConsole.gd")

class CrosshairControl extends Control:
	var hud: TacticalHUD = null

	func _draw() -> void:
		if hud != null:
			hud._draw_crosshair(self)

# Node References
@onready var health_bar: ProgressBar = $VitalsPanel/VBox/HealthBar
@onready var health_label: Label = $VitalsPanel/VBox/HealthBar/HealthLabel
@onready var operative_label: Label = $VitalsPanel/VBox/OperativeLabel
@onready var stun_label: Label = $VitalsPanel/VBox/StunLabel

@onready var ammo_panel: PanelContainer = $AmmoPanel if has_node("AmmoPanel") else null
@onready var weapon_name_label: Label = $AmmoPanel/VBox/WeaponNameLabel
@onready var ammo_label: Label = $AmmoPanel/VBox/AmmoLabel
@onready var slot_label: Label = $AmmoPanel/VBox/SlotLabel
@onready var gadget_label: Label = $AmmoPanel/VBox/GadgetLabel

@onready var heat_container: VBoxContainer = $AmmoPanel/VBox/HeatContainer if has_node("AmmoPanel/VBox/HeatContainer") else null
@onready var heat_bar: ProgressBar = $AmmoPanel/VBox/HeatContainer/HeatBar if has_node("AmmoPanel/VBox/HeatContainer/HeatBar") else null
@onready var heat_label: Label = $AmmoPanel/VBox/HeatContainer/HeatBar/HeatLabel if has_node("AmmoPanel/VBox/HeatContainer/HeatBar/HeatLabel") else null
@onready var heat_warning_label: Label = $AmmoPanel/VBox/HeatContainer/HeatWarningLabel if has_node("AmmoPanel/VBox/HeatContainer/HeatWarningLabel") else null
@onready var crosshair_overlay: Control = $CrosshairOverlay if has_node("CrosshairOverlay") else null

@onready var wave_label: Label = $TopBanner/VBox/WaveLabel
@onready var enemies_label: Label = $TopBanner/VBox/EnemiesLabel
@onready var objective_label: Label = $TopBanner/VBox/ObjectiveLabel
@onready var mission_countdown_panel: PanelContainer = $MissionCountdown if has_node("MissionCountdown") else null
@onready var mission_countdown_label: Label = $MissionCountdown/Label if has_node("MissionCountdown/Label") else null

@onready var dhd_panel: PanelContainer = $DHDPanel
@onready var dhd_title: Label = $DHDPanel/VBox/DHDTitle
@onready var glyph_container: HBoxContainer = $DHDPanel/VBox/GlyphContainer

@onready var victory_modal: PanelContainer = $VictoryModal
@onready var restart_btn: Button = $VictoryModal/VBox/RestartBtn if has_node("VictoryModal/VBox/RestartBtn") else null
@onready var return_btn: Button = $VictoryModal/VBox/ReturnBtn if has_node("VictoryModal/VBox/ReturnBtn") else null
@onready var damage_vignette: TextureRect = $DamageVignette if has_node("DamageVignette") else null

@onready var downed_label: Label = $VitalsPanel/VBox/DownedLabel if has_node("VitalsPanel/VBox/DownedLabel") else null
@onready var revive_bar: ProgressBar = $VitalsPanel/VBox/ReviveProgressBar if has_node("VitalsPanel/VBox/ReviveProgressBar") else null
@onready var revive_label: Label = $VitalsPanel/VBox/ReviveProgressBar/ReviveLabel if has_node("VitalsPanel/VBox/ReviveProgressBar/ReviveLabel") else null

@onready var pause_menu: PanelContainer = $PauseMenu if has_node("PauseMenu") else null
@onready var master_slider: HSlider = $PauseMenu/VBox/MasterSlider if has_node("PauseMenu/VBox/MasterSlider") else null
@onready var master_label: Label = $PauseMenu/VBox/MasterLabel if has_node("PauseMenu/VBox/MasterLabel") else null
@onready var sfx_slider: HSlider = $PauseMenu/VBox/SFXSlider if has_node("PauseMenu/VBox/SFXSlider") else null
@onready var sfx_label: Label = $PauseMenu/VBox/SFXLabel if has_node("PauseMenu/VBox/SFXLabel") else null
@onready var ambience_slider: HSlider = $PauseMenu/VBox/AmbienceSlider if has_node("PauseMenu/VBox/AmbienceSlider") else null
@onready var ambience_label: Label = $PauseMenu/VBox/AmbienceLabel if has_node("PauseMenu/VBox/AmbienceLabel") else null
@onready var resume_btn: Button = $PauseMenu/VBox/ResumeBtn if has_node("PauseMenu/VBox/ResumeBtn") else null
@onready var pause_restart_btn: Button = $PauseMenu/VBox/RestartBtn if has_node("PauseMenu/VBox/RestartBtn") else null
@onready var lobby_btn: Button = $PauseMenu/VBox/LobbyBtn if has_node("PauseMenu/VBox/LobbyBtn") else null
@onready var pause_keybindings_btn: Button = $PauseMenu/VBox/KeybindingsBtn if has_node("PauseMenu/VBox/KeybindingsBtn") else null
@onready var keybindings_modal: KeybindingsModal = $KeybindingsModal if has_node("KeybindingsModal") else null

@onready var debrief_title: Label = $VictoryModal/VBox/Title if has_node("VictoryModal/VBox/Title") else null
@onready var debrief_subtitle: Label = $VictoryModal/VBox/Subtitle if has_node("VictoryModal/VBox/Subtitle") else null
@onready var stat_time: Label = $VictoryModal/VBox/StatsContainer/StatTime if has_node("VictoryModal/VBox/StatsContainer/StatTime") else null
@onready var stat_kills: Label = $VictoryModal/VBox/StatsContainer/StatKills if has_node("VictoryModal/VBox/StatsContainer/StatKills") else null
@onready var stat_waves: Label = $VictoryModal/VBox/StatsContainer/StatWaves if has_node("VictoryModal/VBox/StatsContainer/StatWaves") else null
@onready var stat_chevrons: Label = $VictoryModal/VBox/StatsContainer/StatChevrons if has_node("VictoryModal/VBox/StatsContainer/StatChevrons") else null
@onready var stat_status: Label = $VictoryModal/VBox/StatsContainer/StatStatus if has_node("VictoryModal/VBox/StatsContainer/StatStatus") else null
@onready var radial_wheel: RadialCommandWheel = $RadialCommandWheel if has_node("RadialCommandWheel") else null
@onready var squad_toast_panel: PanelContainer = $SquadToastPanel if has_node("SquadToastPanel") else null
@onready var squad_toast_label: Label = $SquadToastPanel/ToastLabel if has_node("SquadToastPanel/ToastLabel") else null

var local_player: PlayerController3D = null
var current_dhd: DHDDialer = null
var current_sector_id: String = ""
var vignette_pulse_time: float = 0.0
var flash_alpha: float = 0.0
var mission_seconds: float = 0.0
var total_kills: int = 0
var is_mission_ended: bool = false
var _base_compromise_progress: float = 0.0
var _contested_sectors: PackedStringArray = PackedStringArray()
var _control_room_contested: bool = false
var _last_reported_wave_enemies: int = -1
var toast_tween: Tween = null
var radio_panel: PanelContainer = null
var radio_speaker_label: Label = null
var radio_text_label: Label = null
var _radio_tween: Tween = null
var _radio_queue: Array[Dictionary] = []
var _radio_active: bool = false
var _radio_current_speaker: String = ""
var _radio_current_text: String = ""
var ammo_share_label: Label
var boss_panel: PanelContainer = null
var boss_name_label: Label = null
var boss_hp_bar: ProgressBar = null
var boss_shield_bar: ProgressBar = null
var boss_shield_label: Label = null
var shock_flash_rect: ColorRect = null
var shock_flash_alpha: float = 0.0
var shock_flash_decay_rate: float = 1.0
var wormhole_transit_rect: ColorRect = null
var wormhole_transit_alpha: float = 0.0
var wormhole_transit_elapsed: float = 0.0
var wormhole_transit_duration: float = 0.95
var is_wormhole_transit_active: bool = false

# Crosshair and Heat Gauge Variables
var crosshair_override_pos: Vector2 = Vector2.ZERO
var crosshair_color: Color = Color(0.2, 0.95, 1.0, 0.9)
var crosshair_shadow_color: Color = Color(0.0, 0.0, 0.0, 0.6)
var current_bound_weapon: WeaponBase = null
var heat_pulse_time: float = 0.0
var _prompt_poll_timer: float = 0.0
var _last_ammo_color: Color = Color(-1.0, -1.0, -1.0, -1.0)
var _heat_fill_stylebox: StyleBoxFlat = null
var _hitmarker_timer: float = 0.0
var _hitmarker_duration: float = 0.16
var _hitmarker_kind: int = 0
var _last_hit_sfx_msec: int = 0
var _damage_indicators: Array[Dictionary] = []
var _ui_hit_audio: AudioStreamPlayer = null
var _ui_radio_audio: AudioStreamPlayer = null
var current_iris_console: SGCIrisConsoleScript = null
var _iris_banner_token: int = 0
var dev_console: DevConsoleScript = null

## Sprint 56-58: Expedition briefing / debrief overlay and compact moving recap card.
var expedition_panel: PanelContainer = null
var expedition_title_label: Label = null
var expedition_status_label: Label = null
var expedition_variant_row: HBoxContainer = null
var expedition_variant_select: OptionButton = null
var expedition_body_label: Label = null
var expedition_primary_btn: Button = null
var expedition_secondary_btn: Button = null
var expedition_retry_btn: Button = null
var expedition_lobby_btn: Button = null
var expedition_close_btn: Button = null
var expedition_skip_btn: Button = null
var _expedition_session: Node = null
var _expedition_terminal: Node = null
var _expedition_player: PlayerController3D = null
var _defense_brief_world: Node = null
var brief_recap_panel: PanelContainer = null
var brief_recap_label: Label = null
var qualification_panel: PanelContainer = null
var qualification_label: Label = null
var _qual_poll_timer: float = 0.0
var _qual_state: Dictionary = {
	"drill_crouch": false,
	"drill_ads": false,
	"drill_armoury": false,
	"drill_orders_read": false,
	"drill_deployed": false,
	"drill_relay_recovered": false,
	"drill_idc_error_seen": false,
	"drill_idc_recovered": false,
	"drill_returned": false,
	"drill_faded": false,
}


func _ready() -> void:
	dhd_panel.visible = false
	victory_modal.visible = false
	stun_label.visible = false
	if downed_label != null:
		downed_label.visible = false
	if revive_bar != null:
		revive_bar.visible = false
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.visible = false
		keybindings_modal.closed.connect(_on_keybindings_modal_closed)

	# Tactical 4-Pip Crosshair Overlay initialization
	if crosshair_overlay == null:
		var cho := CrosshairControl.new()
		cho.name = "CrosshairOverlay"
		cho.hud = self
		cho.set_anchors_preset(Control.PRESET_FULL_RECT)
		cho.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cho)
		crosshair_overlay = cho
	else:
		crosshair_overlay.set_script(CrosshairControl)
		(crosshair_overlay as CrosshairControl).hud = self

	# Energy Weapon Heat Gauge initialization
	_ensure_heat_ui_exists()
	if heat_container != null:
		heat_container.visible = false

	# Radial Command Wheel initialization
	if radial_wheel == null:
		radial_wheel = RadialCommandWheel.new()
		radial_wheel.name = "RadialCommandWheel"
		add_child(radial_wheel)
	radial_wheel.visible = false

	# Squad Order Military Toast Banner initialization
	if squad_toast_panel == null:
		_create_squad_toast_ui()
	_create_radio_comms_ui()
	_create_ammo_share_ui()
	_create_boss_bar_ui()
	_create_shock_flash_ui()
	_create_wormhole_transit_ui()
	_create_expedition_briefing_ui()
	_create_brief_recap_ui()
	_create_qualification_coach_ui()
	dev_console = DevConsoleScript.new()
	dev_console.console_closed.connect(_on_dev_console_closed)
	add_child(dev_console)
	for passive_hud_name: String in ["VitalsPanel", "AmmoPanel", "TopBanner"]:
		_set_mouse_ignore_recursive(get_node_or_null(passive_hud_name))
	var km: Node = get_node_or_null("/root/KeybindingManager")
	if km != null and km.has_signal(&"bindings_changed") and not km.is_connected(&"bindings_changed", _on_keybindings_changed):
		km.connect(&"bindings_changed", _on_keybindings_changed)

	if wave_label != null:
		wave_label.text = "CHEYENNE MOUNTAIN — SGC"
	if enemies_label != null:
		enemies_label.text = "STANDBY"
	objective_label.text = ""

	if restart_btn != null:
		restart_btn.pressed.connect(_on_restart_pressed)
	if return_btn != null:
		return_btn.pressed.connect(_on_return_pressed)
	if resume_btn != null:
		resume_btn.pressed.connect(toggle_pause_menu)
	if pause_restart_btn != null:
		pause_restart_btn.pressed.connect(_on_restart_pressed)
	if lobby_btn != null:
		lobby_btn.pressed.connect(_on_return_pressed)
	if pause_keybindings_btn != null:
		pause_keybindings_btn.pressed.connect(func() -> void:
			if pause_menu != null:
				pause_menu.visible = false
			toggle_keybindings_modal()
		)

	# Audio volume sliders
	if master_slider != null:
		master_slider.value_changed.connect(_on_master_slider_changed)
	if sfx_slider != null:
		sfx_slider.value_changed.connect(_on_sfx_slider_changed)
	if ambience_slider != null:
		ambience_slider.value_changed.connect(_on_ambience_slider_changed)

	if local_player != null:
		bind_local_player(local_player)


func _set_mouse_ignore_recursive(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_set_mouse_ignore_recursive(child)


func _unhandled_input(event: InputEvent) -> void:
	if is_mission_ended:
		return

	if event is InputEventKey and event.echo:
		return
	var console_toggle: bool = event is InputEventKey and event.pressed and (event.keycode == KEY_QUOTELEFT or event.keycode == KEY_F2)
	if console_toggle and dev_console != null:
		toggle_dev_console()
		get_viewport().set_input_as_handled()
		return
	var escape: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
	if escape and dev_console != null and dev_console.visible:
		dev_console.close_console()
		get_viewport().set_input_as_handled()
		return
	if escape and expedition_panel != null and expedition_panel.visible:
		close_expedition_briefing()
		get_viewport().set_input_as_handled()
		return
	if escape or event.is_action_pressed("toggle_pause"):
		if keybindings_modal != null and keybindings_modal.visible:
			keybindings_modal.close_modal()
		elif pause_menu != null and pause_menu.visible:
			toggle_pause_menu()
		else:
			toggle_keybindings_modal()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and (event.keycode == KEY_TAB or event.keycode == KEY_O):
		if (pause_menu == null or not pause_menu.visible) and (keybindings_modal == null or not keybindings_modal.visible) and (expedition_panel == null or not expedition_panel.visible) and (dhd_panel == null or not dhd_panel.visible):
			toggle_brief_recap()
			get_viewport().set_input_as_handled()


func toggle_keybindings_modal() -> void:
	if keybindings_modal == null or is_mission_ended:
		return
	if keybindings_modal.visible:
		keybindings_modal.close_modal()
	else:
		if pause_menu != null:
			pause_menu.visible = false
		keybindings_modal.open_modal()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_keybindings_modal_closed() -> void:
	if local_player != null and local_player.has_method("_update_mouse_mode"):
		local_player._update_mouse_mode()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_dev_console() -> void:
	if dev_console == null or is_mission_ended:
		return
	if dev_console.visible:
		dev_console.close_console()
	else:
		dev_console.open_console()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_dev_console_closed() -> void:
	if local_player != null and local_player.has_method("_update_mouse_mode"):
		local_player._update_mouse_mode()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_pause_menu() -> void:
	if pause_menu == null or is_mission_ended:
		return
	if keybindings_modal != null and keybindings_modal.visible:
		keybindings_modal.visible = false
	pause_menu.visible = not pause_menu.visible
	if pause_menu.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		if local_player != null and local_player.has_method("_update_mouse_mode"):
			local_player._update_mouse_mode()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_master_slider_changed(value: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx != -1:
		if value <= 0.001:
			AudioServer.set_bus_mute(bus_idx, true)
		else:
			AudioServer.set_bus_mute(bus_idx, false)
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	if master_label != null:
		master_label.text = "MASTER VOLUME: %d%%" % int(value * 100.0)


func _on_sfx_slider_changed(value: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index("SFX")
	if bus_idx != -1:
		if value <= 0.001:
			AudioServer.set_bus_mute(bus_idx, true)
		else:
			AudioServer.set_bus_mute(bus_idx, false)
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	if sfx_label != null:
		sfx_label.text = "SFX VOLUME: %d%%" % int(value * 100.0)


func _on_ambience_slider_changed(value: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index("Ambience")
	if bus_idx == -1:
		bus_idx = AudioServer.get_bus_index("Klaxons / Ambience")
	if bus_idx != -1:
		if value <= 0.001:
			AudioServer.set_bus_mute(bus_idx, true)
		else:
			AudioServer.set_bus_mute(bus_idx, false)
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	if ambience_label != null:
		ambience_label.text = "AMBIENCE & KLAXONS: %d%%" % int(value * 100.0)


func _on_restart_pressed() -> void:
	if get_tree().paused:
		get_tree().paused = false
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_in_active_session():
		if not net.request_restart_game():
			show_squad_order_toast("WAITING FOR HOST TO RESTART THE MISSION")
		return
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.close_modal(false)
	if victory_modal != null:
		victory_modal.visible = false
	if get_tree().paused:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_mission_ended = false
	var coordinator: Node = get_parent()
	while coordinator != null:
		if coordinator.has_method(&"restart_mission_local"):
			coordinator.call(&"restart_mission_local")
			return
		coordinator = coordinator.get_parent()
	if net != null:
		net.mission_started = false
	var err := get_tree().reload_current_scene()
	if err != OK or get_tree().current_scene == null or get_tree().current_scene.scene_file_path == "":
		get_tree().change_scene_to_file("res://scenes/main/GateRoom.tscn")


func _on_return_pressed() -> void:
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var is_campaign_next: bool = (campaign_mgr != null and campaign_mgr.get("is_campaign_active") and return_btn != null and return_btn.text.begins_with("PROCEED TO NEXT STAGE"))
	if is_campaign_next:
		var net_inst: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		if net_inst != null and net_inst.is_in_active_session():
			if net_inst.request_advance_campaign_stage():
				if not net_inst.is_server:
					show_squad_order_toast("ADVANCING CAMPAIGN TO NEXT STAGE...")
			else:
				show_squad_order_toast("WAITING FOR HOST TO ADVANCE CAMPAIGN")
			return
		if campaign_mgr.has_method(&"advance_to_next_stage"):
			campaign_mgr.call(&"advance_to_next_stage")
		return

	if campaign_mgr != null and campaign_mgr.get("is_campaign_active") and return_btn != null and return_btn.text == "FINALIZE CAMPAIGN":
		campaign_mgr.call(&"reset_campaign")

	var world: Node = get_parent()
	if world != null:
		var manager: Node = world.get_node_or_null("WaveManager")
		if manager != null:
			manager.end_mission()
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.visible = false
	if victory_modal != null:
		victory_modal.visible = false
	if get_tree().paused:
		get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_mission_ended = false
	var coordinator := get_parent()
	while coordinator != null:
		if coordinator.has_method("return_to_lobby"):
			coordinator.call("return_to_lobby")
			return
		coordinator = coordinator.get_parent()
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null:
		net.disconnect_game()
	var err := get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	if err != OK:
		get_tree().change_scene_to_file("res://scenes/main/Lobby.tscn")


func update_sector_display(sector_id: String) -> void:
	current_sector_id = sector_id
	if operative_label != null and local_player != null:
		var class_names: Dictionary = {
			SGCNetworkManager.CLASS_SG3_HEAVY: "SG-3 HEAVY",
			SGCNetworkManager.CLASS_CARTER_TECH: "TECH (CARTER)",
			SGCNetworkManager.CLASS_ONEILL_RECON: "RECON (O'NEILL)",
			SGCNetworkManager.CLASS_TEALC_JAFFA: "JAFFA (TEAL'C)"
		}
		var c_name: String = class_names.get(local_player.class_id, "OPERATIVE")
		var sec_name: String = sector_id.replace("_", " ")
		operative_label.text = "%s [%s] • %s" % [local_player.player_callsign, c_name, sec_name]


func _create_squad_toast_ui() -> void:
	if squad_toast_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "SquadToastPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -320.0
	panel.offset_right = 320.0
	# Keep live mission notices below the objective banner without colliding.
	panel.offset_top = 120.0
	panel.offset_bottom = 160.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.12, 0.90)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.2, 0.85, 0.65, 0.9)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.name = "ToastLabel"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.75))
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.text = ""
	panel.add_child(lbl)

	add_child(panel)
	squad_toast_panel = panel
	squad_toast_label = lbl
	panel.visible = false
	panel.modulate = Color(1.0, 1.0, 1.0, 0.0)


func _create_radio_comms_ui() -> void:
	if radio_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "RadioCommsPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -360.0
	panel.offset_right = 360.0
	panel.offset_top = 170.0
	panel.offset_bottom = 238.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.90)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.95, 0.68, 0.22, 0.95)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	panel.add_child(vbox)

	var speaker_lbl := Label.new()
	speaker_lbl.name = "SpeakerLabel"
	speaker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speaker_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.28))
	speaker_lbl.add_theme_font_size_override("font_size", 12)
	speaker_lbl.text = ""
	vbox.add_child(speaker_lbl)

	var body_lbl := Label.new()
	body_lbl.name = "RadioTextLabel"
	body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	body_lbl.add_theme_font_size_override("font_size", 13)
	body_lbl.text = ""
	vbox.add_child(body_lbl)

	add_child(panel)
	radio_panel = panel
	radio_speaker_label = speaker_lbl
	radio_text_label = body_lbl
	panel.visible = false
	panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_layout_top_panels()


func _layout_top_panels() -> void:
	var next_top: float = 118.0
	var top_b := get_node_or_null("TopBanner") as Control
	if top_b != null and top_b.visible:
		next_top = maxf(next_top, top_b.offset_top + maxf(top_b.size.y, top_b.offset_bottom - top_b.offset_top) + 8.0)
	if squad_toast_panel != null:
		var h_toast: float = maxf(40.0, squad_toast_panel.offset_bottom - squad_toast_panel.offset_top)
		squad_toast_panel.offset_top = next_top
		squad_toast_panel.offset_bottom = next_top + h_toast
		if squad_toast_panel.visible:
			next_top += maxf(h_toast, squad_toast_panel.size.y) + 8.0
	if boss_panel != null:
		var h_boss: float = maxf(72.0, boss_panel.offset_bottom - boss_panel.offset_top)
		boss_panel.offset_top = next_top
		boss_panel.offset_bottom = next_top + h_boss
		if boss_panel.visible:
			next_top += maxf(h_boss, boss_panel.size.y) + 8.0
	if radio_panel != null:
		var h_radio: float = maxf(68.0, radio_panel.offset_bottom - radio_panel.offset_top)
		radio_panel.offset_top = next_top
		radio_panel.offset_bottom = next_top + h_radio


func show_radio_beat(speaker: String, text: String, duration: float = 4.5) -> void:
	if text.strip_edges().is_empty():
		return
	if radio_panel == null:
		_create_radio_comms_ui()
	_radio_queue.append({
		"speaker": speaker if not speaker.strip_edges().is_empty() else "SGC COMMAND",
		"text": text,
		"duration": maxf(1.0, duration),
	})
	if not _radio_active:
		_play_next_radio_beat()


func is_radio_beat_visible() -> bool:
	return _radio_active and radio_panel != null and radio_panel.visible


func get_radio_queue_size() -> int:
	return _radio_queue.size()


func get_active_radio_speaker() -> String:
	return _radio_current_speaker


func get_active_radio_text() -> String:
	return _radio_current_text


func _play_next_radio_beat() -> void:
	if radio_panel == null or radio_speaker_label == null or radio_text_label == null:
		_radio_active = false
		_radio_queue.clear()
		return
	if _radio_queue.is_empty():
		_radio_active = false
		_radio_current_speaker = ""
		_radio_current_text = ""
		radio_panel.visible = false
		return
	var entry: Dictionary = _radio_queue.pop_front()
	_radio_active = true
	_radio_current_speaker = str(entry.get("speaker", "SGC COMMAND"))
	_radio_current_text = str(entry.get("text", ""))
	var dur: float = float(entry.get("duration", 4.5))
	_play_ui_sfx("_ui_radio_audio", "res://audio/sfx_radio_chirp.wav", -4.0)

	radio_speaker_label.text = "[RADIO // %s]" % _radio_current_speaker.to_upper()
	radio_text_label.text = _radio_current_text
	_layout_top_panels()
	radio_panel.visible = true

	if _radio_tween != null and _radio_tween.is_valid():
		_radio_tween.kill()
	_radio_tween = radio_panel.create_tween()
	_radio_tween.tween_property(radio_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_radio_tween.tween_interval(maxf(0.4, dur - 0.50))
	_radio_tween.tween_property(radio_panel, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_radio_tween.tween_callback(_play_next_radio_beat)


func _create_ammo_share_ui() -> void:
	ammo_share_label = Label.new()
	ammo_share_label.name = "AmmoSharePrompt"
	ammo_share_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	ammo_share_label.offset_left = -280
	ammo_share_label.offset_right = 280
	ammo_share_label.offset_top = -228
	ammo_share_label.offset_bottom = -196
	ammo_share_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ammo_share_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_share_label.add_theme_font_size_override("font_size", 17)
	ammo_share_label.add_theme_color_override("font_color", Color(0.5, 1.0, 0.8))
	ammo_share_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	ammo_share_label.add_theme_constant_override("shadow_outline_size", 6)
	add_child(ammo_share_label)


func _create_boss_bar_ui() -> void:
	if boss_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "BossStatusPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -260.0
	panel.offset_right = 260.0
	panel.offset_top = 170.0
	panel.offset_bottom = 242.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.04, 0.05, 0.88)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.95, 0.76, 0.22, 0.95)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	panel.add_child(vbox)

	boss_name_label = Label.new()
	boss_name_label.name = "BossNameLabel"
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name_label.add_theme_font_size_override("font_size", 13)
	boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	boss_name_label.text = "GOA'ULD SYSTEM LORD"
	vbox.add_child(boss_name_label)

	boss_hp_bar = ProgressBar.new()
	boss_hp_bar.name = "BossHealthBar"
	boss_hp_bar.custom_minimum_size = Vector2(480.0, 14.0)
	boss_hp_bar.show_percentage = false
	boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_fill := StyleBoxFlat.new()
	hp_fill.bg_color = Color(0.82, 0.16, 0.18, 0.95)
	boss_hp_bar.add_theme_stylebox_override("fill", hp_fill)
	vbox.add_child(boss_hp_bar)

	boss_shield_bar = ProgressBar.new()
	boss_shield_bar.name = "BossShieldBar"
	boss_shield_bar.custom_minimum_size = Vector2(480.0, 10.0)
	boss_shield_bar.show_percentage = false
	boss_shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh_fill := StyleBoxFlat.new()
	sh_fill.bg_color = Color(0.96, 0.78, 0.22, 0.95)
	boss_shield_bar.add_theme_stylebox_override("fill", sh_fill)
	vbox.add_child(boss_shield_bar)

	boss_shield_label = Label.new()
	boss_shield_label.name = "BossShieldLabel"
	boss_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_shield_label.add_theme_font_size_override("font_size", 11)
	boss_shield_label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.45))
	vbox.add_child(boss_shield_label)

	add_child(panel)
	boss_panel = panel
	boss_panel.visible = false


func _create_shock_flash_ui() -> void:
	if shock_flash_rect != null:
		return
	shock_flash_rect = ColorRect.new()
	shock_flash_rect.name = "ShockFlashOverlay"
	shock_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	shock_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shock_flash_rect.color = Color(1.0, 0.93, 0.72, 0.0)
	add_child(shock_flash_rect)


func flash_shock_overlay(intensity: float, duration: float = 1.6) -> void:
	if shock_flash_rect == null:
		_create_shock_flash_ui()
	shock_flash_alpha = maxf(shock_flash_alpha, clampf(intensity * 0.72, 0.0, 0.78))
	shock_flash_decay_rate = shock_flash_alpha / maxf(duration, 0.25)
	if shock_flash_rect != null:
		shock_flash_rect.color.a = shock_flash_alpha


func _update_shock_flash(delta: float) -> void:
	if shock_flash_rect == null:
		return
	if shock_flash_alpha > 0.0:
		shock_flash_alpha = maxf(0.0, shock_flash_alpha - shock_flash_decay_rate * delta)
		shock_flash_rect.color.a = shock_flash_alpha


func _create_wormhole_transit_ui() -> void:
	if wormhole_transit_rect != null:
		return
	wormhole_transit_rect = ColorRect.new()
	wormhole_transit_rect.name = "WormholeTransitOverlay"
	wormhole_transit_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	wormhole_transit_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wormhole_transit_rect.visible = false
	if ResourceLoader.exists("res://shaders/WormholeTransit.gdshader"):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/WormholeTransit.gdshader")
		mat.set_shader_parameter("intensity", 0.0)
		mat.set_shader_parameter("phase", 0.0)
		wormhole_transit_rect.material = mat
	else:
		wormhole_transit_rect.color = Color(0.18, 0.65, 1.0, 0.0)
	add_child(wormhole_transit_rect)


func play_wormhole_transit(duration_s: float = 0.95) -> void:
	if wormhole_transit_rect == null:
		_create_wormhole_transit_ui()
	wormhole_transit_duration = maxf(0.25, duration_s)
	wormhole_transit_elapsed = 0.0
	wormhole_transit_alpha = 0.96
	is_wormhole_transit_active = true
	if wormhole_transit_rect != null:
		wormhole_transit_rect.visible = true
		if wormhole_transit_rect.material is ShaderMaterial:
			var sm := wormhole_transit_rect.material as ShaderMaterial
			sm.set_shader_parameter("intensity", wormhole_transit_alpha)
			sm.set_shader_parameter("phase", 0.0)
		else:
			wormhole_transit_rect.color.a = wormhole_transit_alpha


func _update_wormhole_transit(delta: float) -> void:
	if not is_wormhole_transit_active or wormhole_transit_rect == null:
		return
	wormhole_transit_elapsed += delta
	var t: float = clampf(wormhole_transit_elapsed / maxf(0.25, wormhole_transit_duration), 0.0, 1.0)
	# Hold bright tunnel briefly during first 35%, then dissolve smoothly into destination world.
	wormhole_transit_alpha = 0.96 if t < 0.35 else (0.96 * (1.0 - (t - 0.35) / 0.65))
	if wormhole_transit_rect.material is ShaderMaterial:
		var sm := wormhole_transit_rect.material as ShaderMaterial
		sm.set_shader_parameter("intensity", maxf(0.0, wormhole_transit_alpha))
		sm.set_shader_parameter("phase", t)
	else:
		wormhole_transit_rect.color.a = maxf(0.0, wormhole_transit_alpha)
	if t >= 1.0:
		wormhole_transit_alpha = 0.0
		is_wormhole_transit_active = false
		wormhole_transit_rect.visible = false


func _update_boss_bar() -> void:
	if boss_panel == null:
		return
	if is_mission_ended:
		boss_panel.visible = false
		_layout_top_panels()
		return
	var enemies := MissionWorld.find(self, "Enemies")
	if enemies == null:
		boss_panel.visible = false
		_layout_top_panels()
		return
	var active_boss: Node = null
	for child: Node in enemies.get_children():
		if not is_instance_valid(child) or not child.has_method(&"is_boss"):
			continue
		if not bool(child.call(&"is_boss")):
			continue
		var health := child.get_node_or_null("HealthComponent") as HealthComponent
		if health == null or health.is_dead or health.is_vaporized:
			continue
		var alerted := int(child.get(&"awareness_level")) == JaffaPerception.Level.ALERTED
		var in_combat := int(child.get(&"current_state")) in [JaffaAI.State.COMBAT, JaffaAI.State.ATTACK, JaffaAI.State.MELEE, JaffaAI.State.COVER]
		var kara_active := int(child.get(&"kara_kesh_state")) != 0
		var damaged := health.current_health < health.max_health
		var close_enough := (
			is_instance_valid(local_player)
			and (child as Node3D).global_position.distance_to(local_player.global_position) <= 22.0
			and _has_line_of_sight_to_boss(local_player, child as Node3D)
		)
		if alerted or in_combat or kara_active or damaged or close_enough:
			active_boss = child
			break
	if active_boss == null:
		boss_panel.visible = false
		_layout_top_panels()
		return
	boss_panel.visible = true
	_layout_top_panels()
	var boss_health := active_boss.get_node_or_null("HealthComponent") as HealthComponent
	var boss_shield := active_boss.get_node_or_null("PersonalShield") as GoauldPersonalShield
	if boss_name_label != null:
		boss_name_label.text = str(active_boss.call(&"role_label"))
	if boss_hp_bar != null and boss_health != null:
		boss_hp_bar.max_value = maxf(1.0, boss_health.max_health)
		boss_hp_bar.value = boss_health.current_health
	if boss_shield_bar != null and boss_shield != null:
		boss_shield_bar.max_value = maxf(1.0, boss_shield.max_energy)
		boss_shield_bar.value = 0.0 if boss_shield.is_overloaded else boss_shield.energy
	if boss_shield_label != null:
		if boss_shield != null and boss_shield.is_active():
			boss_shield_label.text = "PERSONAL SHIELD ACTIVE — OVERLOAD WITH ZAT / STAFF / C4 OR SLOW MELEE [F]"
			boss_shield_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
		else:
			boss_shield_label.text = "SHIELD DOWN — VULNERABLE TO ALL FIRE"
			boss_shield_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.65))


func _has_line_of_sight_to_boss(player: Node3D, boss: Node3D) -> bool:
	if not player.is_inside_tree() or not boss.is_inside_tree():
		return false
	var world := player.get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		player.global_position + Vector3(0.0, 1.5, 0.0),
		boss.global_position + Vector3(0.0, 1.5, 0.0),
		1
	)
	var exclude: Array[RID] = []
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	if boss is CollisionObject3D:
		exclude.append((boss as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	return hit.is_empty()


func show_squad_order_toast(text: String, duration: float = 3.5) -> void:
	if squad_toast_panel == null or squad_toast_label == null:
		_create_squad_toast_ui()
	if squad_toast_panel == null or squad_toast_label == null:
		return

	squad_toast_label.text = text
	squad_toast_panel.visible = true

	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()

	toast_tween = squad_toast_panel.create_tween()
	toast_tween.tween_property(squad_toast_panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var stay_time: float = maxf(0.5, duration - 0.58)
	toast_tween.tween_interval(stay_time)
	toast_tween.tween_property(squad_toast_panel, "modulate:a", 0.0, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	toast_tween.tween_callback(func() -> void:
		if is_instance_valid(squad_toast_panel):
			squad_toast_panel.visible = false
	)


func open_radial_command_wheel(screen_pos: Vector2, world_target_pos: Vector3) -> void:
	if radial_wheel != null:
		radial_wheel.open_wheel(screen_pos, world_target_pos)


func update_radial_command_wheel(mouse_pos: Vector2) -> void:
	if radial_wheel != null and radial_wheel.is_wheel_active:
		radial_wheel.update_mouse_position(mouse_pos)


func update_radial_command_wheel_rel(mouse_rel: Vector2) -> void:
	if radial_wheel != null and radial_wheel.is_wheel_active:
		radial_wheel.update_mouse_direction(mouse_rel)


func get_radial_selected_command() -> int:
	if radial_wheel != null:
		return radial_wheel.get_selected_command()
	return -1


func close_radial_command_wheel() -> int:
	if radial_wheel != null:
		var cmd: int = radial_wheel.get_selected_command()
		radial_wheel.close_wheel()
		return cmd
	return -1


func is_radial_wheel_open() -> bool:
	return radial_wheel != null and radial_wheel.is_wheel_active


func bind_local_player(player: PlayerController3D) -> void:
	local_player = player
	if local_player == null or not is_inside_tree() or operative_label == null:
		return

	# Operative profile
	var class_names: Dictionary = {
		SGCNetworkManager.CLASS_SG3_HEAVY: "SG-3 HEAVY SUPPORT",
		SGCNetworkManager.CLASS_CARTER_TECH: "TECH SPECIALIST (CARTER)",
		SGCNetworkManager.CLASS_ONEILL_RECON: "POINTMAN RECON (O'NEILL)",
		SGCNetworkManager.CLASS_TEALC_JAFFA: "ALLIED JAFFA (TEAL'C)"
	}
	var c_name: String = SquadCatalog.member(player.squad_member_id).role.to_upper() if player.squad_slot_id >= 0 else class_names.get(player.class_id, "SGC OPERATIVE")
	if current_sector_id != "":
		operative_label.text = "%s [%s] • %s" % [player.player_callsign, c_name, current_sector_id.replace("_", " ")]
	else:
		operative_label.text = "%s [%s]" % [player.player_callsign, c_name]

	# Health component
	var health: HealthComponent = player.get_node_or_null("HealthComponent") as HealthComponent
	if health != null:
		if not health.health_changed.is_connected(_on_health_changed):
			health.health_changed.connect(_on_health_changed)
		if not health.stunned.is_connected(_on_player_stunned):
			health.stunned.connect(_on_player_stunned)
		if not health.recovered_from_stun.is_connected(_on_player_recovered):
			health.recovered_from_stun.connect(_on_player_recovered)
		if not health.damage_taken.is_connected(_on_player_damage_taken):
			health.damage_taken.connect(_on_player_damage_taken)
		if not health.bleedout_tick.is_connected(_on_bleedout_tick):
			health.bleedout_tick.connect(_on_bleedout_tick)
		if not health.downed.is_connected(_on_health_downed):
			health.downed.connect(_on_health_downed)
		if not health.revived.is_connected(_on_health_revived):
			health.revived.connect(_on_health_revived)
		_on_health_changed(health.current_health, health.max_health)

	if not player.player_downed.is_connected(_on_local_player_downed):
		player.player_downed.connect(_on_local_player_downed)
	if not player.player_revived.is_connected(_on_local_player_revived):
		player.player_revived.connect(_on_local_player_revived)
	if not player.player_died.is_connected(_on_local_player_died):
		player.player_died.connect(_on_local_player_died)
	if not player.revive_progress_changed.is_connected(_on_revive_progress_changed):
		player.revive_progress_changed.connect(_on_revive_progress_changed)
	if player.has_signal(&"combat_hit_confirmed") and not player.is_connected(&"combat_hit_confirmed", _on_combat_hit_confirmed):
		player.connect(&"combat_hit_confirmed", _on_combat_hit_confirmed)

	# Active weapon
	_update_weapon_display()
	if dev_console != null:
		dev_console.bind_player(local_player)


func _process(delta: float) -> void:
	if ammo_share_label != null:
		_prompt_poll_timer -= delta
		if _prompt_poll_timer <= 0.0 or delta <= 0.0:
			_prompt_poll_timer = 0.065
			var prompt := ""
			if is_instance_valid(local_player) and not is_mission_ended:
				var ammo_prompt: String = local_player.ammo_share_prompt()
				var aid_prompt: String = local_player.field_aid_prompt()
				if not ammo_prompt.is_empty() and not aid_prompt.is_empty():
					if ammo_prompt.begins_with("[") and aid_prompt.begins_with("["):
						prompt = ammo_prompt + "  |  " + aid_prompt
					elif aid_prompt.begins_with("["):
						prompt = aid_prompt
					else:
						prompt = ammo_prompt
				elif not ammo_prompt.is_empty():
					prompt = ammo_prompt
				elif not aid_prompt.is_empty():
					prompt = aid_prompt
				else:
					prompt = local_player.close_quarters_prompt()
			if ammo_share_label.text != prompt:
				ammo_share_label.text = prompt
			ammo_share_label.visible = not prompt.is_empty()
	if not is_mission_ended:
		mission_seconds += delta
	heat_pulse_time += delta * 6.0
	if local_player != null:
		if operative_label != null and (operative_label.text == "" or operative_label.text.begins_with("OPERATIVE [")):
			bind_local_player(local_player)
		_update_weapon_display()
	_update_damage_vignette(delta)
	_update_hitmarker_and_indicators(delta)
	_update_shock_flash(delta)
	_update_wormhole_transit(delta)
	_update_boss_bar()
	_qual_poll_timer -= delta
	if _qual_poll_timer <= 0.0 or delta <= 0.0:
		_qual_poll_timer = 0.12
		_update_qualification_coach()
	if crosshair_overlay != null:
		crosshair_overlay.queue_redraw()


func _on_health_downed() -> void:
	if local_player != null:
		_on_local_player_downed(local_player.peer_id)


func _on_health_revived() -> void:
	if local_player != null:
		_on_local_player_revived(local_player.peer_id)


func _on_local_player_died(pid: int) -> void:
	var gateroom := MissionWorld.find(self, "GateRoom")
	if gateroom != null and gateroom.has_method("_check_squad_status"):
		gateroom.call_deferred("_check_squad_status", pid)
	elif not is_mission_ended:
		show_defeat()


func _on_local_player_downed(_peer_id: int) -> void:
	if downed_label != null:
		downed_label.visible = true
		downed_label.text = "⚠️ DOWNED! BLEEDING OUT (20s) ⚠️"


func _on_local_player_revived(_peer_id: int) -> void:
	if downed_label != null:
		downed_label.visible = false


func _on_bleedout_tick(seconds_left: float) -> void:
	if downed_label != null and local_player != null and local_player.health_component != null and local_player.health_component.is_downed:
		downed_label.visible = true
		downed_label.text = "⚠️ DOWNED! BLEEDING OUT (%ds) ⚠️" % int(ceil(seconds_left))


func _on_revive_progress_changed(progress: float) -> void:
	if revive_bar != null:
		if progress > 0.0:
			revive_bar.visible = true
			revive_bar.value = progress * 100.0
			if revive_label != null:
				var prefix: String = "FIELD MEDIC REVIVE..." if (local_player != null and local_player.is_field_medic()) else "REVIVING SQUADMATE..."
				revive_label.text = "%s (%d%%)" % [prefix, int(progress * 100.0)]
		else:
			revive_bar.visible = false


func _on_player_damage_taken(amount: float, source: Node, _type: String) -> void:
	flash_alpha = clampf(amount * 0.02, 0.25, 0.8)
	if source is Node3D and is_instance_valid(source) and local_player != null and source != local_player:
		register_damage_direction((source as Node3D).global_position, amount >= 30.0)


func _play_ui_sfx(slot_prop: StringName, res_path: String, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if not ResourceLoader.exists(res_path):
		return
	var asp := get(slot_prop) as AudioStreamPlayer
	if asp == null or not is_instance_valid(asp):
		asp = AudioStreamPlayer.new()
		asp.name = "UIHitAudio" if slot_prop == &"_ui_hit_audio" else "UIRadioAudio"
		if AudioServer.get_bus_index(&"UI") != -1:
			asp.bus = &"UI"
		add_child(asp)
		set(slot_prop, asp)
	asp.stream = load(res_path)
	asp.volume_db = volume_db
	asp.play()


func _on_combat_hit_confirmed(hit_kind: int) -> void:
	_hitmarker_kind = hit_kind
	_hitmarker_duration = 0.24 if hit_kind in [HealthComponent.HIT_KIND_KILL, HealthComponent.HIT_KIND_SHIELD_OVERLOAD] else 0.16
	_hitmarker_timer = _hitmarker_duration
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_hit_sfx_msec >= 55:
		_last_hit_sfx_msec = now_msec
		var sfx_path: String = "res://audio/sfx_hitmarker.wav"
		var vol_db: float = -2.0
		if hit_kind == HealthComponent.HIT_KIND_KILL or hit_kind == HealthComponent.HIT_KIND_SHIELD_OVERLOAD:
			sfx_path = "res://audio/sfx_hitmarker_kill.wav"
			vol_db = -1.0
		elif hit_kind == HealthComponent.HIT_KIND_SHIELD_BLOCKED:
			sfx_path = "res://audio/sfx_shield_deflect.wav"
			vol_db = -6.0
		_play_ui_sfx(&"_ui_hit_audio", sfx_path, vol_db)


func get_hitmarker_timer() -> float:
	return _hitmarker_timer


func get_hitmarker_kind() -> int:
	return _hitmarker_kind


func register_damage_direction(source_world_pos: Vector3, is_heavy: bool = false) -> void:
	var new_bearing: float = _damage_bearing_rad(source_world_pos)
	for entry: Dictionary in _damage_indicators:
		var prev_bearing: float = _damage_bearing_rad(entry.get("world_pos", source_world_pos))
		if absf(wrapf(new_bearing - prev_bearing, -PI, PI)) <= 0.31:
			entry["world_pos"] = source_world_pos
			entry["duration"] = 1.15
			entry["timer"] = 1.15
			entry["is_heavy"] = is_heavy or bool(entry.get("is_heavy", false))
			return
	if _damage_indicators.size() >= 6:
		_damage_indicators.pop_front()
	_damage_indicators.append({
		"world_pos": source_world_pos,
		"timer": 1.15,
		"duration": 1.15,
		"is_heavy": is_heavy,
	})


func get_damage_indicator_count() -> int:
	return _damage_indicators.size()


func get_damage_indicator_angles() -> Array[float]:
	var angles: Array[float] = []
	for entry: Dictionary in _damage_indicators:
		angles.append(_damage_bearing_rad(entry.get("world_pos", Vector3.ZERO)))
	return angles


func _damage_bearing_rad(world_pos: Vector3) -> float:
	if local_player == null or not is_instance_valid(local_player):
		return 0.0
	var ref_origin: Vector3 = local_player.global_position
	var ref_basis: Basis = local_player.global_basis
	if local_player.camera != null and is_instance_valid(local_player.camera) and local_player.camera.is_inside_tree():
		ref_origin = local_player.global_position
		ref_basis = local_player.camera.global_basis
	var flat_dir: Vector3 = world_pos - ref_origin
	flat_dir.y = 0.0
	if flat_dir.length_squared() < 0.0001:
		return 0.0
	flat_dir = flat_dir.normalized()
	var fwd: Vector3 = -ref_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var right: Vector3 = ref_basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	return atan2(flat_dir.dot(right), flat_dir.dot(fwd))


func _update_hitmarker_and_indicators(delta: float) -> void:
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
	if not _damage_indicators.is_empty():
		var surviving: Array[Dictionary] = []
		for entry: Dictionary in _damage_indicators:
			var t: float = float(entry.get("timer", 0.0)) - delta
			if t > 0.0:
				entry["timer"] = t
				surviving.append(entry)
		_damage_indicators = surviving


func _update_damage_vignette(delta: float) -> void:
	if damage_vignette == null:
		return

	var health_ratio: float = 1.0
	if local_player != null and local_player.health_component != null and local_player.health_component.max_health > 0.0:
		health_ratio = local_player.health_component.current_health / local_player.health_component.max_health

	var target_alpha: float = 0.0
	if health_ratio < 0.30:
		vignette_pulse_time += delta * 5.0
		var pulse: float = (sin(vignette_pulse_time) + 1.0) * 0.5
		var urgency: float = 1.0 - (health_ratio / 0.30)
		target_alpha = lerpf(0.35, 0.85, urgency) * lerpf(0.7, 1.0, pulse)

	if flash_alpha > 0.0:
		flash_alpha = maxf(0.0, flash_alpha - 3.5 * delta)
		target_alpha = maxf(target_alpha, flash_alpha)

	damage_vignette.modulate.a = target_alpha


func _update_weapon_display() -> void:
	if local_player == null or local_player.current_weapon == null:
		return

	var weapon: WeaponBase = local_player.current_weapon
	weapon_name_label.text = weapon.display_name.to_upper()
	var slot_text: String = "[1] PRIMARY" if local_player.active_slot == 1 else "[2] SIDEARM"
	slot_label.text = slot_text

	if weapon.uses_heat:
		if heat_container != null:
			heat_container.visible = true
		_bind_energy_weapon(weapon)
		_update_heat_gauge(weapon)
		var target_col: Color
		if weapon.is_overheated:
			ammo_label.text = "VENTING..."
			target_col = Color(1.0, 0.2, 0.2)
		else:
			ammo_label.text = "%d%% HEAT" % int(weapon.current_heat)
			target_col = Color(1.0, 0.75, 0.2) if (weapon.is_plasma or weapon.weapon_id == "staff_weapon") else Color(0.3, 0.85, 1.0)
		if target_col != _last_ammo_color:
			_last_ammo_color = target_col
			ammo_label.add_theme_color_override("font_color", target_col)
	else:
		if heat_container != null:
			heat_container.visible = false
		if _last_ammo_color != Color.WHITE:
			_last_ammo_color = Color.WHITE
			ammo_label.add_theme_color_override("font_color", Color.WHITE)
		if weapon.is_reloading:
			ammo_label.text = "RELOADING..."
		else:
			ammo_label.text = "%d / %d" % [weapon.current_ammo, weapon.reserve_ammo]

	if local_player.squad_slot_id >= 0:
		var entries: Array[String] = []
		var counts := {"c4": local_player.c4_charges_remaining, "claymore": local_player.claymore_charges, "smoke": local_player.smoke_grenades_count, "shield": local_player.deployable_shields_count, "knife": local_player.throwing_knives_count, "medkit": local_player.medkit_charges}
		for i in range(2):
			var id := str(local_player.squad_loadout.gadgets[i])
			var status := "%ds" % int(ceil(local_player.turret_cooldown)) if id == "turret" and local_player.turret_cooldown > 0 else ("READY" if id == "turret" else str(counts.get(id, 0)) + " LEFT")
			entries.append("[%s] %s • %s" % [_bindings().binding_text("gadget" if i == 0 else "gadget_two"), SquadCatalog.equipment(id).label.to_upper(), status])
		gadget_label.text = "  |  ".join(entries)
		gadget_label.modulate = Color("b6d5bc")
		return
	# Gadget display
	if local_player.class_id == SGCNetworkManager.CLASS_SG3_HEAVY:
		if local_player.turret_cooldown > 0.0:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + ".50 CAL COOLDOWN (%ds)" % int(ceil(local_player.turret_cooldown))
			gadget_label.modulate = Color(0.7, 0.7, 0.7)
		else:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "DEPLOY .50 CAL TRIPOD"
			gadget_label.modulate = Color(0.4, 0.9, 0.5)
	elif local_player.class_id == SGCNetworkManager.CLASS_ONEILL_RECON:
		var has_c4: bool = local_player.active_c4 != null and is_instance_valid(local_player.active_c4)
		if has_c4:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "DETONATE C4 SATCHEL"
			gadget_label.modulate = Color(1.0, 0.4, 0.2)
		elif local_player.c4_charges_remaining > 0:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "THROW C4 (%d LEFT)" % local_player.c4_charges_remaining
			gadget_label.modulate = Color(0.4, 0.9, 0.5)
		else:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "C4 DEPLETED (0/%d)" % local_player.MAX_C4_CHARGES
			gadget_label.modulate = Color(0.7, 0.7, 0.7)
	elif local_player.class_id == SGCNetworkManager.CLASS_CARTER_TECH:
		if local_player.medkit_charges > 0:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "FIELD MEDKIT (%d/%d)" % [local_player.medkit_charges, local_player.MAX_MEDKIT_CHARGES]
			gadget_label.modulate = Color(0.4, 0.9, 0.5)
		else:
			gadget_label.text = "[" + _bindings().binding_text("gadget") + "] " + "MEDKITS DEPLETED (0/%d)" % local_player.MAX_MEDKIT_CHARGES
			gadget_label.modulate = Color(0.7, 0.7, 0.7)
	else:
		gadget_label.text = "HEAT ARSENAL"
		gadget_label.modulate = Color(1.0, 0.85, 0.35)

	# Append shared tactical kit indicators
	gadget_label.text += "  |  [%s] CLAYMORE (%d/%d)  |  [%s] SHIELD (%d/%d)  |  [%s] SMOKE (%d/%d)  |  [%s] KNIFE (%d/%d)" % [
		_bindings().binding_text("plant_claymore"), local_player.claymore_charges, local_player.MAX_CLAYMORE_CHARGES,
		_bindings().binding_text("deploy_shield"), local_player.deployable_shields_count, local_player.MAX_DEPLOYABLE_SHIELDS,
		_bindings().binding_text("throw_smoke"), local_player.smoke_grenades_count, local_player.MAX_SMOKE_GRENADES,
		_bindings().binding_text("throw_knife"), local_player.throwing_knives_count, local_player.MAX_THROWING_KNIVES,
	]


func _ensure_heat_ui_exists() -> void:
	if heat_container != null:
		return
	if ammo_panel == null:
		return
	var vbox := ammo_panel.get_node_or_null("VBox") as VBoxContainer
	if vbox == null:
		return

	heat_container = VBoxContainer.new()
	heat_container.name = "HeatContainer"
	heat_container.visible = false
	heat_container.add_theme_constant_override("separation", 2)

	if gadget_label != null:
		vbox.add_child(heat_container)
		vbox.move_child(heat_container, gadget_label.get_index())
	else:
		vbox.add_child(heat_container)

	heat_bar = ProgressBar.new()
	heat_bar.name = "HeatBar"
	heat_bar.custom_minimum_size = Vector2(0, 16)
	heat_bar.max_value = 100.0
	heat_bar.value = 0.0
	heat_bar.show_percentage = false
	heat_container.add_child(heat_bar)

	heat_label = Label.new()
	heat_label.name = "HeatLabel"
	heat_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	heat_label.text = "HEAT: 0%"
	heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heat_label.add_theme_font_size_override("font_size", 11)
	heat_bar.add_child(heat_label)

	heat_warning_label = Label.new()
	heat_warning_label.name = "HeatWarningLabel"
	heat_warning_label.text = "OVERHEATING / VENTING..."
	heat_warning_label.visible = false
	heat_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heat_warning_label.add_theme_font_size_override("font_size", 11)
	heat_warning_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))
	heat_container.add_child(heat_warning_label)


func _bind_energy_weapon(weapon: WeaponBase) -> void:
	if current_bound_weapon == weapon:
		return
	if current_bound_weapon != null and is_instance_valid(current_bound_weapon):
		if current_bound_weapon.heat_changed.is_connected(_on_weapon_heat_changed):
			current_bound_weapon.heat_changed.disconnect(_on_weapon_heat_changed)
	current_bound_weapon = weapon
	if weapon != null and weapon.uses_heat:
		if not weapon.heat_changed.is_connected(_on_weapon_heat_changed):
			weapon.heat_changed.connect(_on_weapon_heat_changed)


func _on_weapon_heat_changed(cur_heat: float, overheated: bool) -> void:
	if current_bound_weapon != null:
		_apply_heat_state(cur_heat, overheated, current_bound_weapon)


func _update_heat_gauge(weapon: WeaponBase) -> void:
	_apply_heat_state(weapon.current_heat, weapon.is_overheated, weapon)


func _apply_heat_state(cur_heat: float, overheated: bool, weapon: WeaponBase) -> void:
	if heat_bar != null:
		heat_bar.max_value = 100.0
		heat_bar.value = cur_heat

		# Authentic orange (Staff) or blue (Zat) heat meter
		if _heat_fill_stylebox == null:
			if heat_bar.has_theme_stylebox_override("fill"):
				_heat_fill_stylebox = heat_bar.get_theme_stylebox("fill") as StyleBoxFlat
			elif heat_bar.has_theme_stylebox("fill"):
				_heat_fill_stylebox = heat_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
			if _heat_fill_stylebox == null:
				_heat_fill_stylebox = StyleBoxFlat.new()
				_heat_fill_stylebox.corner_radius_top_left = 4
				_heat_fill_stylebox.corner_radius_top_right = 4
				_heat_fill_stylebox.corner_radius_bottom_right = 4
				_heat_fill_stylebox.corner_radius_bottom_left = 4
			heat_bar.add_theme_stylebox_override("fill", _heat_fill_stylebox)

		if weapon.is_zat or weapon.weapon_id == "zat":
			# Electric Goa'uld blue arc
			var base_blue := Color(0.2, 0.75, 1.0, 1.0)
			_heat_fill_stylebox.bg_color = base_blue.lerp(Color(0.55, 0.35, 1.0, 1.0), cur_heat / 100.0)
		else:
			# Liquid Naquadah fiery orange plasma
			var base_orange := Color(1.0, 0.55, 0.1, 1.0)
			_heat_fill_stylebox.bg_color = base_orange.lerp(Color(1.0, 0.2, 0.08, 1.0), cur_heat / 100.0)

	if heat_label != null:
		heat_label.text = "HEAT: %d%%" % int(cur_heat)

	if heat_warning_label != null:
		if overheated:
			heat_warning_label.visible = true
			heat_warning_label.text = "OVERHEATING / VENTING..."
			var flash_bright: bool = (int(heat_pulse_time) % 2) == 0
			heat_warning_label.modulate = Color(1.0, 0.15, 0.15, 1.0) if flash_bright else Color(1.0, 0.55, 0.55, 0.3)
		else:
			heat_warning_label.visible = false


## Computes current operative stance multiplier for spread & crosshair calculation.
func get_stance_multiplier() -> float:
	if local_player == null:
		return 1.0

	# 1. Mounted on .50 cal tripod / deployed: 99% laser accuracy pinpoint
	if local_player.mounted_turret != null and is_instance_valid(local_player.mounted_turret):
		return 0.01

	if local_player.is_aiming_down_sights and local_player.is_crouching:
		return PlayerController3D.SPREAD_MULT_CROUCH_ADS
	if local_player.is_aiming_down_sights:
		return 0.35
	if local_player.is_crouching:
		return 0.40
	if local_player.velocity.length() > 2.0:
		return 1.8
	return 0.75


func get_current_weapon_spread() -> float:
	if local_player != null and local_player.current_weapon != null:
		return local_player.current_weapon.current_spread_deg
	return 2.0


func get_effective_spread() -> float:
	return get_current_weapon_spread() * get_stance_multiplier()


func get_crosshair_gap() -> float:
	var eff_spread: float = get_effective_spread()
	var is_mounted: bool = (local_player != null and local_player.mounted_turret != null and is_instance_valid(local_player.mounted_turret))
	if is_mounted or eff_spread < 0.1:
		return 2.0
	# Proportional to current_spread_deg * stance_multiplier
	return clampf(eff_spread * 6.0, 2.0, 120.0)


func _draw() -> void:
	if crosshair_overlay != null:
		crosshair_overlay.queue_redraw()


func _draw_crosshair(ci: Control) -> void:
	if ci == null or not is_inside_tree() or is_mission_ended:
		return
	if pause_menu != null and pause_menu.visible:
		return
	if keybindings_modal != null and keybindings_modal.visible:
		return
	if local_player != null and local_player.health_component != null and local_player.health_component.is_dead:
		return

	var v_size: Vector2 = ci.get_viewport_rect().size
	if v_size == Vector2.ZERO:
		v_size = Vector2(1280, 720)

	var aim_pos: Vector2 = Vector2.ZERO
	if crosshair_override_pos != Vector2.ZERO:
		aim_pos = crosshair_override_pos
	elif local_player != null and local_player.is_aiming_down_sights:
		aim_pos = v_size * 0.5
	elif local_player != null and local_player.camera != null and local_player.camera.is_inside_tree() and local_player.current_aim_target != Vector3.ZERO:
		if not local_player.camera.is_position_behind(local_player.current_aim_target):
			aim_pos = local_player.camera.unproject_position(local_player.current_aim_target)
		else:
			aim_pos = ci.get_viewport().get_mouse_position()
	else:
		aim_pos = ci.get_viewport().get_mouse_position()

	if aim_pos == Vector2.ZERO or aim_pos.x < 0.0 or aim_pos.y < 0.0 or aim_pos.x > v_size.x or aim_pos.y > v_size.y:
		aim_pos = v_size * 0.5

	var is_mounted: bool = (local_player != null and local_player.mounted_turret != null and is_instance_valid(local_player.mounted_turret))
	var gap: float = get_crosshair_gap()
	var pip_len: float = 3.0 if is_mounted else 7.0
	var pip_width: float = 2.0

	var draw_col: Color = crosshair_color
	if is_mounted:
		# Laser pinpoint accuracy indicator
		draw_col = Color(0.2, 1.0, 0.45, 0.95)

	# 1. Center pinpoint dot
	ci.draw_circle(aim_pos, 1.5, draw_col)

	# 2. Render 4 pips: Top, Bottom, Left, Right around center/aim target
	# Top pip
	ci.draw_line(Vector2(aim_pos.x, aim_pos.y - gap - pip_len), Vector2(aim_pos.x, aim_pos.y - gap), crosshair_shadow_color, pip_width + 2.0)
	ci.draw_line(Vector2(aim_pos.x, aim_pos.y - gap - pip_len), Vector2(aim_pos.x, aim_pos.y - gap), draw_col, pip_width)

	# Bottom pip
	ci.draw_line(Vector2(aim_pos.x, aim_pos.y + gap), Vector2(aim_pos.x, aim_pos.y + gap + pip_len), crosshair_shadow_color, pip_width + 2.0)
	ci.draw_line(Vector2(aim_pos.x, aim_pos.y + gap), Vector2(aim_pos.x, aim_pos.y + gap + pip_len), draw_col, pip_width)

	# Left pip
	ci.draw_line(Vector2(aim_pos.x - gap - pip_len, aim_pos.y), Vector2(aim_pos.x - gap, aim_pos.y), crosshair_shadow_color, pip_width + 2.0)
	ci.draw_line(Vector2(aim_pos.x - gap - pip_len, aim_pos.y), Vector2(aim_pos.x - gap, aim_pos.y), draw_col, pip_width)

	# Right pip
	ci.draw_line(Vector2(aim_pos.x + gap, aim_pos.y), Vector2(aim_pos.x + gap + pip_len, aim_pos.y), crosshair_shadow_color, pip_width + 2.0)
	ci.draw_line(Vector2(aim_pos.x + gap, aim_pos.y), Vector2(aim_pos.x + gap + pip_len, aim_pos.y), draw_col, pip_width)

	# 3. Authoritative Hitmarker X-ticks around aim_pos
	if _hitmarker_timer > 0.0:
		var hm_alpha: float = clampf(_hitmarker_timer / maxf(_hitmarker_duration, 0.01), 0.0, 1.0)
		var hm_col: Color = Color(0.98, 0.98, 1.0, hm_alpha)
		if _hitmarker_kind == HealthComponent.HIT_KIND_KILL:
			hm_col = Color(1.0, 0.24, 0.22, hm_alpha)
		elif _hitmarker_kind == HealthComponent.HIT_KIND_SHIELD_OVERLOAD:
			hm_col = Color(0.28, 0.92, 1.0, hm_alpha)
		elif _hitmarker_kind == HealthComponent.HIT_KIND_SHIELD_BLOCKED:
			hm_col = Color(1.0, 0.78, 0.22, hm_alpha)
		var hm_shadow := Color(0.0, 0.0, 0.0, hm_alpha * 0.72)
		var inner_r: float = 5.5
		var outer_r: float = 15.5 if _hitmarker_kind in [HealthComponent.HIT_KIND_KILL, HealthComponent.HIT_KIND_SHIELD_OVERLOAD] else 12.5
		var hm_w: float = 3.0 if _hitmarker_kind == HealthComponent.HIT_KIND_KILL else 2.4
		for diag: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var p_in: Vector2 = aim_pos + diag * inner_r
			var p_out: Vector2 = aim_pos + diag * outer_r
			ci.draw_line(p_in, p_out, hm_shadow, hm_w + 2.0)
			ci.draw_line(p_in, p_out, hm_col, hm_w)

	# 4. Directional Damage Threat Arcs centered on viewport
	if not _damage_indicators.is_empty() and local_player != null:
		var center: Vector2 = v_size * 0.5
		var ring_r: float = 86.0
		for entry: Dictionary in _damage_indicators:
			var bearing: float = _damage_bearing_rad(entry.get("world_pos", Vector3.ZERO))
			var canvas_a: float = bearing - PI * 0.5
			var is_heavy: bool = bool(entry.get("is_heavy", false))
			var half_span: float = 0.28 if is_heavy else 0.20
			var ind_alpha: float = clampf(float(entry.get("timer", 0.0)) / maxf(float(entry.get("duration", 1.15)), 0.01), 0.0, 1.0) * 0.88
			var ind_w: float = 6.0 if is_heavy else 4.0
			var arc_col := Color(1.0, 0.16, 0.12, ind_alpha)
			var arc_shadow := Color(0.05, 0.0, 0.0, ind_alpha * 0.7)
			ci.draw_arc(center, ring_r, canvas_a - half_span, canvas_a + half_span, 12, arc_shadow, ind_w + 2.5, true)
			ci.draw_arc(center, ring_r, canvas_a - half_span, canvas_a + half_span, 12, arc_col, ind_w, true)
			var radial := Vector2(cos(canvas_a), sin(canvas_a))
			var tangent := Vector2(-radial.y, radial.x)
			var tip: Vector2 = center + radial * (ring_r + (11.0 if is_heavy else 8.0))
			var leg_a: Vector2 = center + radial * (ring_r + 1.5) + tangent * 6.5
			var leg_b: Vector2 = center + radial * (ring_r + 1.5) - tangent * 6.5
			ci.draw_colored_polygon(PackedVector2Array([tip, leg_a, leg_b]), arc_col)


func _on_health_changed(cur: float, max_h: float) -> void:
	health_bar.max_value = max_h
	health_bar.value = cur
	health_label.text = "%d / %d" % [int(cur), int(max_h)]


func _on_player_stunned(duration_s: float) -> void:
	stun_label.visible = true
	stun_label.text = "⚡ ELECTRICAL STUN: %.0fs ⚡" % duration_s


func _on_player_recovered() -> void:
	stun_label.visible = false


# --- Wave Manager Signals ---
func _wave_header_text(wave_num: int) -> String:
	var target_waves: int = 3
	var world: Node = get_parent()
	if world != null and world.get("wave_manager") != null:
		target_waves = int(world.wave_manager.target_activations)
	if wave_num > target_waves:
		return "ENDLESS WAVE %d | EVAC READY (OR HOLD)" % wave_num
	return "INCURSION %d | MINIMUM %d" % [wave_num, target_waves]


func _enemies_status_suffix() -> String:
	if _base_compromise_progress <= 0.01 and _contested_sectors.is_empty():
		return ""
	var pct: int = int(round(_base_compromise_progress * 100.0))
	if _control_room_contested:
		return " | BREACH: CONTROL ROOM (%d%%)" % pct
	if not _contested_sectors.is_empty():
		return " | BASE BREACH: %s (%d%%)" % [_contested_sectors[0].replace("_", " "), pct]
	return " | BASE COMPROMISE: %d%%" % pct


func on_base_compromise_changed(progress: float, sectors: PackedStringArray, control_room: bool) -> void:
	_base_compromise_progress = clampf(progress, 0.0, 1.0)
	_contested_sectors = sectors.duplicate()
	_control_room_contested = control_room
	if enemies_label == null:
		return
	var base_text: String = enemies_label.text.split(" | ")[0]
	enemies_label.text = base_text + _enemies_status_suffix()


func on_wave_started(wave_num: int, enemy_count: int) -> void:
	_last_reported_wave_enemies = enemy_count
	wave_label.text = _wave_header_text(wave_num)
	var hostile_type := "JAFFA SHOCK GUARDS" if wave_num >= 3 else "JAFFA GUARDS"
	enemies_label.text = ("HOSTILES: %d %s" % [enemy_count, hostile_type]) + _enemies_status_suffix()
	match wave_num:
		1:
			objective_label.text = "FOOTHOLD IN PROGRESS - HOLD GATE ROOM & STOP BASE INCURSION!"
		2:
			objective_label.text = "ESCALATING ASSAULT - GUARD CONTROL ROOM & CORRIDOR FLANKS!"
		3:
			objective_label.text = "⚠️ OVERWHELMING SHOCK ASSAULT! HOLD CONTROL ROOM TO UNLOCK EVAC!"
		4:
			objective_label.text = "🚨 ENDLESS FOOTHOLD BREACH! HOLD SGC FOR SCORE OR DIAL ALPHA SITE!"
		_:
			objective_label.text = "ENDLESS BREACH WAVE %d — RESIST TAKEOVER OR EVACUATE TO ALPHA SITE!" % wave_num


func on_jaffa_count_changed(enemies_remaining: int, wave_num: int) -> void:
	var world: Node = get_parent()
	if world != null and world.get("wave_manager") != null:
		var wm: Node = world.get("wave_manager")
		total_kills = maxi(total_kills, int(wm.get("total_hostiles_eliminated")))
	elif _last_reported_wave_enemies >= 0 and enemies_remaining < _last_reported_wave_enemies:
		total_kills += _last_reported_wave_enemies - enemies_remaining
	_last_reported_wave_enemies = enemies_remaining
	wave_label.text = _wave_header_text(wave_num)
	var hostile_type := "JAFFA SHOCK GUARDS" if wave_num >= 3 else "JAFFA GUARDS"
	enemies_label.text = ("HOSTILES: %d %s" % [enemies_remaining, hostile_type]) + _enemies_status_suffix()


func on_wave_cleared(wave_num: int, intermission_s: float) -> void:
	_last_reported_wave_enemies = 0
	wave_label.text = "WAVE %d CLEARED!" % wave_num
	enemies_label.text = "HOSTILES ELIMINATED" + _enemies_status_suffix()
	objective_label.text = "INTERMISSION: %.0fs UNTIL NEXT ASSAULT" % intermission_s


func on_all_waves_defeated() -> void:
	wave_label.text = "ALL WAVES CLEARED! ENDLESS HOLD AVAILABLE"
	enemies_label.text = "EVAC AUTHORIZED" + _enemies_status_suffix()
	objective_label.text = "OUTBOUND READY! DIAL ALPHA SITE BEFORE NEXT WAVE (OR HOLD ENDLESS)!"


func on_wormhole_timer_tick(seconds_left: float, _total_duration: float) -> void:
	if objective_label != null:
		var mins := int(seconds_left) / 60
		var secs := int(seconds_left) % 60
		objective_label.text = "INBOUND WORMHOLE: %02d:%02d [IRIS JAMMED OPEN] - HOLD GATE ROOM!" % [mins, secs]
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.2))


func on_intermission_tick(seconds_left: int) -> void:
	if objective_label != null:
		var mins := seconds_left / 60
		var secs := seconds_left % 60
		objective_label.text = "INTER-GATE RECHARGE: %02d:%02d - RESUPPLY AT ARMORY & HOLD CORRIDORS" % [mins, secs]
		objective_label.add_theme_color_override("font_color", Color(0.2, 0.85, 1.0))


func on_iris_malfunction() -> void:
	if wave_label != null:
		wave_label.text = "RED ALERT: IRIS MALFUNCTION!"
		wave_label.add_theme_color_override("font_color", Color(1.0, 0.15, 0.15))
	if objective_label != null:
		objective_label.text = "UNAUTHORIZED INCOMING WORMHOLE! TRINIUM IRIS JAMMED AT 0%!"


func update_iris_repair_stage(completed: int, stage_name: String, total_progress: float) -> void:
	if objective_label != null:
		var percent := int(round(total_progress * 100.0))
		if completed >= 3:
			objective_label.text = "TRINIUM IRIS SECURED (100%) - HOSTILE BREACH BLOCKED!"
			objective_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
		else:
			objective_label.text = "IRIS REPAIR [%d/3 SAVED] (%d%%): %s" % [completed, percent, stage_name.to_upper()]
			objective_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))


func update_objective(text: String, color: Color = Color.WHITE) -> void:
	if objective_label != null:
		objective_label.text = text
		objective_label.add_theme_color_override("font_color", color)


func update_mission_countdown(label: String, remaining: float, running: bool) -> void:
	if mission_countdown_panel == null:
		return
	mission_countdown_panel.visible = running and not is_mission_ended
	if not mission_countdown_panel.visible:
		return
	var seconds := ceili(maxf(0.0, remaining))
	mission_countdown_label.text = "%s\n%02d:%02d" % [label, seconds / 60, seconds % 60]
	mission_countdown_label.modulate = Color(1.0, 0.3, 0.25) if seconds <= 30 else Color(1.0, 0.8, 0.25)


func on_lab_patch_objective_started() -> void:
	if wave_label != null:
		wave_label.text = "DIALING BUFFER LOCKED!"
		wave_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.1))
	if objective_label != null:
		objective_label.text = "COMPUTER UPGRADE REQUIRED: RETRIEVE LAB ROM, THEN UPLOAD AT THE CONTROL ROOM!"
		objective_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))


# --- DHD Dialing Mini-Game ---
func bind_dhd(dhd: DHDDialer) -> void:
	current_dhd = dhd
	if current_dhd == null:
		return

	if not current_dhd.dialing_engaged.is_connected(_on_dhd_engaged):
		current_dhd.dialing_engaged.connect(_on_dhd_engaged)
		current_dhd.chevron_advanced.connect(_on_chevron_advanced)
		current_dhd.phase_changed.connect(_on_dhd_phase_changed)
		current_dhd.gdo_beat_advanced.connect(_on_gdo_beat_advanced)
		current_dhd.glyph_error.connect(_on_glyph_error)
		current_dhd.gdo_verified.connect(_on_gdo_verified)
		current_dhd.sequence_completed.connect(_on_dhd_completed)
		current_dhd.dialing_cancelled.connect(_on_dhd_cancelled)
		current_dhd.dialing_denied.connect(func(reason: String) -> void:
			update_objective(reason, Color(1.0, 0.7, 0.2))
			if not is_mission_ended:
				show_squad_order_toast(reason, 3.2)
		)

	var sgc := current_dhd as SGCDialingConsoleScript
	if sgc != null:
		if not sgc.buffer_lockout_triggered.is_connected(_on_buffer_lockout):
			sgc.buffer_lockout_triggered.connect(_on_buffer_lockout)
			sgc.patch_upload_progress.connect(_on_patch_progress)
			sgc.buffer_restored.connect(_on_buffer_restored)
			sgc.chevron_encoding_changed.connect(_on_chevron_encoding_changed)


func _on_buffer_lockout() -> void:
	# A mission objective is not an engaged dialing session. Never strand its panel onscreen.
	if dhd_panel != null:
		dhd_panel.hide()
	update_objective("DIALING BUFFER LOCKED — retrieve the clean ROM from the lab, then upload it in the control room.", Color(1.0, 0.7, 0.2))


func _on_patch_progress(progress: float) -> void:
	var sgc := current_dhd as SGCDialingConsoleScript
	if sgc == null or not sgc.is_uploading_patch:
		return
	update_objective("UPLOADING CLEAN DIALING ROM: %d%%" % int(progress * 100), Color(0.2, 0.8, 1.0))


func _on_buffer_restored() -> void:
	if dhd_title != null:
		dhd_title.text = "SGC DIALING COMPUTER READY - DIAL OUTBOUND"
		dhd_title.add_theme_color_override("font_color", Color(0.2, 0.95, 0.4))


func _on_glyph_error() -> void:
	var err_msg: String = "⚠️ CODE MISMATCH: SEQUENCE RESET! ⚠️"
	if current_dhd != null and not current_dhd.last_error_message.is_empty():
		err_msg = current_dhd.last_error_message
	if current_dhd != null and current_dhd.current_phase == DHDDialer.DialPhase.GDO_AUTH:
		_qual_state["drill_idc_error_seen"] = true
	if dhd_title != null:
		dhd_title.text = err_msg
		dhd_title.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
		var tween := dhd_title.create_tween()
		tween.tween_interval(0.6)
		tween.tween_callback(func() -> void:
			if is_instance_valid(dhd_title):
				dhd_title.add_theme_color_override("font_color", Color(1.0, 0.65, 0.25))
		)
	_render_glyphs()
	_update_qualification_coach()


func _on_dhd_engaged(_player: Node) -> void:
	if _player is PlayerController3D and not _player.is_local_authority:
		return
	if dhd_panel != null:
		dhd_panel.visible = true
	_render_glyphs()


func _on_chevron_advanced(_cur: int, _total: int) -> void:
	_render_glyphs()


func _on_chevron_encoding_changed(encoding: bool, chevron_index: int, progress: float) -> void:
	if dhd_title == null or current_dhd == null:
		return
	if encoding and current_dhd.current_phase == DHDDialer.DialPhase.CHEVRONS:
		dhd_title.text = "SGC COMPUTER ENCODING CHEVRON %d/%d (%d%%)..." % [
			chevron_index, DHDDialer.TOTAL_CHEVRONS, int(roundf(progress * 100.0))
		]
		dhd_title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.18))
	elif not encoding:
		_render_glyphs()


func _on_dhd_phase_changed(_new_phase: DHDDialer.DialPhase) -> void:
	_render_glyphs()


func _on_gdo_beat_advanced(_cur_beat: int, _total_beats: int) -> void:
	_render_glyphs()


func _on_gdo_verified() -> void:
	if bool(_qual_state.get("drill_idc_error_seen", false)):
		_qual_state["drill_idc_recovered"] = true
	_render_glyphs()
	_update_qualification_coach()


func _on_dhd_completed() -> void:
	if dhd_panel != null:
		dhd_panel.visible = true
	if dhd_title != null:
		var is_offworld: bool = current_dhd != null and not (current_dhd is SGCDialingConsoleScript)
		dhd_title.text = (
			"IDC ACCEPTED — SGC IRIS OPEN! STEP THROUGH EVENT HORIZON!"
			if is_offworld
			else "WORMHOLE ESTABLISHED! STEP THROUGH EVENT HORIZON!"
		)
		dhd_title.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	_render_glyphs()
	var timer := get_tree().create_timer(3.5)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(dhd_panel) and current_dhd != null and current_dhd.current_phase == DHDDialer.DialPhase.COMPLETE:
			dhd_panel.visible = false
	)


func _on_dhd_cancelled() -> void:
	if dhd_panel != null:
		dhd_panel.visible = false


func _render_glyphs() -> void:
	if current_dhd != null and current_dhd.active_dialer != null and not current_dhd.active_dialer.is_local_authority:
		if dhd_panel != null:
			dhd_panel.hide()
		return
	if current_dhd == null or glyph_container == null or dhd_title == null:
		return

	# Immediately remove and free existing glyph buttons to prevent visual stacking
	for child in glyph_container.get_children():
		glyph_container.remove_child(child)
		child.queue_free()

	var arrow_symbols: Dictionary = {
		"UP": "⬆",
		"DOWN": "⬇",
		"LEFT": "⬅",
		"RIGHT": "➡"
	}

	var is_offworld: bool = not (current_dhd is SGCDialingConsoleScript)
	if current_dhd.current_phase == DHDDialer.DialPhase.CHEVRONS:
		if not current_dhd.last_error_message.is_empty():
			dhd_title.text = current_dhd.last_error_message
			dhd_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))
		else:
			dhd_title.text = (
				"OFFWORLD DHD: DIAL EARTH (7 CHEVRONS)"
				if is_offworld
				else "SGC DIALING COMPUTER: 7-CHEVRON OUTBOUND ADDRESS"
			)
			dhd_title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
		for i in range(current_dhd.chevron_sequence.size()):
			var glyph_key: String = current_dhd.chevron_sequence[i]
			var symbol: String = arrow_symbols.get(glyph_key, "?")
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(50, 50)
			btn.text = symbol
			btn.focus_mode = Control.FOCUS_NONE

			if i < current_dhd.current_chevron_index:
				# Locked chevron (Gold Naquadah)
				btn.modulate = Color(1.0, 0.75, 0.2)
			elif i == current_dhd.current_chevron_index:
				# Current chevron (Pulsing Cyan)
				btn.modulate = Color(0.2, 0.9, 1.0)
			else:
				# Upcoming
				btn.modulate = Color(0.4, 0.4, 0.4)
			glyph_container.add_child(btn)

	elif current_dhd.current_phase == DHDDialer.DialPhase.GDO_AUTH:
		if not current_dhd.last_error_message.is_empty():
			dhd_title.text = current_dhd.last_error_message
			dhd_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))
		else:
			dhd_title.text = (
				"OFFWORLD GDO: TRANSMIT IDC TO SGC IRIS (4 BEATS)"
				if is_offworld
				else "GDO IRIS AUTHORIZATION CODE (4 BEATS)"
			)
			dhd_title.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
		for i in range(current_dhd.gdo_sequence.size()):
			var glyph_key: String = current_dhd.gdo_sequence[i]
			var symbol: String = arrow_symbols.get(glyph_key, "?")
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(50, 50)
			btn.text = symbol
			btn.focus_mode = Control.FOCUS_NONE

			if i < current_dhd.gdo_index:
				btn.modulate = Color(0.2, 1.0, 0.4) # Green verified
			elif i == current_dhd.gdo_index:
				btn.modulate = Color(1.0, 1.0, 0.2) # Active beat
			else:
				btn.modulate = Color(0.4, 0.4, 0.4) # Upcoming
			glyph_container.add_child(btn)

	elif current_dhd.current_phase == DHDDialer.DialPhase.COMPLETE:
		dhd_title.text = (
			"IDC ACCEPTED — SGC IRIS OPEN! STEP THROUGH EVENT HORIZON!"
			if is_offworld
			else "WORMHOLE ESTABLISHED! STEP THROUGH EVENT HORIZON!"
		)
		dhd_title.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))


# --- Coded SGC Iris Console Override ---
func bind_iris_console(iris_console: SGCIrisConsoleScript) -> void:
	current_iris_console = iris_console
	if current_iris_console == null:
		return
	if not current_iris_console.auth_engaged.is_connected(_on_iris_auth_engaged):
		current_iris_console.auth_engaged.connect(_on_iris_auth_engaged)
		current_iris_console.code_beat_advanced.connect(_on_iris_code_beat_advanced)
		current_iris_console.code_error.connect(_on_iris_code_error)
		current_iris_console.auth_completed.connect(_on_iris_auth_completed)
		current_iris_console.auth_cancelled.connect(_on_iris_auth_cancelled)


func _is_dhd_actively_accepting_input() -> bool:
	return (
		current_dhd != null
		and current_dhd.current_phase in [DHDDialer.DialPhase.CHEVRONS, DHDDialer.DialPhase.GDO_AUTH]
	)


func _on_iris_auth_engaged(player: Node, _target_closed: bool) -> void:
	if player is PlayerController3D and not player.is_local_authority:
		return
	_iris_banner_token += 1
	if dhd_panel != null:
		dhd_panel.visible = true
	_render_iris_code()


func _on_iris_code_beat_advanced(_cur: int, _total: int) -> void:
	if current_iris_console != null and current_iris_console.current_phase == SGCIrisConsoleScript.IrisAuthPhase.ENTERING_CODE:
		_render_iris_code()


func _on_iris_code_error() -> void:
	if current_iris_console == null or current_iris_console.active_operator == null or not current_iris_console.active_operator.is_local_authority:
		return
	if dhd_title != null:
		dhd_title.text = "⚠️ IRIS CODE MISMATCH: SEQUENCE RESET! ⚠️"
		dhd_title.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))
	_render_iris_code()


func _on_iris_auth_completed(closed: bool) -> void:
	if _is_dhd_actively_accepting_input() and current_dhd.active_dialer != null and current_dhd.active_dialer.is_local_authority:
		return
	_iris_banner_token += 1
	var token: int = _iris_banner_token
	if dhd_panel != null:
		dhd_panel.visible = true
	if glyph_container != null:
		for child in glyph_container.get_children():
			glyph_container.remove_child(child)
			child.queue_free()
	if dhd_title != null:
		dhd_title.text = "SGC IRIS CLOSED — APERTURE SEALED" if closed else "SGC IRIS OPENED — APERTURE CLEAR"
		dhd_title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25) if closed else Color(0.2, 1.0, 0.4))
	var timer := get_tree().create_timer(2.0)
	timer.timeout.connect(func() -> void:
		if (
			token == _iris_banner_token
			and is_instance_valid(dhd_panel)
			and (current_iris_console == null or current_iris_console.current_phase == SGCIrisConsoleScript.IrisAuthPhase.IDLE)
			and not _is_dhd_actively_accepting_input()
		):
			dhd_panel.visible = false
	)


func _on_iris_auth_cancelled() -> void:
	_iris_banner_token += 1
	if _is_dhd_actively_accepting_input() and current_dhd.active_dialer != null and current_dhd.active_dialer.is_local_authority:
		return
	if dhd_panel != null:
		dhd_panel.visible = false


func _render_iris_code() -> void:
	if current_iris_console != null and current_iris_console.active_operator != null and not current_iris_console.active_operator.is_local_authority:
		if dhd_panel != null:
			dhd_panel.hide()
		return
	if current_iris_console == null or glyph_container == null or dhd_title == null:
		return
	if current_iris_console.current_phase != SGCIrisConsoleScript.IrisAuthPhase.ENTERING_CODE:
		return
	for child in glyph_container.get_children():
		glyph_container.remove_child(child)
		child.queue_free()
	var arrow_symbols: Dictionary = {
		"UP": "⬆",
		"DOWN": "⬇",
		"LEFT": "⬅",
		"RIGHT": "➡"
	}
	var target_closed: bool = current_iris_console.pending_target_closed
	dhd_title.text = (
		"SGC IRIS OVERRIDE — ENTER CLOSE CODE (4 BEATS)"
		if target_closed
		else "SGC IRIS OVERRIDE — ENTER OPEN CODE (4 BEATS)"
	)
	dhd_title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25) if target_closed else Color(0.2, 0.9, 1.0))
	for i: int in range(current_iris_console.code_sequence.size()):
		var glyph_key: String = current_iris_console.code_sequence[i]
		var symbol: String = arrow_symbols.get(glyph_key, "?")
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(50, 50)
		btn.text = symbol
		btn.focus_mode = Control.FOCUS_NONE
		if i < current_iris_console.code_index:
			btn.modulate = Color(0.2, 1.0, 0.4)
		elif i == current_iris_console.code_index:
			btn.modulate = Color(1.0, 1.0, 0.2)
		else:
			btn.modulate = Color(0.4, 0.4, 0.4)
		glyph_container.add_child(btn)


## Mission hosts other than the SGC defence supply their own banner and debrief wording.
func set_mission_banner(title: String, detail: String) -> void:
	if wave_label != null:
		wave_label.text = title
	if enemies_label != null:
		enemies_label.text = detail


## Keys: title, subtitle, time, kills, objectives, squad, status, leave. Call after show_victory/show_defeat.
func set_debrief(text: Dictionary) -> void:
	if expedition_panel != null:
		expedition_panel.visible = false
	var targets := {
		"title": debrief_title, "subtitle": debrief_subtitle, "time": stat_time,
		"kills": stat_kills, "objectives": stat_waves,
		"squad": stat_chevrons, "status": stat_status, "leave": return_btn
	}
	for key: String in text:
		if targets.get(key) != null:
			targets[key].set("text", str(text[key]))
	if bool(text.get("is_sgc_expedition", false)) and text.has("evidence_recovered") and debrief_subtitle != null:
		debrief_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var ev_arr: Array = text.get("evidence_recovered", []) as Array
		var ev_str: String = "NONE" if ev_arr.is_empty() else "; ".join(ev_arr)
		var home_only: String = str(text.get("home_only_text", "NONE"))
		var impact: String = str(text.get("next_assignment_impact", ""))
		var surv_info: String = str(text.get("survivor_status", ""))
		var surv_suffix: String = (" | SURVIVOR: %s" % surv_info) if not surv_info.is_empty() else ""
		debrief_subtitle.text = "%s\nSTAYED AT SGC: %s%s | EVIDENCE: %s\nNEXT ASSIGNMENT: %s" % [
			str(text.get("subtitle", debrief_subtitle.text)),
			home_only,
			surv_suffix,
			ev_str,
			impact,
		]
	elif bool(text.get("is_defense_evacuation", false)) and debrief_subtitle != null:
		debrief_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var def_ev_arr: Array = text.get("evidence_recovered", []) as Array
		var def_ev_str: String = "NONE" if def_ev_arr.is_empty() else "; ".join(def_ev_arr)
		var evac_dest: String = str(text.get("evacuation_destination", "P4X-650 (ALPHA SITE)"))
		var def_impact: String = str(text.get("next_assignment_impact", ""))
		debrief_subtitle.text = "%s\nDESTINATION: %s | OUTCOME: %s\nFOLLOW-UP: %s" % [
			str(text.get("subtitle", debrief_subtitle.text)),
			evac_dest,
			def_ev_str,
			def_impact,
		]
	elif text.has("episode_debrief") and text.get("episode_debrief") is Dictionary and not (text.get("episode_debrief") as Dictionary).is_empty() and stat_status != null:
		if victory_modal != null:
			victory_modal.offset_left = -460.0
			victory_modal.offset_right = 460.0
			victory_modal.offset_top = -240.0
			victory_modal.offset_bottom = 240.0
			var vbox := victory_modal.get_node_or_null("VBox") as VBoxContainer
			if vbox != null:
				vbox.add_theme_constant_override("separation", 6)
		if debrief_subtitle != null:
			debrief_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stat_status.add_theme_font_size_override("font_size", 11)
		var ep: Dictionary = text.get("episode_debrief", {}) as Dictionary
		var ep_parts: Array[String] = []
		var orig_status: String = str(text.get("status", ""))
		if not orig_status.is_empty():
			ep_parts.append(orig_status)
		var threat_res: String = str(ep.get("threat_resolution", ""))
		if not threat_res.is_empty():
			ep_parts.append("THREAT RESOLUTION: %s" % threat_res)
		var disc_arr: Array = ep.get("stage_discoveries", []) as Array
		if not disc_arr.is_empty():
			ep_parts.append("DISCOVERIES:\n- %s" % "\n- ".join(disc_arr))
		var opt_arr: Array = ep.get("optional_payoffs", []) as Array
		if not opt_arr.is_empty():
			var opt_lines: Array[String] = []
			for o_v: Variant in opt_arr:
				if o_v is Dictionary:
					var o_d: Dictionary = o_v as Dictionary
					opt_lines.append("%s — %s" % [str(o_d.get("title", "")), str(o_d.get("payoff", ""))])
			ep_parts.append("OPTIONAL INTEL PAYOFFS:\n- %s" % "\n- ".join(opt_lines))
		var loss_acct: String = str(ep.get("loss_accounting", ""))
		if not loss_acct.is_empty():
			ep_parts.append(loss_acct)
		var pacing_arr: Array = ep.get("pacing_stages", []) as Array
		if not pacing_arr.is_empty():
			var p_bits: Array[String] = []
			for p_v: Variant in pacing_arr:
				if p_v is Dictionary:
					var p_d: Dictionary = p_v as Dictionary
					var p_s_idx: int = int(p_d.get("stage_index", 0)) + 1
					var disc_val: int = int(p_d.get("contact_to_discovery_seconds", -1))
					var disc_txt: String = ("%ds" % disc_val) if disc_val >= 0 else "N/A"
					p_bits.append("S%d(%ds total, prep %ds, disc %s)" % [
						p_s_idx,
						int(p_d.get("total_seconds", 0)),
						int(p_d.get("prep_seconds", 0)),
						disc_txt
					])
			ep_parts.append("STAGE PACING: %s" % " · ".join(p_bits))
		stat_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stat_status.text = "\n".join(ep_parts)


func _create_expedition_briefing_ui() -> void:
	if expedition_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "ExpeditionBriefingModal"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -410.0
	panel.offset_right = 410.0
	panel.offset_top = -270.0
	panel.offset_bottom = 220.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.process_mode = Node.PROCESS_MODE_ALWAYS

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.10, 0.98)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.25, 0.78, 0.95, 0.92)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	expedition_title_label = Label.new()
	expedition_title_label.name = "ExpeditionTitle"
	expedition_title_label.add_theme_font_size_override("font_size", 20)
	expedition_title_label.add_theme_color_override("font_color", Color(0.35, 0.9, 1.0))
	vbox.add_child(expedition_title_label)

	expedition_status_label = Label.new()
	expedition_status_label.name = "ExpeditionStatus"
	expedition_status_label.add_theme_font_size_override("font_size", 14)
	expedition_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	expedition_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(expedition_status_label)

	expedition_variant_row = HBoxContainer.new()
	expedition_variant_row.name = "ExpeditionVariantRow"
	expedition_variant_row.add_theme_constant_override("separation", 8)
	expedition_variant_row.visible = false
	var var_lbl := Label.new()
	var_lbl.text = "WITHDRAWAL VARIANT:"
	var_lbl.add_theme_font_size_override("font_size", 13)
	var_lbl.add_theme_color_override("font_color", Color(0.65, 0.9, 1.0))
	expedition_variant_row.add_child(var_lbl)
	expedition_variant_select = OptionButton.new()
	expedition_variant_select.name = "ExpeditionVariantSelect"
	expedition_variant_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expedition_variant_select.item_selected.connect(_on_expedition_variant_selected)
	expedition_variant_row.add_child(expedition_variant_select)
	vbox.add_child(expedition_variant_row)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760.0, 340.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	expedition_body_label = Label.new()
	expedition_body_label.name = "ExpeditionBody"
	expedition_body_label.custom_minimum_size = Vector2(740.0, 0.0)
	expedition_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expedition_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	expedition_body_label.add_theme_font_size_override("font_size", 14)
	expedition_body_label.add_theme_color_override("font_color", Color(0.9, 0.94, 0.98))
	scroll.add_child(expedition_body_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	expedition_primary_btn = Button.new()
	expedition_primary_btn.name = "ExpeditionPrimaryBtn"
	expedition_primary_btn.text = "AUTHORIZE ORDERS"
	expedition_primary_btn.pressed.connect(_on_expedition_primary_pressed)
	btn_row.add_child(expedition_primary_btn)

	expedition_secondary_btn = Button.new()
	expedition_secondary_btn.name = "ExpeditionSecondaryBtn"
	expedition_secondary_btn.text = "HOLD / REVISE ORDERS"
	expedition_secondary_btn.pressed.connect(_on_expedition_secondary_pressed)
	btn_row.add_child(expedition_secondary_btn)

	expedition_retry_btn = Button.new()
	expedition_retry_btn.name = "ExpeditionRetryBtn"
	expedition_retry_btn.text = "RETRY EXPEDITION"
	expedition_retry_btn.pressed.connect(_on_restart_pressed)
	btn_row.add_child(expedition_retry_btn)

	expedition_lobby_btn = Button.new()
	expedition_lobby_btn.name = "ExpeditionLobbyBtn"
	expedition_lobby_btn.text = "RETURN TO LOBBY"
	expedition_lobby_btn.pressed.connect(_on_return_pressed)
	btn_row.add_child(expedition_lobby_btn)

	expedition_skip_btn = Button.new()
	expedition_skip_btn.name = "ExpeditionSkipToRegularBtn"
	expedition_skip_btn.text = "SKIP TO OUTPOST RECON (P3X-421)"
	expedition_skip_btn.pressed.connect(_on_expedition_skip_to_regular_pressed)
	btn_row.add_child(expedition_skip_btn)

	expedition_close_btn = Button.new()
	expedition_close_btn.name = "ExpeditionCloseBtn"
	expedition_close_btn.text = "CLOSE [ESC]"
	expedition_close_btn.pressed.connect(close_expedition_briefing)
	btn_row.add_child(expedition_close_btn)

	add_child(panel)
	expedition_panel = panel
	expedition_panel.visible = false


func _create_brief_recap_ui() -> void:
	if brief_recap_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "BriefRecapPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -390.0
	panel.offset_right = -16.0
	panel.offset_top = 136.0
	panel.offset_bottom = 350.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.12, 0.88)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.25, 0.78, 0.95, 0.75)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", sb)

	brief_recap_label = Label.new()
	brief_recap_label.name = "BriefRecapLabel"
	brief_recap_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief_recap_label.custom_minimum_size = Vector2(350.0, 0.0)
	brief_recap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brief_recap_label.add_theme_font_size_override("font_size", 12)
	brief_recap_label.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	panel.add_child(brief_recap_label)

	add_child(panel)
	brief_recap_panel = panel
	brief_recap_panel.visible = false


func open_expedition_briefing(sess: Node, terminal: Node = null, player: PlayerController3D = null) -> void:
	if expedition_panel == null:
		_create_expedition_briefing_ui()
	_defense_brief_world = null
	_expedition_session = sess
	_expedition_terminal = terminal
	_expedition_player = player if is_instance_valid(player) else local_player
	_qual_state["drill_orders_read"] = true
	refresh_expedition_ui()
	_update_qualification_coach()
	if expedition_panel != null:
		expedition_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_defense_emergency_briefing(world: Node, terminal: Node = null, player: PlayerController3D = null) -> void:
	if expedition_panel == null:
		_create_expedition_briefing_ui()
	_expedition_session = null
	_defense_brief_world = world
	_expedition_terminal = terminal
	_expedition_player = player if is_instance_valid(player) else local_player
	refresh_expedition_ui()
	if expedition_panel != null:
		expedition_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_expedition_briefing() -> void:
	if expedition_panel != null:
		expedition_panel.visible = false
	_update_qualification_coach()
	if local_player != null and local_player.has_method("_update_mouse_mode"):
		local_player._update_mouse_mode()
	elif not is_mission_ended:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_brief_recap(force_state: int = -1) -> void:
	if brief_recap_panel == null:
		_create_brief_recap_ui()
	var world: Node = get_parent()
	if _expedition_session == null and world != null and world.get(&"session") != null:
		_expedition_session = world.get(&"session") as Node
	var has_exp: bool = (
		_expedition_session != null
		and (
			(_expedition_session.has_method(&"is_sgc_expedition_enabled") and bool(_expedition_session.call(&"is_sgc_expedition_enabled")))
			or (_expedition_session.has_method(&"is_campaign_expedition") and bool(_expedition_session.call(&"is_campaign_expedition")))
		)
	)
	var has_def: bool = (
		world != null
		and str(world.get(&"mission_id")) == SGCNetworkManager.MISSION_SGC_DEFENSE
		and world.has_method(&"get_defense_emergency_brief")
	)
	if has_def:
		_defense_brief_world = world
	if not has_exp and not has_def:
		return
	var next_vis: bool = (not brief_recap_panel.visible) if force_state < 0 else (force_state > 0)
	brief_recap_panel.visible = next_vis
	if next_vis:
		refresh_expedition_ui()


func refresh_expedition_ui() -> void:
	if _expedition_session == null or not is_instance_valid(_expedition_session):
		var world: Node = get_parent()
		if world != null and world.get(&"session") != null:
			_expedition_session = world.get(&"session") as Node
		elif world != null and str(world.get(&"mission_id")) == SGCNetworkManager.MISSION_SGC_DEFENSE and world.has_method(&"get_defense_emergency_brief"):
			_defense_brief_world = world
	if _expedition_session == null and is_instance_valid(_defense_brief_world) and _defense_brief_world.has_method(&"get_defense_emergency_brief"):
		var eb: Dictionary = _defense_brief_world.call(&"get_defense_emergency_brief") as Dictionary
		if brief_recap_label != null:
			brief_recap_label.text = "EMERGENCY RECAP [TAB] — %s\nROUTE: %s\nOBJECTIVES: %s\nEVACUATION: %s" % [
				str(eb.get("target_code", "P4X-650 (ALPHA SITE)")),
				str(eb.get("route_cue", "")),
				str(eb.get("must_bring_back", "")),
				str(eb.get("how_to_return", "")),
			]
		if expedition_title_label == null:
			return
		if expedition_variant_row != null:
			expedition_variant_row.visible = false
		expedition_title_label.text = str(eb.get("title", "SGC EMERGENCY DIRECTIVE"))
		expedition_status_label.text = "EMERGENCY ACTIVE | EVAC DESTINATION: %s | %s" % [
			str(eb.get("target_code", "P4X-650 (ALPHA SITE)")),
			str(eb.get("route_cue", "")),
		]
		expedition_body_label.text = "1. SITUATION\n%s\n\n2. DEFENSE & EVACUATION ORDERS\n%s\n\n3. UNKNOWNS & ESCALATION\n%s\n\n4. ARMOURY & BASE DEFENSES\n%s\n\n5. AUTHORIZED EVACUATION DESTINATION\n%s" % [
			str(eb.get("what_happened", "")),
			str(eb.get("must_bring_back", "")),
			str(eb.get("unknowns", "")),
			str(eb.get("precautions", "")),
			str(eb.get("how_to_return", "")),
		]
		expedition_primary_btn.visible = false
		expedition_secondary_btn.visible = false
		expedition_retry_btn.visible = false
		expedition_lobby_btn.visible = false
		if expedition_skip_btn != null:
			expedition_skip_btn.visible = false
		return
	var sess: Node = _expedition_session
	if sess == null or not sess.has_method(&"get_expedition_brief"):
		return
	var brief: Dictionary = sess.call(&"get_expedition_brief") as Dictionary
	var phase: int = int(brief.get("phase", 0))
	var auth: bool = bool(brief.get("orders_authorized", false))
	var rev: int = int(brief.get("orders_revision", 0))
	var is_camp: bool = bool(brief.get("is_campaign", false))
	var is_practice: bool = bool(brief.get("practice_only", false))
	var viewer_id: int = _expedition_player.controller_peer() if is_instance_valid(_expedition_player) else (local_player.controller_peer() if is_instance_valid(local_player) else 1)
	var is_commander: bool = bool(sess.call(&"can_authorize_orders", viewer_id))
	var arm: Dictionary = brief.get("armoury_readiness", {}) as Dictionary
	var arm_lines: Array[String] = []
	for pid_v: Variant in arm.keys():
		var row: Dictionary = arm[pid_v] as Dictionary
		arm_lines.append("%s: kit=%s | munitions=%s | armor=%s | GDO=%s" % [
			str(row.get("callsign", "OPERATIVE")),
			str(row.get("kit_choice", "issued")).to_upper(),
			"READY" if bool(row.get("resupplied", false)) else "STANDARD",
			"CHECKED" if bool(row.get("armor_checked", false)) else "STANDARD",
			"READY" if bool(row.get("gdo_ready", true)) else "PENDING",
		])
	var arm_summary: String = "No custom armoury checks logged yet (standard issued loadout viable)." if arm_lines.is_empty() else "\n".join(arm_lines)

	if brief_recap_label != null:
		var km_node: Node = get_node_or_null("/root/KeybindingManager")
		var controls_hint: String = "[C] CROUCH | [RMB] ADS | [E] INTERACT | [R] RELOAD"
		if km_node != null and km_node.has_method(&"format_prompt"):
			controls_hint = str(km_node.call(&"format_prompt", controls_hint))
		var practice_suffix: String = (
			"\nCONTROLS: %s\nPRACTICE MODE: Career Stats Excluded · Next: Operation Outpost Recon (P3X-421)" % controls_hint
			if is_practice
			else ""
		)
		var camp_suffix: String = ""
		if is_camp:
			var camp_bits: Array[String] = []
			var dq: String = str(brief.get("discovery_question", ""))
			if not dq.is_empty():
				camp_bits.append("DISCOVERY QUESTION: %s" % dq)
			var dc: String = str(brief.get("decision_cue", ""))
			if not dc.is_empty():
				camp_bits.append("DECISION CUE: %s" % dc)
			var prior_s: String = str(brief.get("prior_stage_intel", ""))
			if not prior_s.is_empty():
				camp_bits.append("PRIOR DISCOVERY: %s" % prior_s)
			var opt_list: Array = brief.get("optional_payoffs", []) as Array
			if not opt_list.is_empty():
				var opt_strs: Array[String] = []
				for o_v: Variant in opt_list:
					if o_v is Dictionary:
						var o_d: Dictionary = o_v as Dictionary
						opt_strs.append("%s (%s)" % [str(o_d.get("title", "")), str(o_d.get("payoff", ""))])
				camp_bits.append("ACTIVE PAYOFF: %s" % "; ".join(opt_strs))
			var carry_s: String = str(brief.get("carried_summary", ""))
			if not carry_s.is_empty():
				camp_bits.append("CARRIED STATE: %s" % carry_s)
			if not camp_bits.is_empty():
				camp_suffix = "\n" + "\n".join(camp_bits)
		brief_recap_label.text = "ORDERS RECAP [TAB] — %s\nSTATUS: %s (REV %d)\nROUTE: %s\nBRING BACK: %s\nRETURN: %s%s%s" % [
			str(brief.get("target_code", "P3X-421")),
			"AUTHORIZED" if auth else ("DEBRIEF READY" if phase >= 3 else "AWAITING ORDERS"),
			rev,
			str(brief.get("route_cue", "")),
			str(brief.get("must_bring_back", "")),
			str(brief.get("how_to_return", "")),
			practice_suffix,
			camp_suffix,
		]

	if expedition_title_label == null:
		return
	var show_var: bool = bool(brief.get("supports_withdrawal_variants", false)) and phase < 3
	if expedition_variant_row != null:
		expedition_variant_row.visible = show_var
	if show_var and expedition_variant_select != null:
		var variants: Array = brief.get("withdrawal_variants", []) as Array
		var cur_var: String = str(brief.get("withdrawal_variant", "standard"))
		expedition_variant_select.clear()
		var sel_idx: int = 0
		for i_v: int in range(variants.size()):
			var v_dict: Dictionary = variants[i_v] as Dictionary
			var v_id: String = str(v_dict.get("id", ""))
			expedition_variant_select.add_item(str(v_dict.get("label", v_id)), i_v)
			expedition_variant_select.set_item_metadata(i_v, v_id)
			if v_id == cur_var:
				sel_idx = i_v
		expedition_variant_select.select(sel_idx)
		expedition_variant_select.disabled = (not is_commander) or (phase >= 2)
	var is_draft: bool = bool(brief.get("draft_only", false))
	var raw_title: String = str(brief.get("title", "EXPEDITION BRIEFING"))
	var modal_title: String = ("[DRAFT] " + raw_title) if is_draft else raw_title
	var debrief: Dictionary = brief.get("debrief", {}) as Dictionary
	if phase >= 3 and not debrief.is_empty() and not is_camp:
		expedition_title_label.text = "%s — SGC DEBRIEF" % modal_title
		expedition_status_label.text = str(debrief.get("status", "DEBRIEF READY"))
		var ret_list: Array = debrief.get("returned_operatives", []) as Array
		var home_only: Array = debrief.get("home_only_operatives", []) as Array
		var lost_list: Array = debrief.get("lost_operatives", []) as Array
		var ev_list: Array = debrief.get("evidence_recovered", []) as Array
		var surv_status: String = str(debrief.get("survivor_status", ""))
		var surv_line: String = ("\n- Survivor Disposition: %s" % surv_status) if not surv_status.is_empty() else ""
		var practice_debrief_line: String = "\n- Practice Record: EXCLUDED FROM CAREER STATS (Replayable from SGC)" if is_practice else ""
		expedition_body_label.text = "OPERATIVE DISPOSITION\n- Returned to SGC: %s\n- Stayed Home-Only (SGC): %s\n- Lost / Compromised: %s%s%s\n\nEVIDENCE THAT REACHED EARTH\n- %s\n\nCOMBAT & OBJECTIVES\n- %s\n- %s | %s\n\nHOW NEXT ASSIGNMENT CHANGES\n%s" % [
			"NONE" if ret_list.is_empty() else ", ".join(ret_list),
			"NONE" if home_only.is_empty() else ", ".join(home_only),
			"NONE" if lost_list.is_empty() else ", ".join(lost_list),
			surv_line,
			practice_debrief_line,
			"NONE" if ev_list.is_empty() else "\n- ".join(ev_list),
			str(debrief.get("objectives", "")),
			str(debrief.get("kills", "")),
			str(debrief.get("time", "")),
			str(debrief.get("next_assignment_impact", "")),
		]
		expedition_primary_btn.visible = true
		expedition_primary_btn.text = "FILE DEBRIEF & CONCLUDE"
		expedition_primary_btn.disabled = not (is_commander or phase == 3)
		expedition_secondary_btn.visible = false
		var net_inst: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		expedition_retry_btn.visible = (net_inst == null or net_inst.is_server)
		expedition_lobby_btn.visible = true
		if expedition_skip_btn != null:
			expedition_skip_btn.visible = is_practice and is_commander
			expedition_skip_btn.text = "PROCEED TO OUTPOST RECON (P3X-421)"
			expedition_skip_btn.disabled = not is_commander
		_update_qualification_coach()
		return

	expedition_title_label.text = modal_title
	if is_camp and bool(brief.get("campaign_completed", false)):
		var ep_debrief: Dictionary = brief.get("episode_debrief", {}) as Dictionary
		expedition_title_label.text = "CAMPAIGN EPISODE DEBRIEF — OPERATION HA'TAK STRIKE"
		expedition_status_label.text = "STATUS: OPERATION COMPLETE | THREAT RESOLVED"
		var ep_disc: Array = ep_debrief.get("stage_discoveries", []) as Array
		var ep_opts: Array = ep_debrief.get("optional_payoffs", []) as Array
		var ep_opt_lines: Array[String] = []
		for eo_v: Variant in ep_opts:
			if eo_v is Dictionary:
				var eo_d: Dictionary = eo_v as Dictionary
				ep_opt_lines.append("%s: %s" % [str(eo_d.get("title", "")), str(eo_d.get("payoff", ""))])
		var ep_pacing: Array = ep_debrief.get("pacing_stages", []) as Array
		var ep_pace_lines: Array[String] = []
		for ep_v: Variant in ep_pacing:
			if ep_v is Dictionary:
				var ep_d: Dictionary = ep_v as Dictionary
				ep_pace_lines.append("Stage %d: total=%ds, prep=%ds, contact=%ds, discovery=%ds, extract=%ds" % [
					int(ep_d.get("stage_index", 0)) + 1,
					int(ep_d.get("total_seconds", 0)),
					int(ep_d.get("prep_seconds", 0)),
					int(ep_d.get("deploy_to_contact_seconds", -1)),
					int(ep_d.get("contact_to_discovery_seconds", -1)),
					int(ep_d.get("extraction_seconds", -1)),
				])
		expedition_body_label.text = "1. THREAT RESOLUTION\n%s\n\n2. STAGE-BY-STAGE DISCOVERIES\n- %s\n\n3. OPTIONAL INTEL PAYOFFS\n- %s\n\n4. LOSSES & RETRIES\n%s\n\n5. EPISODE PACING TELEMETRY\n- %s" % [
			str(ep_debrief.get("threat_resolution", "Ha'tak threat resolved.")),
			"NONE" if ep_disc.is_empty() else "\n- ".join(ep_disc),
			"NONE" if ep_opt_lines.is_empty() else "\n- ".join(ep_opt_lines),
			str(ep_debrief.get("loss_accounting", "")),
			"NO STAGE TIMING LOGGED" if ep_pace_lines.is_empty() else "\n- ".join(ep_pace_lines),
		]
		expedition_retry_btn.visible = false
		expedition_lobby_btn.visible = false
		expedition_primary_btn.visible = false
		expedition_secondary_btn.visible = false
		if expedition_skip_btn != null:
			expedition_skip_btn.visible = false
		return

	expedition_status_label.text = "STATUS: %s (REV %d) | %s" % [
		"ORDERS AUTHORIZED" if auth else "AWAITING COMMANDER AUTHORIZATION",
		rev,
		str(brief.get("route_cue", "")),
	]
	var kits: Array = brief.get("kit_suggestions", []) as Array
	var kit_line: String = "" if kits.is_empty() else "\nSuggested Loadout: " + " · ".join(kits)
	var camp_recap_block: String = ""
	if is_camp:
		var opt_arr: Array = brief.get("optional_payoffs", []) as Array
		var opt_txt_bits: Array[String] = []
		for oa_v: Variant in opt_arr:
			if oa_v is Dictionary:
				var oa_d: Dictionary = oa_v as Dictionary
				opt_txt_bits.append("%s — %s" % [str(oa_d.get("title", "")), str(oa_d.get("payoff", ""))])
		var opt_txt: String = "NONE YET (explore side rooms & conduits offworld)" if opt_txt_bits.is_empty() else "\n".join(opt_txt_bits)
		var recap_prefix: String = ""
		if bool(brief.get("compact_recap_available", false)):
			var recap_state: String = "CONFIRMED" if bool(brief.get("compact_recap_confirmed", false)) else "OPTIONAL — READY TO GEAR UP OR DIAL GATE"
			recap_prefix = "0. RETURNING OPERATIVE COMPACT RECAP (%s)\nPrior Intel: %s\nCarried State: %s\nOptional Payoffs:\n%s\n\n" % [
				recap_state,
				str(brief.get("prior_stage_intel", "NONE")),
				str(brief.get("carried_summary", "NONE")),
				opt_txt,
			]
		else:
			recap_prefix = "0. DISCOVERY & DECISION FOCUS\nQuestion: %s\nDecision Cue: %s\nOptional Intel Payoffs: %s\n\n" % [
				str(brief.get("discovery_question", "")),
				str(brief.get("decision_cue", "")),
				opt_txt,
			]
		camp_recap_block = recap_prefix
	var dq_block: String = "" if (not is_camp or not bool(brief.get("compact_recap_available", false))) else ("\nDiscovery Question: %s\nDecision Cue: %s" % [
		str(brief.get("discovery_question", "")),
		str(brief.get("decision_cue", "")),
	])
	expedition_body_label.text = "%s1. WHAT HAPPENED\n%s\n\n2. WHAT THE SQUAD MUST BRING BACK\n%s%s\n\n3. WHAT REMAINS UNKNOWN\n%s\n\n4. PRECAUTIONS & ARMOURY OPTIONS\n%s%s\n\n5. HOW TO RETURN SAFELY\n%s\n\nSQUAD ARMOURY & GDO LOG\n%s" % [
		camp_recap_block,
		str(brief.get("what_happened", "")),
		str(brief.get("must_bring_back", "")),
		dq_block,
		str(brief.get("unknowns", "")),
		str(brief.get("precautions", "")),
		kit_line,
		str(brief.get("how_to_return", "")),
		arm_summary,
	]
	expedition_retry_btn.visible = false
	expedition_lobby_btn.visible = false
	if expedition_skip_btn != null:
		expedition_skip_btn.visible = is_practice and is_commander and phase < 2
		expedition_skip_btn.text = "SKIP TO OUTPOST RECON (P3X-421)"
		expedition_skip_btn.disabled = not is_commander
	if is_camp:
		if bool(brief.get("compact_recap_available", false)):
			var is_confirmed: bool = bool(brief.get("compact_recap_confirmed", false))
			expedition_primary_btn.visible = true
			expedition_primary_btn.text = "COMPACT RECAP CONFIRMED" if is_confirmed else "CONFIRM COMPACT RECAP"
			expedition_primary_btn.disabled = is_confirmed
		else:
			expedition_primary_btn.visible = false
		expedition_secondary_btn.visible = false
	elif phase == 0:
		expedition_primary_btn.visible = true
		expedition_primary_btn.text = "AUTHORIZE ORDERS" if is_commander else "AWAITING HOST AUTHORIZATION"
		expedition_primary_btn.disabled = not is_commander
		expedition_secondary_btn.visible = false
	elif phase == 1:
		expedition_primary_btn.visible = false
		expedition_secondary_btn.visible = is_commander
		expedition_secondary_btn.text = "HOLD / REVISE ORDERS"
		expedition_secondary_btn.disabled = not is_commander
	else:
		expedition_primary_btn.visible = false
		expedition_secondary_btn.visible = false
	_update_qualification_coach()


func _on_expedition_variant_selected(idx: int) -> void:
	if expedition_variant_select == null or _expedition_session == null or not is_instance_valid(_expedition_session):
		return
	var var_id: String = str(expedition_variant_select.get_item_metadata(idx))
	if var_id.is_empty() or not _expedition_session.has_method(&"request_set_withdrawal_variant"):
		return
	var actor_id: int = _expedition_player.controller_peer() if is_instance_valid(_expedition_player) else (local_player.controller_peer() if is_instance_valid(local_player) else 1)
	_expedition_session.call(&"request_set_withdrawal_variant", var_id, actor_id)
	refresh_expedition_ui()


func _on_expedition_primary_pressed() -> void:
	if _expedition_session == null or not is_instance_valid(_expedition_session):
		return
	var brief: Dictionary = _expedition_session.call(&"get_expedition_brief") as Dictionary
	var phase: int = int(brief.get("phase", 0))
	var actor_id: int = _expedition_player.controller_peer() if is_instance_valid(_expedition_player) else (local_player.controller_peer() if is_instance_valid(local_player) else 1)
	if bool(brief.get("is_campaign", false)) and bool(brief.get("compact_recap_available", false)):
		_expedition_session.call(&"request_confirm_compact_recap", actor_id)
		refresh_expedition_ui()
		return
	if phase == 0:
		_expedition_session.call(&"request_authorize_orders", actor_id)
		refresh_expedition_ui()
	elif phase == 3:
		_expedition_session.call(&"request_conclude_debrief", actor_id)
		if expedition_panel != null:
			expedition_panel.visible = false


func _on_expedition_secondary_pressed() -> void:
	if _expedition_session == null or not is_instance_valid(_expedition_session):
		return
	var actor_id: int = _expedition_player.controller_peer() if is_instance_valid(_expedition_player) else (local_player.controller_peer() if is_instance_valid(local_player) else 1)
	_expedition_session.call(&"request_revise_orders", actor_id)
	refresh_expedition_ui()


func show_victory() -> void:
	is_mission_ended = true
	if mission_countdown_panel != null:
		mission_countdown_panel.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.visible = false
	if victory_modal != null:
		victory_modal.visible = true
	if debrief_title != null:
		debrief_title.text = "EXTRACTION SUCCESSFUL"
		debrief_title.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	if debrief_subtitle != null:
		debrief_subtitle.text = "SGC AFTER ACTION DEBRIEFING REPORT"
	if restart_btn != null:
		restart_btn.text = "RETRY MISSION"
	if return_btn != null:
		return_btn.text = "RETURN TO SGC BRIEFING"
	_populate_debrief_stats(true)


func show_defeat() -> void:
	is_mission_ended = true
	if mission_countdown_panel != null:
		mission_countdown_panel.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.visible = false
	if victory_modal != null:
		victory_modal.visible = true
	if debrief_title != null:
		debrief_title.text = "MISSION FAILED - SGC OVERRUN"
		debrief_title.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))
	if debrief_subtitle != null:
		debrief_subtitle.text = "SGC LEVEL 28 BREACHED BY GOA'ULD FORCES"
	if restart_btn != null:
		restart_btn.text = "RETRY MISSION"
	if return_btn != null:
		return_btn.text = "RETURN TO SGC BRIEFING"
	_populate_debrief_stats(false)


func show_world_bake_failure(world_label: String, component: String, errors: PackedStringArray, can_request_retry: bool) -> void:
	is_mission_ended = true
	if mission_countdown_panel != null:
		mission_countdown_panel.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_menu != null:
		pause_menu.visible = false
	if keybindings_modal != null:
		keybindings_modal.visible = false
	if victory_modal != null:
		victory_modal.visible = true
	var summary_err: String = errors[0] if not errors.is_empty() else "Navigation geometry validation failed"
	if debrief_title != null:
		debrief_title.text = "WORLD BAKE FAILED — %s" % world_label.to_upper()
		debrief_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	if debrief_subtitle != null:
		debrief_subtitle.text = "%s failed navigation bake: %s" % [component, summary_err]
	if stat_time != null:
		stat_time.text = "FAILED WORLD: %s (%s)" % [world_label, component]
	if stat_kills != null:
		stat_kills.text = "ERRORS REPORTED: %d" % maxi(1, errors.size())
	if stat_waves != null:
		stat_waves.text = "READINESS STATUS: HELD OUT OF ACTIVE SESSION"
	if stat_chevrons != null:
		stat_chevrons.text = (
			"HOW TO RETRY: Click RETRY MISSION to reload valid geometry, or RETURN TO LOBBY."
			if can_request_retry
			else "HOW TO RETRY: Ask the host to retry the mission, or click RETURN TO LOBBY to rejoin."
		)
	if stat_status != null:
		stat_status.text = "STATUS: WORLD NOT READY — RETRY REQUIRED"
		stat_status.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	if restart_btn != null:
		restart_btn.visible = true
		restart_btn.disabled = false
		restart_btn.text = "RETRY MISSION"
	if return_btn != null:
		return_btn.visible = true
		return_btn.disabled = false
		return_btn.text = "RETURN TO LOBBY"
	update_objective("WORLD BAKE FAILED (%s) — RETRY REQUIRED" % world_label.to_upper(), Color(1.0, 0.35, 0.25))


func _populate_debrief_stats(is_victory: bool) -> void:
	var minutes := int(mission_seconds) / 60
	var seconds := int(mission_seconds) % 60
	if stat_time != null:
		stat_time.text = "MISSION DURATION: %02d:%02d" % [minutes, seconds]
	if stat_kills != null:
		stat_kills.text = "HOSTILES ELIMINATED: %d" % total_kills
	if stat_waves != null:
		stat_waves.text = "WAVES REPELLED: %s" % ("3 / 3" if is_victory else "PARTIAL")
	if stat_chevrons != null:
		stat_chevrons.text = "CHEVRONS LOCKED: %s" % ("7 / 7" if is_victory else "INCOMPLETE")
	if stat_status != null:
		stat_status.text = "STATUS: %s" % ("ALL OPERATIVES EXTRACTED" if is_victory else "SQUAD COMPROMISED")
		stat_status.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5) if is_victory else Color(1.0, 0.3, 0.3))


func _bindings() -> Node:
	return get_node("/root/KeybindingManager")


func _exit_tree() -> void:
	if _radio_tween != null and _radio_tween.is_valid():
		_radio_tween.kill()
		_radio_tween = null
	_radio_queue.clear()
	_radio_active = false
	var km: Node = get_node_or_null("/root/KeybindingManager")
	if km != null and km.has_signal(&"bindings_changed") and km.is_connected(&"bindings_changed", _on_keybindings_changed):
		km.disconnect(&"bindings_changed", _on_keybindings_changed)


func _on_keybindings_changed() -> void:
	refresh_expedition_ui()
	_update_qualification_coach()


func _on_expedition_skip_to_regular_pressed() -> void:
	if _expedition_session == null or not is_instance_valid(_expedition_session):
		return
	var actor_id: int = _expedition_player.controller_peer() if is_instance_valid(_expedition_player) else (local_player.controller_peer() if is_instance_valid(local_player) else 1)
	if expedition_panel != null:
		expedition_panel.visible = false
	if _expedition_session.has_method(&"request_switch_to_regular_orders"):
		_expedition_session.call(&"request_switch_to_regular_orders", actor_id)


func mark_qualification_armoury_checked() -> void:
	_qual_state["drill_armoury"] = true
	_update_qualification_coach()


func reset_qualification_drill() -> void:
	for key: Variant in _qual_state.keys():
		_qual_state[key] = false
	_update_qualification_coach()


func get_qualification_state() -> Dictionary:
	_update_qualification_coach()
	return _qual_state.duplicate(true)


func _create_qualification_coach_ui() -> void:
	if qualification_panel != null:
		return
	var panel := PanelContainer.new()
	panel.name = "QualificationCoachPanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 24.0
	panel.offset_right = 360.0
	panel.offset_top = -246.0
	panel.offset_bottom = -152.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.07, 0.11, 0.88)
	sb.border_width_left = 2
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.28, 0.82, 0.95, 0.78)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", sb)

	qualification_label = Label.new()
	qualification_label.name = "QualificationCoachLabel"
	qualification_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qualification_label.custom_minimum_size = Vector2(332.0, 0.0)
	qualification_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qualification_label.add_theme_font_size_override("font_size", 12)
	qualification_label.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0))
	panel.add_child(qualification_label)

	add_child(panel)
	qualification_panel = panel
	qualification_panel.visible = false


func _qual_prompt(text: String) -> String:
	var km: Node = get_node_or_null("/root/KeybindingManager")
	if km != null and km.has_method(&"format_prompt"):
		return str(km.call(&"format_prompt", text))
	return text


func _update_qualification_coach() -> void:
	if qualification_panel == null or qualification_label == null:
		return
	var world: Node = get_parent()
	var sess: Node = world.get(&"session") as Node if world != null and world.get(&"session") != null else _expedition_session
	var active: bool = (
		sess != null
		and sess.has_method(&"is_sgc_expedition_enabled")
		and bool(sess.call(&"is_sgc_expedition_enabled"))
		and sess.has_method(&"is_practice_qualification")
		and bool(sess.call(&"is_practice_qualification"))
	)
	if not active or is_mission_ended or (expedition_panel != null and expedition_panel.visible):
		qualification_panel.visible = false
		return

	if is_instance_valid(local_player):
		if local_player.is_crouching:
			_qual_state["drill_crouch"] = true
		if local_player.is_aiming_down_sights:
			_qual_state["drill_ads"] = true
	var local_pid: int = local_player.peer_id if is_instance_valid(local_player) else (multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1)
	var brief: Dictionary = sess.call(&"get_expedition_brief") as Dictionary
	var phase: int = int(brief.get("phase", 0))
	var arm: Dictionary = brief.get("armoury_readiness", {}) as Dictionary
	if arm.has(local_pid) or arm.has(str(local_pid)):
		_qual_state["drill_armoury"] = true

	var worlds_arr: Variant = sess.get(&"worlds")
	var site_world: Node = worlds_arr[1] as Node if worlds_arr is Array and (worlds_arr as Array).size() >= 2 else null
	var local_offworld: bool = (world != null and world == site_world)
	if local_offworld or phase >= 2:
		_qual_state["drill_deployed"] = true
	if phase >= 3:
		_qual_state["drill_returned"] = true

	var site_obj: Variant = site_world.get(&"objectives") if is_instance_valid(site_world) else null
	if site_obj != null and int(site_obj.get(&"index")) >= 1:
		_qual_state["drill_relay_recovered"] = true

	var drill_all_ok: bool = (
		bool(_qual_state.get("drill_crouch", false))
		and bool(_qual_state.get("drill_ads", false))
		and bool(_qual_state.get("drill_armoury", false))
	)
	if drill_all_ok and phase < 2:
		_qual_state["drill_faded"] = true

	if phase >= 3:
		qualification_label.text = _qual_prompt(
			"QUALIFICATION COMPLETE AT SGC\n[E] BRIEFING TERMINAL TO FILE DEBRIEF OR PROCEED TO OUTPOST RECON (P3X-421)\n[TAB] RECAP · PRACTICE EXCLUDED FROM CAREER"
		)
		qualification_panel.visible = true
		return

	if not local_offworld and phase < 2:
		if drill_all_ok and bool(brief.get("orders_authorized", false)):
			qualification_panel.visible = false
			return
		var c_mark: String = "[OK]" if bool(_qual_state["drill_crouch"]) else "[ ]"
		var a_mark: String = "[OK]" if bool(_qual_state["drill_ads"]) else "[ ]"
		var r_mark: String = "[OK]" if bool(_qual_state["drill_armoury"]) else "[ ]"
		var o_mark: String = "[OK]" if bool(brief.get("orders_authorized", false)) else "[ ]"
		var drill_lines: String = "" if drill_all_ok else "\n%s [C] CROUCH/COVER · %s [RMB] AIM · %s [E] ARMOURY" % [c_mark, a_mark, r_mark]
		var step_hint: String = (
			"CONTROL ROOM: [E] DIAL P2X-119 STARGATE"
			if bool(brief.get("orders_authorized", false))
			else "%s LEVEL 27 TERMINAL [E]: READ BRIEF & AUTHORIZE (OR SKIP)" % o_mark
		)
		qualification_label.text = _qual_prompt(
			"QUALIFICATION DRILL (P2X-119) · [TAB] RECAP\n%s%s" % [step_hint, drill_lines]
		)
		qualification_panel.visible = true
		return

	var cue: String = "INSPECT JUNCTION: STRAIGHT PATROL LANE OR QUIET CARGO FLANK"
	if bool(_qual_state["drill_relay_recovered"]):
		if current_dhd != null and current_dhd.current_phase == DHDDialer.DialPhase.GDO_AUTH:
			cue = "GDO IDC ACTIVE: ENTER 4-BEAT CODE (MISTYPES RESET CODE ONLY)"
		elif current_dhd != null and current_dhd.current_phase == DHDDialer.DialPhase.COMPLETE:
			cue = "EARTH WORMHOLE & IRIS OPEN — STEP THROUGH TO SGC"
		else:
			cue = "SABOTAGE CONFIRMED — [E] MARKED DHD TO DIAL EARTH & SEND GDO IDC"
	qualification_label.text = _qual_prompt(
		"P2X-119 QUALIFICATION · [TAB] RECAP\n%s" % cue
	)
	qualification_panel.visible = true
