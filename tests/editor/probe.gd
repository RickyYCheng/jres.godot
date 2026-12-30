@tool
extends EditorPlugin

var _mode := ""
var _failed := false
var _ui: EditorInspector


func _enter_tree() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--jres-ui":
		_mode = args[1]
		_run.call_deferred()


func _frames(count: int = 3) -> void:
	for i in count:
		await get_tree().process_frame


func _check(condition: bool, action: String) -> bool:
	print("PASS " if condition else "FAIL ", action)
	_failed = _failed or not condition
	return condition


func _run() -> void:
	# Wait until the initial scan and the deferred workspace restoration finish.
	var files := EditorInterface.get_resource_filesystem()
	var stable := 0
	while stable < 25:
		await _frames(1)
		if files.is_scanning() or files.get_file_type("res://examples/alpha.jres").is_empty():
			stable = 0
		else:
			stable += 1
	_ui = EditorInterface.get_inspector()
	print("JRES_GUI ", _mode, " ", DisplayServer.get_name(), " ", RenderingServer.get_current_rendering_method())
	_check(DisplayServer.get_name() != "headless", "real graphics editor")
	if _mode == "create":
		await _create()
	elif _mode == "reopen":
		await _reopen()
	elif _mode == "edit":
		await _edit_links()
	elif _mode == "verify":
		await _verify_links()
	elif _mode == "config":
		await _configure()
	elif _mode == "native":
		await _native()
	elif _mode == "native-reopen":
		await _native_reopen()
	else:
		_check(false, "unknown editor case")
	print("JRES_EDITOR ", _mode, " ", "FAILED" if _failed else "PASSED")
	await _frames(4)
	get_tree().quit(1 if _failed else 0)


func _capture(label: String, window: Window = null) -> void:
	await _frames(2)
	RenderingServer.force_draw()
	var view := window if window != null else get_tree().root
	var image := view.get_texture().get_image()
	if window == null:
		var region := Rect2i(_ui.get_global_rect()).grow_individual(0, 100, 0, 0)
		image = image.get_region(region.intersection(Rect2i(Vector2i.ZERO, image.get_size())))
	var error := image.save_png("res://.godot/%s-%s.png" % [_mode, label])
	_check(error == OK, "capture " + label)


func _window(type: String) -> Window:
	for window: Window in get_tree().root.find_children("*", "Window", true, false):
		if window.visible and window.is_class(type):
			return window
	return null


func _create(resource_type := "JResHit", filename := "new_hit", property := "power", number := 56) -> void:
	var dock := EditorInterface.get_file_system_dock()
	var tree := dock.find_children("*", "Tree", true, false)[0] as Tree
	tree.empty_clicked.emit(Vector2(24, 24), MOUSE_BUTTON_RIGHT)
	await _frames()
	var menu := _window("PopupMenu") as PopupMenu
	if not _check(menu != null, "open FileSystem context menu"):
		return
	var option := -1
	for i in menu.item_count:
		if menu.get_item_text(i).contains("Resource"):
			option = menu.get_item_id(i)
			break
	if not _check(option >= 0, "New Resource action"):
		return
	menu.hide()
	menu.id_pressed.emit(option)
	await _frames(5)
	var create := _window("CreateDialog") as ConfirmationDialog
	if not _check(create != null, "resource type dialog"):
		return
	var search := create.gui_get_focus_owner() as LineEdit
	if not _check(search != null, "type search"):
		return
	search.text = resource_type
	search.text_changed.emit(search.text)
	await _frames(5)
	await _capture("type", create)
	create.get_ok_button().pressed.emit()
	await _frames(6)
	var save := _window("EditorFileDialog") as EditorFileDialog
	if not _check(save != null, "file save dialog"):
		return
	print("DEFAULT ", save.current_file, " ", save.filters)
	_check(save.current_file.get_extension() == "jres", "default .jres")
	_check("tres" in str(save.filters), "keeps .tres")
	await _capture("default", save)
	save.current_file = filename + "." + save.current_file.get_extension()
	save.get_ok_button().pressed.emit()
	await _frames(8)
	var current := _ui.get_edited_object() as Resource
	if not _check(current != null, "new resource inspected"):
		return
	_check("jres" not in ResourceSaver.get_recognized_extensions(Resource.new()), "unregistered resource unchanged")
	_check(current.resource_path == "res://" + filename + ".jres", "native creation path")
	await _capture("inspector")
	if not await _number(_ui, number, property) or not await _save():
		return
	await _capture("saved")
	var raw := JSON.parse_string(FileAccess.get_file_as_string(current.resource_path)) as Dictionary
	_check(raw["$type"] == resource_type, "JSON contains the chosen type")
	_check(raw[property] == number, "new file JSON contains edit")
	_check(not raw.has("preview_only"), "unregistered field stays off disk")


func _key(code: Key, unicode: int = 0, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.unicode = unicode
		event.ctrl_pressed = ctrl
		get_viewport().push_input(event, true)


func _click(control: Control, ratio := Vector2(0.5, 0.5)) -> void:
	var position := control.get_global_rect().position + control.size * ratio
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_viewport().push_input(motion, true)
	await _frames(2)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event, true)
	await _frames(3)


func _row(root: Node, field: String) -> EditorProperty:
	for row: EditorProperty in root.find_children("*", "EditorProperty", true, false):
		if row.is_visible_in_tree() and row.get_edited_property() == field:
			return row
	return null


func _number(root: Node, value: int, property := "power") -> bool:
	var row := _row(root, property)
	if not _check(row != null, property + " is visible"):
		return false
	var sliders := row.find_children("*", "EditorSpinSlider", true, false)
	if not _check(not sliders.is_empty(), property + " spin control"):
		return false
	var slider := sliders[0] as EditorSpinSlider
	await _click(slider, Vector2(0.4, 0.32))
	var focus := get_viewport().gui_get_focus_owner()
	if not _check(focus is LineEdit, property + " field accepts input"):
		return false
	_key(KEY_A, 0, true)
	for character in str(value):
		var code := character.unicode_at(0)
		_key(code as Key, code)
	_key(KEY_ENTER)
	await _frames()
	return _check(int(slider.value) == value, "%s = %d" % [property, value])


func _save() -> bool:
	var dock: Node = _ui
	while dock != null and not dock.is_class("InspectorDock"):
		dock = dock.get_parent()
	if not _check(dock != null, "Inspector dock"):
		return false
	for button: Button in dock.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.tooltip_text.contains("Save the currently edited resource"):
			if not _check(not button.disabled, "Inspector save enabled"):
				return false
			await _click(button)
			await _frames(4)
			return true
	return _check(false, "Inspector save button")


func _open(path: String) -> bool:
	var dock := EditorInterface.get_file_system_dock()
	var files := EditorInterface.get_resource_filesystem()
	var tree := dock.find_children("*", "Tree", true, false)[0] as Tree
	for i in 60:
		if not files.is_scanning() and not files.get_file_type(path).is_empty():
			break
		await _frames(1)
	if not _check(not files.get_file_type(path).is_empty(), "indexed " + path):
		return false
	dock.navigate_to_path(path)
	await _frames()
	# The editor may restore its previous cursor after navigation. Activate the
	# selected resource itself, never the folder left under the cursor.
	var target: TreeItem
	for i in 60:
		target = tree.get_root()
		while target != null and target.get_metadata(0) != path:
			target = target.get_next_in_tree()
		if target != null:
			break
		await _frames(1)
	if not _check(target != null, "listed " + path):
		return false
	tree.deselect_all()
	target.select(0)
	if not _check(tree.get_selected() == target, "selected " + path):
		return false
	tree.item_activated.emit()
	print("ACTIVATED ", path, " type=", files.get_file_type(path), " inspected=", _ui.get_edited_object())
	for i in 60:
		await _frames(1)
		var current := _ui.get_edited_object() as Resource
		if current != null and current.resource_path == path:
			await _frames(4)
			return _check(true, "open " + path)
	print("INSPECTED ", _ui.get_edited_object(), " cached=", ResourceLoader.has_cached(path))
	await _capture("open-failed", get_tree().root)
	return _check(false, "open " + path)


func _reopen() -> void:
	if not await _open("res://new_hit.jres"):
		return
	_check(_ui.get_edited_object().get("power") == 56, "saved edit survived restart")
	_check(_row(_ui, "preview_only") != null, "unregistered field remains visible")
	await _capture("inspector")
	if not await _open("res://examples/beta.jres"):
		return
	var current := _ui.get_edited_object() as Resource
	var row := _row(_ui, "repeat_hit")
	if not _check(row != null and current.get("repeat_hit") == null, "empty Resource drop target"):
		return
	var picker := row.find_children("*", "EditorResourcePicker", true, false)[0] as EditorResourcePicker
	var file := "res://new_hit.jres"
	var uid := ResourceUID.path_to_uid(file)
	if not _check(uid.begins_with("uid://"), "Godot assigned a UID to the new file"):
		return
	var dock := EditorInterface.get_file_system_dock()
	var drag := {"type": "files", "files": PackedStringArray([file]), "from": dock}
	dock.force_drag(drag, null)
	await _click(picker, Vector2(0.35, 0.5))
	var dropped := current.get("repeat_hit") as Resource
	if not _check(dropped != null and dropped.resource_path == file, "drop new file into Resource picker"):
		return
	if not await _save():
		return
	var parent := JSON.parse_string(FileAccess.get_file_as_string("res://examples/beta.jres")) as Dictionary
	_check(parent.repeat_hit == {"$ref": uid}, "Godot UID saved without registration")
	_check(not ProjectSettings.has_setting("jres/references"), "no registry after drop")
	await _capture("drop")


func _expand(field: String) -> EditorProperty:
	var row := _row(_ui, field)
	if not _check(row != null, "Inspector row " + field):
		return null
	if _row(row, "power") != null:
		return row
	var pickers := row.find_children("*", "EditorResourcePicker", true, false)
	if not _check(not pickers.is_empty(), "resource picker " + field):
		return null
	var picker := pickers[0] as EditorResourcePicker
	await _click(picker, Vector2(0.35, 0.5))
	await _frames(3)
	if not _check(_row(row, "power") != null, "expand " + field):
		return null
	return row


func _resource_action(field: String, label: String) -> bool:
	var row := _row(_ui, field)
	if not _check(row != null, "resource row " + field):
		return false
	var picker := row.find_children("*", "EditorResourcePicker", true, false)[0] as EditorResourcePicker
	await _click(picker, Vector2(0.94, 0.5))
	var menu := _window("PopupMenu") as PopupMenu
	if not _check(menu != null, "native resource menu"):
		return false
	var action := -1
	for i in menu.item_count:
		if menu.get_item_text(i) == label and not menu.is_item_disabled(i):
			action = menu.get_item_id(i)
			break
	if not _check(action >= 0, "Godot " + label + " action"):
		return false
	if label == "Save":
		await _capture("menu", menu)
	menu.hide()
	menu.id_pressed.emit(action)
	await _frames(5)
	return true


func _edit_links() -> void:
	if not await _open("res://examples/alpha.jres"):
		return
	var current := _ui.get_edited_object() as Resource
	var embedded := await _expand("embedded")
	if embedded == null or not await _number(embedded, 64):
		return
	var shared := await _expand("shared_hit")
	if shared == null or not await _number(shared, 84):
		return
	if not await _save():
		return
	var parent := JSON.parse_string(FileAccess.get_file_as_string("res://examples/alpha.jres")) as Dictionary
	var other := JSON.parse_string(FileAccess.get_file_as_string("res://examples/shared.jres")) as Dictionary
	_check(parent.embedded.power == 64 and parent.repeat_hit["$ref"] == parent.embedded["$id"], "inline edit and identity")
	_check(parent.shared_hit == {"$ref": "uid://cyy2igosjlnnt"} and other.power == 23, "parent does not overwrite shared file")
	await _capture("parent")
	if not await _resource_action("shared_hit", "Save"):
		return
	_check(is_same(_ui.get_edited_object(), current), "Save stays on the parent")
	other = JSON.parse_string(FileAccess.get_file_as_string("res://examples/shared.jres")) as Dictionary
	_check(other.power == 84, "save shared file from its field menu")
	if not await _resource_action("shared_hit", "Edit"):
		return
	_check(is_same(_ui.get_edited_object(), current.get("shared_hit")), "switch retains edited object")
	if not await _save():
		return
	other = JSON.parse_string(FileAccess.get_file_as_string("res://examples/shared.jres")) as Dictionary
	_check(other.power == 84, "shared edit saved separately")
	await _capture("shared")


func _verify_links() -> void:
	if not await _open("res://examples/alpha.jres"):
		return
	var alpha := _ui.get_edited_object() as Resource
	_check(alpha.get("embedded").power == 64, "inline edit survives restart")
	_check(is_same(alpha.get("steps")[3], alpha.get("embedded")), "same inline object")
	await _expand("embedded")
	await _expand("shared_hit")
	await _capture("alpha")
	if not await _open("res://examples/beta.jres"):
		return
	var beta := _ui.get_edited_object() as Resource
	var dropped := beta.get("repeat_hit") as Resource
	_check(dropped != null and dropped.resource_path == "res://new_hit.jres" and dropped.get("power") == 56,
			"dropped file survives restart")
	_check(beta.get("shared_hit").power == 84, "shared edit survives restart")
	_check(is_same(alpha.get("shared_hit"), beta.get("shared_hit")), "shared across two files")
	await _expand("shared_hit")
	await _capture("beta")


func _configure() -> void:
	var found := false
	for menu: PopupMenu in get_tree().root.find_children("*", "PopupMenu", true, false):
		for index in menu.item_count:
			if menu.get_item_text(index) == "JRes Allowlist…":
				menu.index_pressed.emit(index)
				found = true
				break
		if found:
			break
	if not _check(found, "Project Tools menu entry"):
		return
	await _frames()
	var dialog := _window("ConfirmationDialog") as ConfirmationDialog
	if not _check(dialog != null, "allowlist dialog"):
		return
	_check(dialog.title == "JRes Allowlist", "English allowlist title")
	_check(dialog.get_ok_button().text == "Save to Project", "English save action")
	var options := dialog.find_children("*", "OptionButton", true, false)
	if not _check(options.size() == 1, "one type list for all entry points"):
		return
	var selector := options[0] as OptionButton
	for i in selector.item_count:
		if selector.get_item_text(i) == "JResCombo":
			selector.select(i)
			selector.item_selected.emit(i)
			break
	await _frames()
	var tree := dialog.find_children("*", "Tree", true, false)[0] as Tree
	var checked := 0
	for field in tree.get_root().get_children():
		if field.is_checked(0):
			checked += 1
	_check(checked == 7, "seven approved combo fields")
	await _capture("allowlist", dialog)
	var search := dialog.find_children("*", "LineEdit", true, false)[0] as LineEdit
	search.text = "circleshape2d"
	search.text_changed.emit(search.text)
	await _frames()
	if not _check(selector.item_count == 1 and selector.get_item_text(0) == "CircleShape2D", "filter native types by name"):
		return
	for item in tree.get_root().get_children():
		if item.get_text(0) == "radius":
			item.set_checked(0, true)
	await _capture("circle", dialog)
	dialog.get_ok_button().pressed.emit()
	await _frames(3)
	var disk := ConfigFile.new()
	_check(disk.load("res://project.godot") == OK, "read saved settings")
	var project: Dictionary = disk.get_value("jres", "types")
	_check(ProjectSettings.get_setting("jres/types") == project, "ProjectSettings matches the saved allowlist")
	_check(Array(project.CircleShape2D) == ["radius"], "selected built-in fields saved")
	_check(Array(project.JResHit) == ["power", "offset"], "custom resource fields unchanged")
	_check(not disk.has_section_key("jres", "external_types"), "no duplicate type list")
	_check(not disk.has_section_key("jres", "references"), "no file registry")


func _native() -> void:
	_check("jres" in ResourceSaver.get_recognized_extensions(CircleShape2D.new()), "native type enabled")
	_check("jres" not in ResourceSaver.get_recognized_extensions(StyleBoxFlat.new()), "unlisted native type unchanged")
	await _create("CircleShape2D", "circle", "radius", 43)
	var circle := _ui.get_edited_object() as CircleShape2D
	_check(circle != null and circle.get_script() == null and circle.radius == 43.0, "native type without a script")


func _native_reopen() -> void:
	if not await _open("res://circle.jres"):
		return
	var circle := _ui.get_edited_object() as CircleShape2D
	if not _check(circle != null and circle.get_script() == null and circle.radius == 43.0, "native edit survived restart"):
		return
	_check(ResourceLoader.get_resource_type(circle.resource_path) == "CircleShape2D", "native type metadata")
	_check(_row(_ui, "radius") != null, "built-in Inspector row")
	await _capture("circle")
