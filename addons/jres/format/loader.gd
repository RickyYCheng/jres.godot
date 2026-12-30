@tool
class_name JResFormatLoader
extends ResourceFormatLoader

# Godot registers named format scripts before autoloads, including for preload().
const Codec := preload("../a2j/a2j.gd")
const Document := preload("../a2j/document.gd")
const Profile := preload("../profile.gd")
const Report := preload("../report.gd")
const Settings := preload("../settings.gd")
const Storage := preload("../storage.gd")


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["jres"])


func _handles_type(type: StringName) -> bool:
	if type == &"" or type == &"Resource":
		return true
	var types: Variant = ProjectSettings.get_setting(Settings.TYPES, {})
	return types is Dictionary and types.has(type)


func _recognize_path(path: String, type: StringName) -> bool:
	return Storage.project_path(path) and _handles_type(type)


func _get_resource_type(path: String) -> String:
	if not Storage.project_path(path):
		return ""
	var id := _type_id(_metadata(path))
	return id if Profile._BUILTINS.has(id) else "Resource"


func _get_resource_script_class(path: String) -> String:
	var id := _type_id(_metadata(path))
	return "" if Profile._BUILTINS.has(id) else id


func _load(path: String, original_path: String, _use_sub_threads: bool, cache_mode: int) -> Variant:
	if not Storage.project_path(path) or (not original_path.is_empty() and not Storage.project_path(original_path)):
		return ERR_UNAUTHORIZED
	var report := Report.new()
	var profile := Settings.profile(true)
	var text := Storage.read(path, profile.max_bytes, report)
	if report.error != OK:
		return report.error
	var result := Codec.decode(text, null, profile, report, path, cache_mode)
	if report.error != OK:
		push_error(str(report))
		return report.error
	return result


static func _metadata(path: String) -> Dictionary:
	if not Storage.project_path(path):
		return {}
	var report := Report.new()
	var limits := Profile.new()
	var text := Storage.read(path, limits.max_bytes, report)
	if report.error != OK:
		return {}
	var data: Variant = Document.new(limits, report).parse(text)
	if not data is Dictionary or not Document.integer(data.get("$version")) or data["$version"] != Document.FORMAT:
		return {}
	return data


static func _type_id(data: Dictionary) -> String:
	var id: Variant = data.get("$type")
	var types: Variant = ProjectSettings.get_setting(Settings.TYPES, {})
	if id is String and Profile.valid_id(id) and types is Dictionary and types.has(id):
		return id
	return ""


func _get_dependencies(path: String, add_types: bool) -> PackedStringArray:
	var data := _metadata(path)
	if _type_id(data).is_empty():
		return PackedStringArray()
	var deps := {}
	var links: Variant = ProjectSettings.get_setting(Settings.REFERENCES, {})
	if links is Dictionary:
		_collect(data, Settings.class_paths(), links, deps)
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


static func _collect(data: Variant, paths: Dictionary, links: Dictionary, deps: Dictionary) -> void:
	if data is Array:
		for item: Variant in data:
			_collect(item, paths, links, deps)
	elif data is Dictionary:
		var id := _type_id(data)
		if paths.has(id):
			deps[paths[id]] = "Script"
		var ref: Variant = data.get("$ref")
		if ref is String and links.get(ref) is String:
			var file := Settings.resource_path(links[ref])
			if not file.is_empty():
				deps[file] = "Resource"
			elif links[ref].begins_with("uid://") and ResourceUID.text_to_id(links[ref]) != ResourceUID.INVALID_ID:
				# During the first scan the target may not be indexed yet.
				deps[links[ref]] = "Resource"
		for item: Variant in data.values():
			_collect(item, paths, links, deps)
