extends SceneTree
## Verifies Sprint 50 visual, shader/texture, rigged Blender model, and GEN-07 audio contracts.


func _init() -> void:
	call_deferred("run")


func run() -> void:
	# 1. Audio contracts: GEN-07 distinct weapons, footsteps, door slide, and ambience WAVs
	for wav_path: String in [
		"res://audio/sfx_mp5sd.wav",
		"res://audio/sfx_m9.wav",
		"res://audio/sfx_footstep_concrete.wav",
		"res://audio/sfx_footstep_dirt.wav",
		"res://audio/sfx_modular_door.wav",
		"res://audio/sfx_iris_close.wav",
		"res://audio/sfx_iris_open.wav",
		"res://audio/sfx_glider_plasma.wav",
		"res://audio/amb_sgc_hum.wav",
		"res://audio/amb_goauld_drone.wav",
		"res://audio/amb_offworld_wind.wav",
	]:
		assert(ResourceLoader.exists(wav_path), "Missing audio: " + wav_path)
		var wav := load(wav_path) as AudioStreamWAV
		assert(wav != null and wav.get_length() > 0.05, "Invalid WAV: " + wav_path)
	var iris_close_wav := load("res://audio/sfx_iris_close.wav") as AudioStreamWAV
	var iris_open_wav := load("res://audio/sfx_iris_open.wav") as AudioStreamWAV
	assert(iris_close_wav.get_length() >= 1.5 and iris_close_wav.get_length() <= 2.0, "Iris close duration out of 1.5-2.0s band")
	assert(iris_open_wav.get_length() >= 1.5 and iris_open_wav.get_length() <= 2.0, "Iris open duration out of 1.5-2.0s band")

	var mp5 := WeaponMP5.new()
	var m9 := WeaponM9.new()
	var p90 := WeaponP90.new()
	assert(mp5.fire_sound_path == "res://audio/sfx_mp5sd.wav", mp5.fire_sound_path)
	assert(m9.fire_sound_path == "res://audio/sfx_m9.wav", m9.fire_sound_path)
	assert(p90.fire_sound_path == "res://audio/sfx_p90.wav", p90.fire_sound_path)
	mp5.free()
	m9.free()
	p90.free()

	# 2. Goa'uld PBR & V3 lighting palette
	var goauld_theme := LevelThemeResolver.registry()[&"goauld"] as LevelVisualTheme
	assert(goauld_theme.lighting != null and goauld_theme.lighting.id == &"goauld")
	assert(goauld_theme.lighting.fixture_energy > 1.2 and goauld_theme.lighting.ambient_energy < 0.6)
	var bronze := load("res://resources/level_themes/goauld/bronze.tres") as StandardMaterial3D
	var gold := load("res://resources/level_themes/goauld/gold.tres") as StandardMaterial3D
	var wall_mat := goauld_theme.materials.get("wall") as StandardMaterial3D
	assert(wall_mat != null and wall_mat.albedo_texture != null and wall_mat.normal_texture != null)
	assert(bronze != null and bronze.albedo_texture != null and bronze.normal_texture != null and bronze.metallic > 0.8)
	assert(gold != null and gold.albedo_texture != null and gold.emission_enabled and gold.metallic > 0.9)

	# 3. Alpha-cutout Pine tree (MAT-01 / GEN-04) & GateRoom Probe/Consoles (GEN-02)
	var pine := (load("res://scenes/props/AlphaPineTree.scn") as PackedScene).instantiate()
	var canopy := pine.find_child("PineCanopy", true, false) as MeshInstance3D
	assert(canopy != null)
	var canopy_mat := canopy.get_active_material(0) as StandardMaterial3D
	assert(canopy_mat != null and canopy_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	assert(canopy_mat.cull_mode == BaseMaterial3D.CULL_DISABLED)
	pine.free()

	var gateroom := (load("res://scenes/main/GateRoom.tscn") as PackedScene).instantiate()
	assert(gateroom.find_child("SGCReflectionProbe", true, false) is ReflectionProbe)
	var dial := gateroom.find_child("SGCDialingConsole", true, false)
	var crt := dial.find_child("CRTScreenCenter", true, false) as MeshInstance3D
	var crt_mat := crt.mesh.surface_get_material(0) as StandardMaterial3D
	assert(crt_mat != null and crt_mat.emission_enabled and crt_mat.emission_texture != null)
	gateroom.free()

	# 4. Lt. Vance human rig & Jaffa Blender role pauldrons/crests/pylons
	var surv := (load("res://scenes/entities/MissionSurvivor.tscn") as PackedScene).instantiate() as MissionSurvivor
	root.add_child(surv)
	await process_frame
	var rig := surv.find_child("RigVisual", true, false)
	assert(rig != null and rig.get("skeleton") is Skeleton3D)
	assert(rig.get("head_attachment") is BoneAttachment3D)
	assert(not surv.get_node("Visuals/BodyMesh").visible)
	surv.queue_free()

	var officer := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
	officer.combat_role = JaffaAI.ROLE_OFFICER
	root.add_child(officer)
	await process_frame
	assert(officer.find_child("RoleBoneAccent_Crest", true, false) is BoneAttachment3D)
	assert(officer.find_child("SculptedPauldron", true, false) != null or officer.find_child("RoleBoneAccent_Pauldron_Left", true, false) != null)
	officer.queue_free()

	var grenadier := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
	grenadier.combat_role = JaffaAI.ROLE_GRENADIER
	root.add_child(grenadier)
	await process_frame
	assert(grenadier.find_child("RoleBoneAccent_Pylon_L", true, false) is BoneAttachment3D)
	grenadier.queue_free()

	await process_frame
	print("test_sprint50_visuals_and_audio: PASS")
	await preload("res://tests/support/finish.gd").success(self)
