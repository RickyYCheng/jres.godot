@tool
extends ConfirmationDialog

const Profile := preload("../profile.gd")
const Settings := preload("../settings.gd")
const Storage := preload("../storage.gd")
const _KEYS := [Settings.TYPES, Settings.EXTERNAL, Settings.REFERENCES]

var _scope := OptionButton.new()
var _selector := OptionButton.new()
var _fields := Tree.new()
var _link := VBoxContainer.new()
var _id := LineEdit.new()
var _path := LineEdit.new()
var _file := EditorFileDialog.new()
var _note := Label.new()
var _remove: Button
var _paths := {}


func _init() -> void:
	title = "JRes 白名单"
	ok_button_text = "保存到项目"
	dialog_hide_on_ok = false
	var panel := VBoxContainer.new()
	add_child(panel)
	panel.custom_minimum_size = Vector2(460, 360) * EditorInterface.get_editor_scale()
	for option in ["工程资源", "外部数据", "跨文件引用"]:
		_scope.add_item(option)
	panel.add_child(_scope)
	panel.add_child(_selector)
	_fields.hide_root = true
	_fields.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_fields)
	panel.add_child(_link)
	_id.placeholder_text = "引用 ID，例如 effects.spark"
	_path.placeholder_text = "选择工程内的 .jres 文件"
	_path.editable = false
	_link.add_child(_id)
	_link.add_child(_path)
	var choose := Button.new()
	choose.text = "选择资源…"
	_link.add_child(choose)
	add_child(_file)
	_file.access = EditorFileDialog.ACCESS_RESOURCES
	_file.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file.add_filter("*.jres", "JRes")
	choose.pressed.connect(func() -> void: _file.popup_file_dialog())
	_file.file_selected.connect(func(path: String) -> void: _path.text = path)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(448, 52) * EditorInterface.get_editor_scale()
	panel.add_child(_note)
	_remove = add_button("取消登记", true, "remove")
	custom_action.connect(func(action: StringName) -> void:
		if action == &"remove":
			_apply(true))
	_scope.item_selected.connect(_refresh)
	_selector.item_selected.connect(_select)
	confirmed.connect(_apply.bind(false))


func open() -> void:
	_paths = Settings.class_paths()
	_refresh(_scope.selected)
	popup_centered_clamped(Vector2i(Vector2(496, 434) * EditorInterface.get_editor_scale()), 0.9)


func _settings() -> Dictionary:
	return ProjectSettings.get_setting(_KEYS[_scope.selected], {}).duplicate(true)


func _refresh(index: int) -> void:
	var references := index == 2
	_link.visible = references
	_fields.visible = not references
	_selector.clear()
	var settings := _settings()
	var names: Array = settings.keys()
	if references:
		_selector.add_item("新增引用")
	else:
		var parents := {}
		for entry in ProjectSettings.get_global_class_list():
			parents[entry["class"]] = entry.base
		for type: String in _paths:
			var base: StringName = parents[type]
			var seen := {}
			while parents.has(base) and not seen.has(base):
				seen[base] = true
				base = parents[base]
			if ClassDB.is_parent_class(base, &"Resource") and not type in names:
				names.append(type)
		for type: StringName in Profile._BUILTINS:
			if not type in names:
				names.append(String(type))
	names.sort()
	for type in names:
		_selector.add_item(type)
	_selector.select(0)
	_select(0)


func _select(index: int) -> void:
	var name := _selector.get_item_text(index)
	var settings := _settings()
	_remove.disabled = not settings.has(name)
	if _scope.selected == 2:
		_id.text = name if index else ""
		_id.editable = index == 0
		_path.text = Settings.resource_path(settings.get(name, ""))
		_note.text = "引用按 UID 跟随文件移动。外部数据不能访问此列表。"
		return
	_fields.clear()
	var root := _fields.create_item()
	var choices: Array = []
	if Profile._BUILTINS.has(name):
		choices = Profile._BUILTINS[name]
	elif _paths.has(name):
		var source := ResourceLoader.load(_paths[name], "GDScript") as GDScript
		if source != null:
			for prop in source.get_script_property_list():
				if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and prop.usage & PROPERTY_USAGE_STORAGE:
					var trial := Profile.new()
					if trial.allow_type(source, [prop.name]):
						choices.append(prop.name)
	for field: String in choices:
		var item := _fields.create_item(root)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, true)
		item.set_text(0, field)
		item.set_checked(0, field in settings.get(name, []))
	_note.text = "只读写勾选的字段。修改已有文件的字段集合前，请先安排数据迁移。"
	if choices.is_empty():
		_note.text = "没有可登记的字段。请选择可实例化的 Resource 数据类型。"


func _apply(remove: bool) -> void:
	var settings := _settings()
	var name := _selector.get_item_text(_selector.selected)
	if remove:
		settings.erase(name)
	elif _scope.selected == 2:
		var id := _id.text.strip_edges()
		if not Profile.valid_id(id) or not Storage.project_path(_path.text):
			_note.text = "请填写有效 ID 并选择工程内的 .jres 文件。"
			return
		var uid := ResourceLoader.get_resource_uid(_path.text)
		if uid == ResourceUID.INVALID_ID or (settings.has(id) and name != id):
			_note.text = "该 ID 已被使用，或文件还没有 UID。"
			return
		settings[id] = ResourceUID.id_to_text(uid)
	else:
		var allowed := PackedStringArray()
		for item in _fields.get_root().get_children():
			if item.is_checked(0):
				allowed.append(item.get_text(0))
		if allowed.is_empty():
			_note.text = "请至少选择一个字段，或使用取消登记。"
			return
		settings[name] = allowed
	var key: String = _KEYS[_scope.selected]
	var previous: Variant = ProjectSettings.get_setting(key)
	ProjectSettings.set_setting(key, settings)
	if not remove and not Settings.profile(_scope.selected != 1).is_valid():
		ProjectSettings.set_setting(key, previous)
		_note.text = "配置无效，请检查类型、字段或重复的引用。"
		return
	if ProjectSettings.save() != OK:
		ProjectSettings.set_setting(key, previous)
		_note.text = "无法写入项目设置。"
		return
	hide()
