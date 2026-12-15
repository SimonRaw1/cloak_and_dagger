class_name Settings
extends RefCounted
## Player settings kept between sessions (saved to save_path): for now just
## the master volume, 0 (silent) to 1 (full), applied to the Master bus so it
## turns every sound up or down together.

static var save_path := "user://settings.cfg"
static var volume := 1.0


static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(save_path) == OK:
		volume = clampf(float(cf.get_value("audio", "volume", 1.0)), 0.0, 1.0)
	apply()


static func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "volume", volume)
	cf.save(save_path)


static func apply() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
