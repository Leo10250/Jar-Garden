class_name GardenAlbum
extends Control


signal shutter_requested
signal exit_requested
signal saved(success: bool)

var directory := "user://photos"
var capturing := false


func _ready() -> void:
	%Shutter.pressed.connect(shutter_requested.emit)
	%Done.pressed.connect(exit_requested.emit)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		exit_requested.emit()
		get_viewport().set_input_as_handled()


## Read back only the rendered game viewport, never the device screen.
func capture() -> void:
	if capturing or not visible:
		return
	if DisplayServer.get_name() == "headless":
		saved.emit(false)
		return
	capturing = true
	modulate.a = 0.0
	await RenderingServer.frame_post_draw
	var result := false
	if visible:
		var frame := get_viewport().get_texture().get_image()
		if frame != null and not frame.is_empty():
			result = save_frame(frame)
	modulate.a = 1.0
	capturing = false
	saved.emit(result)


func save_frame(frame: Image) -> bool:
	if frame == null or frame.is_empty():
		return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK:
		return false
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var stem := "garden_%s_%06d" % [stamp, Time.get_ticks_usec() % 1000000]
	var path := directory.path_join(stem + ".png")
	if FileAccess.file_exists(path):
		return false
	return frame.save_png(path) == OK


func photos() -> PackedStringArray:
	var paths := PackedStringArray()
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		for file in DirAccess.get_files_at(directory):
			if file.begins_with("garden_") and file.ends_with(".png"):
				paths.append(directory.path_join(file))
	paths.sort()
	paths.reverse()
	return paths
