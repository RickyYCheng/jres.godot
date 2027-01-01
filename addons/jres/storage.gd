# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

const _JResReport := preload("report.gd")


static func project_path(path: String) -> bool:
	return (path.begins_with("res://") and path.get_extension().to_lower() == "jres"
			and path == path.simplify_path() and not path.contains("\\")
			and not path.trim_prefix("res://").contains(":") and not path.contains("/../"))


static func reference_uid(ref: String) -> int:
	if not ref.begins_with("uid://"):
		return ResourceUID.INVALID_ID
	var uid := ResourceUID.text_to_id(ref)
	if uid == ResourceUID.INVALID_ID or ResourceUID.id_to_text(uid) != ref:
		return ResourceUID.INVALID_ID
	return uid


## Only the native project format can resolve a file reference.
static func reference_path(ref: String) -> String:
	if ref.begins_with("uid://"):
		var uid := reference_uid(ref)
		if uid == ResourceUID.INVALID_ID or not ResourceUID.has_id(uid):
			return ""
		ref = ResourceUID.get_id_path(uid)
	return ref if project_path(ref) else ""


static func read(path: String, limit: int, report: _JResReport) -> String:
	if path.get_extension().to_lower() != "jres":
		report.fail("$", "Expected a .jres file.", ERR_INVALID_PARAMETER)
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		report.fail("$", "Cannot open the file.", FileAccess.get_open_error())
		return ""
	var length := file.get_length()
	if length <= 0 or length > limit:
		report.fail("$", "Empty file or size limit exceeded.")
		return ""
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length or bytes.has(0):
		report.fail("$", "Invalid file contents.")
		return ""
	var text := bytes.get_string_from_utf8()
	# Godot consumes a leading UTF-8 BOM. Compare only the decoded payload.
	if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf:
		bytes = bytes.slice(3)
	if text.to_utf8_buffer() != bytes:
		report.fail("$", "Expected UTF-8 data.")
		return ""
	return text


static func write(path: String, text: String, report: _JResReport) -> Error:
	if path.get_extension().to_lower() != "jres" or text.is_empty():
		report.fail("$", "Expected a .jres file and valid text.", ERR_INVALID_PARAMETER)
		return report.error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		report.fail("$", "Cannot open the file for writing.", FileAccess.get_open_error())
		return report.error
	if not file.store_string(text) or file.get_error() != OK:
		report.fail("$", "Could not write complete document.", ERR_FILE_CANT_WRITE)
	file.close()
	return report.error
