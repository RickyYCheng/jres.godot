# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

const _JResProfile := preload("profile.gd")
const TYPES := "jres/types"


static func class_paths() -> Dictionary:
	var classes := {}
	for entry in ProjectSettings.get_global_class_list():
		if (entry.language == &"GDScript" and not entry.is_abstract
				and entry.path.begins_with("res://") and entry.path.ends_with(".gd")):
			classes[String(entry["class"])] = String(entry.path)
	return classes


static func script_parents() -> Dictionary:
	var parents := {}
	for entry in ProjectSettings.get_global_class_list():
		parents[entry["class"]] = entry.base
	return parents


# Resolve script ancestry from editor metadata without loading any scripts.
static func base_type(type: StringName, parents: Dictionary, stop_at: StringName = &"") -> StringName:
	var seen := {}
	while parents.has(type) and type != stop_at:
		if seen.has(type):
			return &""
		seen[type] = true
		type = parents[type]
	return type


## Read only trusted project settings. No path or class lookup comes from a .jres file.
static func profile() -> _JResProfile:
	var result := _JResProfile.new()
	var types: Variant = ProjectSettings.get_setting(TYPES, {})
	if not types is Dictionary:
		result._reject()
		return result
	var paths := class_paths() if not types.is_empty() else {}
	for id: Variant in types:
		var fields: Variant = types[id]
		if typeof(id) not in [TYPE_STRING, TYPE_STRING_NAME] or typeof(fields) not in [TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
			result._reject()
			return result
		if _JResProfile._native_type(id):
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
	return result
