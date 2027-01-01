# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends ConfirmationDialog

const _JResProfile := preload("../profile.gd")
const _JResSettings := preload("../settings.gd")

var _selector := OptionButton.new()
var _search := LineEdit.new()
var _names: Array[String] = []
var _fields := Tree.new()
var _note := Label.new()
var _remove: Button
var _paths := {}
var _types := {}


func _init() -> void:
	title = "JRes Allowlist"
	ok_button_text = "Save to Project"
	dialog_hide_on_ok = false
	var panel := VBoxContainer.new()
	add_child(panel)
	panel.custom_minimum_size = Vector2(460, 360) * EditorInterface.get_editor_scale()
	_search.placeholder_text = "Find a resource type"
	_search.clear_button_enabled = true
	_search.text_changed.connect(_filter)
	panel.add_child(_search)
	panel.add_child(_selector)
	_fields.hide_root = true
	_fields.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_fields)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(448, 52) * EditorInterface.get_editor_scale()
	panel.add_child(_note)
	_remove = add_button("Remove", true, "remove")
	custom_action.connect(func(action: StringName) -> void:
		if action == &"remove":
			_apply(true))
	_selector.item_selected.connect(_select)
	confirmed.connect(_apply.bind(false))


func open() -> void:
	_paths = _JResSettings.class_paths()
	_search.text = ""
	var entries: Variant = ProjectSettings.get_setting(_JResSettings.TYPES, {})
	_search.editable = entries is Dictionary and entries.keys().all(func(key: Variant) -> bool:
		return key is String or key is StringName)
	if _search.editable:
		_types = entries
		_refresh()
	else:
		_names.clear()
		_filter("")
		_note.text = "In Project Settings, set jres/types to a dictionary keyed by resource type names."
	popup_centered_clamped(Vector2i(Vector2(496, 434) * EditorInterface.get_editor_scale()), 0.9)
	_search.grab_focus()


func _refresh() -> void:
	_names.assign(_types.keys())
	_names.sort()
	var choices: Array[String] = []
	var parents := _JResSettings.script_parents()
	for type: String in _paths:
		var base := _JResSettings.base_type(type, parents)
		if _JResProfile._instantiable_base(base) and not _types.has(type):
			choices.append(type)
	for type: String in ClassDB.get_inheriters_from_class("Resource"):
		if not _types.has(type) and _JResProfile._native_type(type) and not _JResProfile._properties(type).is_empty():
			choices.append(type)
	choices.sort()
	_names.append_array(choices)
	_filter("")


func _filter(query: String) -> void:
	_selector.clear()
	for type in _names:
		if query.is_empty() or type.containsn(query):
			_selector.add_item(type)
	get_ok_button().disabled = _selector.item_count == 0
	if _selector.item_count == 0:
		_fields.clear()
		_remove.disabled = true
		_note.text = "No matching resource types."
		return
	_selector.select(0)
	_select(0)


func _select(index: int) -> void:
	var name := _selector.get_item_text(index)
	var selected: Variant = _types.get(name, [])
	var valid := typeof(selected) in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]
	_remove.disabled = not _types.has(name)
	_fields.clear()
	var root := _fields.create_item()
	var groups := _field_groups(name)
	var editor_theme := EditorInterface.get_editor_theme()
	for type: String in groups:
		var section := _fields.create_item(root)
		section.set_text(0, type)
		section.set_selectable(0, false)
		section.set_custom_font(0, editor_theme.get_font("bold", "EditorFonts"))
		section.set_custom_bg_color(0, editor_theme.get_color("dark_color_1", "Editor"))
		var icon := type if editor_theme.has_icon(type, "EditorIcons") else "Object"
		section.set_icon(0, editor_theme.get_icon(icon, "EditorIcons"))
		for field: String in groups[type]:
			var item := _fields.create_item(section)
			item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
			item.set_editable(0, true)
			item.set_text(0, field)
			item.set_checked(0, valid and field in selected)
	get_ok_button().disabled = groups.is_empty()
	_note.text = "JRes reads and writes only checked fields. Plan a migration before changing fields in existing files."
	if groups.is_empty():
		_note.text = "No eligible fields. Choose a Resource type with stored fields and a constructor that needs no arguments."
	elif not valid:
		_note.text = "This type has an invalid field list. Select the fields to save or click Remove."


func _field_groups(type: String) -> Dictionary:
	var base := StringName(type)
	var source: GDScript
	if _paths.has(type):
		source = ResourceLoader.load(_paths[type], "GDScript") as GDScript
		if not _JResProfile._script_type(source):
			return {}
		base = source.get_instance_base_type()
	elif not _JResProfile._native_type(base):
		return {}
	var fields := _JResProfile._properties(base, source)
	var groups := {}
	# Script categories identify the declaring class without constructing an instance.
	if source != null:
		var current: Script = source
		var declaring_type := type
		for prop in source.get_script_property_list():
			if prop.usage & PROPERTY_USAGE_CATEGORY and current != null and prop.hint_string == current.resource_path:
				declaring_type = String(current.get_global_name())
				if declaring_type.is_empty():
					declaring_type = current.resource_path.get_file()
				current = current.get_base_script()
			elif prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and fields.has(prop.name):
				groups.get_or_add(declaring_type, []).append(prop.name)
	while base != &"Resource":
		for prop in ClassDB.class_get_property_list(base, true):
			if fields.has(prop.name):
				groups.get_or_add(String(base), []).append(prop.name)
		base = ClassDB.get_parent_class(base)
	return groups


func _apply(remove: bool) -> void:
	if _selector.selected < 0:
		return
	var settings := _types.duplicate()
	var name := _selector.get_item_text(_selector.selected)
	if remove:
		settings.erase(name)
	else:
		var allowed := PackedStringArray()
		for section in _fields.get_root().get_children():
			for item in section.get_children():
				if item.is_checked(0):
					allowed.append(item.get_text(0))
		if allowed.is_empty():
			_note.text = "Select at least one field or click Remove."
			return
		settings[name] = allowed
	var key := _JResSettings.TYPES
	var previous: Variant = ProjectSettings.get_setting(key)
	ProjectSettings.set_setting(key, settings)
	if not remove and not _JResSettings.profile().is_valid():
		ProjectSettings.set_setting(key, previous)
		_note.text = "Check the selected type and fields."
		return
	if ProjectSettings.save() != OK:
		ProjectSettings.set_setting(key, previous)
		_note.text = "Could not save project settings."
		return
	hide()
