# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
@icon("res://addons/jres/icons/jres_format_loader.svg")
class_name JResFormatLoader
extends ResourceFormatLoader

# Godot registers named format scripts before autoloads, including for preload().
const _JResCodec := preload("../a2j/codec.gd")
const _JResDocument := preload("../a2j/document.gd")
const _JResProfile := preload("../profile.gd")
const _JResReport := preload("../report.gd")
const _JResSettings := preload("../settings.gd")
const _JResStorage := preload("../storage.gd")


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["jres"])


func _handles_type(type: StringName) -> bool:
	if type == &"" or type == &"Resource":
		return true
	var types: Variant = ProjectSettings.get_setting(_JResSettings.TYPES, {})
	if not types is Dictionary or types.is_empty():
		return false
	if types.has(type):
		return true
	# A picker can request a base type, e.g. Shape2D for a CircleShape2D.
	# Recognition is a hint. The decoder still checks the exact concrete type.
	var parents := _JResSettings.script_parents()
	for id: Variant in types:
		if typeof(id) not in [TYPE_STRING, TYPE_STRING_NAME]:
			continue
		var base := _JResSettings.base_type(id, parents, type)
		if base == type or (ClassDB.class_exists(base) and ClassDB.is_parent_class(base, type)):
			return true
	return false


func _recognize_path(path: String, type: StringName) -> bool:
	return _matches_file(path) and _handles_type(type)


static func _matches_file(path: String) -> bool:
	# Godot probes unrelated files while the editor is reloading script dependencies.
	return path.get_extension().to_lower() == "jres" and _JResStorage.project_path(path)


func _get_resource_type(path: String) -> String:
	if not _matches_file(path):
		return ""
	var id := _type_id(_metadata(path))
	if id.is_empty():
		return "Resource"
	if _JResProfile._native_type(id):
		return id
	var base := _JResSettings.base_type(id, _JResSettings.script_parents())
	return String(base) if _JResProfile._JResField.data_class(base) else "Resource"


func _get_resource_script_class(path: String) -> String:
	var id := _type_id(_metadata(path))
	return "" if id.is_empty() or _JResProfile._native_type(id) else id


func _load(path: String, original_path: String, _use_sub_threads: bool, cache_mode: int) -> Variant:
	if not _JResStorage.project_path(path) or (
			not original_path.is_empty() and not _JResStorage.project_path(original_path)):
		return ERR_UNAUTHORIZED
	var report := _JResReport.new()
	var profile := _JResSettings.profile()
	var text := _JResStorage.read(path, profile.max_bytes, report)
	if report.error != OK:
		return report.error
	var result := _JResCodec.decode(text, null, profile, report, path, cache_mode)
	if report.error != OK:
		push_error(str(report))
		return report.error
	return result


static func _metadata(path: String) -> Dictionary:
	if not _matches_file(path):
		return {}
	var report := _JResReport.new()
	var limits := _JResProfile.new()
	var text := _JResStorage.read(path, limits.max_bytes, report)
	if report.error != OK:
		return {}
	var data: Variant = _JResDocument.new(limits, report).parse(text)
	if (not data is Dictionary or not _JResDocument.integer(data.get("$version"))
			or data["$version"] != _JResDocument.FORMAT):
		return {}
	return data


static func _type_id(data: Dictionary) -> String:
	var id: Variant = data.get("$type")
	if not id is String or not _JResProfile.valid_id(id):
		return ""
	var types: Variant = ProjectSettings.get_setting(_JResSettings.TYPES, {})
	return id if types is Dictionary and types.has(id) else ""


func _get_dependencies(path: String, add_types: bool) -> PackedStringArray:
	var data := _metadata(path)
	if _type_id(data).is_empty():
		return PackedStringArray()
	var deps := {}
	_collect(data, _JResSettings.class_paths(), deps)
	var result := PackedStringArray()
	for file: String in deps:
		var type: String = deps[file] if add_types else ""
		if file.begins_with("uid://"):
			result.append(file + ("::" + type if add_types else ""))
			continue
		var uid := ResourceLoader.get_resource_uid(file)
		if uid != ResourceUID.INVALID_ID:
			result.append(ResourceUID.id_to_text(uid) + "::" + type + "::" + file)
		else:
			result.append(file + ("::" + type if add_types else ""))
	return result


static func _collect(data: Variant, paths: Dictionary, deps: Dictionary) -> void:
	if data is Array:
		for item: Variant in data:
			_collect(item, paths, deps)
	elif data is Dictionary:
		var id := _type_id(data)
		if paths.has(id):
			deps[paths[id]] = "Script"
		var ref: Variant = data.get("$ref")
		if ref is String and data.size() == 1:
			var file := _JResStorage.reference_path(ref)
			if not file.is_empty():
				deps[file] = "Resource"
			else:
				# During the first scan the target may not be indexed yet.
				var uid := _JResStorage.reference_uid(ref)
				if uid != ResourceUID.INVALID_ID and not ResourceUID.has_id(uid):
					deps[ref] = "Resource"
		for item: Variant in data.values():
			_collect(item, paths, deps)
