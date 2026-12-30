@tool
extends RefCounted

const Profile := preload("profile.gd")
const Storage := preload("storage.gd")
const TYPES := "jres/types"
const EXTERNAL := "jres/external_types"
const REFERENCES := "jres/references"


static func class_paths() -> Dictionary:
	var classes := {}
	for entry in ProjectSettings.get_global_class_list():
		if entry.language == &"GDScript" and entry.path.begins_with("res://") and entry.path.ends_with(".gd"):
			classes[String(entry["class"])] = String(entry.path)
	return classes


static func resource_path(location: String) -> String:
	if location.begins_with("uid://"):
		var id := ResourceUID.text_to_id(location)
		if id == ResourceUID.INVALID_ID or not ResourceUID.has_id(id):
			return ""
		location = ResourceUID.get_id_path(id)
	return location if Storage.project_path(location) else ""


## Read only trusted project settings. No path or class lookup comes from a .jres file.
static func profile(project: bool) -> Profile:
	var result := Profile.new()
	var types: Variant = ProjectSettings.get_setting(TYPES if project else EXTERNAL, {})
	if not types is Dictionary:
		result._reject()
		return result
	var paths := class_paths() if not types.is_empty() else {}
	for id: Variant in types:
		var fields: Variant = types[id]
		if typeof(id) not in [TYPE_STRING, TYPE_STRING_NAME] or typeof(fields) not in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
			result._reject()
			return result
		if Profile._BUILTINS.has(id):
			result.allow_builtin(id, Array(fields))
		elif paths.has(id):
			var source := ResourceLoader.load(paths[id], "GDScript") as GDScript
			if source == null or source.get_global_name() != id:
				result._reject()
				return result
			result.allow_type(source, Array(fields))
		else:
			result._reject()
			return result
	if project:
		var links: Variant = ProjectSettings.get_setting(REFERENCES, {})
		if not links is Dictionary:
			result._reject()
			return result
		for id: Variant in links:
			if not id is String or not Profile.valid_id(id) or not links[id] is String:
				result._reject()
				return result
			var path := resource_path(links[id])
			if path.is_empty() or result._links.values().has(path):
				result._reject()
				return result
			result._links[id] = path
	return result
