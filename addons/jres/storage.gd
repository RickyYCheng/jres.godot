@tool
extends RefCounted

const Report := preload("report.gd")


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


static func read(path: String, limit: int, report: Report) -> String:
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
	if text.to_utf8_buffer() != bytes:
		report.fail("$", "Expected UTF-8 data.")
		return ""
	return text


static func write(path: String, text: String, report: Report) -> Error:
	if path.get_extension().to_lower() != "jres" or text.is_empty():
		report.fail("$", "Expected a .jres file and valid text.", ERR_INVALID_PARAMETER)
		return report.error
	var suffix := ".%d.%d.%d" % [OS.get_process_id(), OS.get_thread_caller_id(), Time.get_ticks_usec()]
	var temp := path + suffix + ".tmp"
	var previous := path + suffix + ".old.tmp"
	if FileAccess.file_exists(temp) or FileAccess.file_exists(previous):
		report.fail("$", "File transaction already exists.", ERR_ALREADY_EXISTS)
		return report.error
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		report.fail("$", "Cannot create temporary file.", FileAccess.get_open_error())
		return report.error
	var bytes := text.to_utf8_buffer()
	var stored := file.store_buffer(bytes)
	file.flush()
	var complete := stored and file.get_error() == OK and file.get_length() == bytes.size()
	file.close()
	if not complete:
		DirAccess.remove_absolute(temp)
		report.fail("$", "Could not write complete document.", ERR_FILE_CANT_WRITE)
		return report.error

	# On Windows a rename onto an existing target can remove it before the move.
	var replacing := FileAccess.file_exists(path)
	if replacing and DirAccess.rename_absolute(path, previous) != OK:
		DirAccess.remove_absolute(temp)
		report.fail("$", "Cannot preserve old file.", ERR_FILE_CANT_WRITE)
		return report.error
	var err := DirAccess.rename_absolute(temp, path)
	if err != OK:
		DirAccess.remove_absolute(temp)
		if replacing and DirAccess.rename_absolute(previous, path) != OK:
			report.fail("$", "Restore the original from the adjacent .old.tmp file.", err)
		else:
			report.fail("$", "Cannot commit file.", err)
		return report.error
	if replacing and DirAccess.remove_absolute(previous) != OK:
		push_warning("JRes: saved file, but could not remove old temporary copy.")
	return OK
