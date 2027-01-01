# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
@icon("res://addons/jres/icons/jres_format_saver.svg")
class_name JResFormatSaver
extends ResourceFormatSaver

const _JResCodec := preload("../a2j/codec.gd")
const _JResReport := preload("../report.gd")
const _JResSettings := preload("../settings.gd")
const _JResStorage := preload("../storage.gd")

# The editor plugin installs one priority saver. The automatic one is for games.
var editor_priority := false


func _recognize(resource: Resource) -> bool:
	if (Engine.is_editor_hint() and not editor_priority) or resource == null or resource is Script:
		return false
	var types: Variant = ProjectSettings.get_setting(_JResSettings.TYPES, {})
	if not types is Dictionary or types.is_empty():
		return false
	var source: Script = resource.get_script()
	var id := source.get_global_name() if source != null else StringName(resource.get_class())
	if id == &"" or not types.has(id):
		return false
	var profile := _JResSettings.profile()
	return profile.is_valid() and profile._definition(resource) != null


func _get_recognized_extensions(resource: Resource) -> PackedStringArray:
	if _recognize(resource):
		return PackedStringArray(["jres"])
	return PackedStringArray()


func _recognize_path(_resource: Resource, path: String) -> bool:
	return _JResStorage.project_path(ProjectSettings.localize_path(path))


func _save(resource: Resource, path: String, flags: int) -> Error:
	path = ProjectSettings.localize_path(path)
	if not _JResStorage.project_path(path):
		return ERR_UNAUTHORIZED
	var report := _JResReport.new()
	var link_files := (flags & ResourceSaver.FLAG_BUNDLE_RESOURCES) == 0
	var text := _JResCodec.stringify(resource, _JResSettings.profile(), report, link_files)
	if report.error == OK:
		_JResStorage.write(path, text, report)
	if report.error != OK:
		push_error(str(report))
	return report.error
