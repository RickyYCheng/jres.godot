# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends SceneTree

# Run each stage in a clean project with the same Godot executable as this script.
const MODES := ["create", "reopen", "edit", "verify", "config", "native", "native-reopen",
		"inheritance", "inheritance-reopen"]
# A host's global classes take precedence over bare types in GDScript annotations.
const HOST_TYPES := [
	"Report", "Profile", "Document", "Definition", "Graph", "Field", "Storage", "Settings",
	"Config", "Loader", "Saver", "Record", "FileScope", "Link", "FileLinks", "Codec", "Numbers",
	"TypeHandler", "A2J", "Util", "ArrayTypeHandler", "DictionaryTypeHandler", "VectorTypeHandler",
	"PackedArrayTypeHandler", "MiscTypeHandler", "ObjectTypeHandler", "ReferenceTypeHandler",
]
const NATIVE_CHECK := """extends Node

const SHAPE := preload("res://circle.jres")

func _ready() -> void:
	var circle := load("res://circle.jres") as CircleShape2D
	if circle == null or not is_same(SHAPE, circle) or circle.get_script() != null or circle.radius != 43.0:
		get_tree().quit(1)
		return
	var json := JRes.stringify(circle)
	var other := JRes.parse(json, &"CircleShape2D") as CircleShape2D
	if other == null or other.radius != circle.radius or other.get_script() != null:
		get_tree().quit(1)
		return
	print("JRES_NATIVE PASSED")
	get_tree().quit(0)
"""
const REFUSALS := [
	"ERROR: Resource file not found: user://external.jres",
	"ERROR: Error loading resource: 'user://external.jres'.",
	"ERROR: JRes $: Unexpected root type.",
	"ERROR: Failed loading resource: res://denied.jres.",
	"ERROR: Error loading resource: 'res://denied.jres'.",
	'SCRIPT ERROR: Parse Error: Could not preload resource file "res://denied.jres".',
	'ERROR: Failed to load script "res://rejected_preload.gd"',
]

var _work: DirAccess
var _reports: String


func _initialize() -> void:
	_work = DirAccess.create_temp("jres-verify")
	if _work == null:
		printerr("Cannot create the verification directory.")
		quit(1)
		return
	var root := _work.get_current_dir()
	_reports = ProjectSettings.globalize_path("res://.artifacts").path_join(root.get_file())
	if DirAccess.make_dir_recursive_absolute(_reports) != OK:
		printerr("Cannot create the report directory.")
		quit(1)
		return
	print("Reports in ", _reports)
	var passed := _suite(root.path_join("suite")) and _consumer(root.path_join("consumer"))
	if passed and "--with-editor" in OS.get_cmdline_user_args():
		passed = _editor(root.path_join("editor"))
	print("JRES_VERIFY success=", passed)
	quit(0 if passed else 1)


func _copy(source: String, dest: String) -> bool:
	if FileAccess.file_exists(source):
		return DirAccess.copy_absolute(ProjectSettings.globalize_path(source), dest) == OK
	var dir := DirAccess.open(source)
	if dir == null or DirAccess.make_dir_recursive_absolute(dest) != OK:
		return false
	for name in dir.get_directories() + dir.get_files():
		if dir.is_link(name) or not _copy(source.path_join(name), dest.path_join(name)):
			printerr("Failed to copy ", name)
			return false
	return true


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(text)


func _suite(folder: String) -> bool:
	for item: String in ["addons", "examples", "tests", "project.godot"]:
		if not _copy("res://" + item, folder.path_join(item)):
			return false
	if not _run(folder, "import", ["--import"], "first_scan_filesystem"):
		return false
	return _run(folder, "vest", ["--script", "res://tests/run.gd", "--quit-after", "1500"], "JRES_TESTS count=")


func _install(folder: String, editor: bool) -> bool:
	for item: String in ["addons/jres", "examples"]:
		if not _copy("res://" + item, folder.path_join(item)):
			return false
	if not _copy("res://tests/consumer", folder):
		return false
	for type: String in HOST_TYPES:
		for name: String in [type, "_" + type]:
			var base := "Resource\n\n@export var score: int" if name == "Report" else "RefCounted"
			if not _write(folder.path_join("host_%s.gd" % name), "class_name %s\nextends %s\n" % [name, base]):
				return false
	var settings := ConfigFile.new()
	if settings.load("res://project.godot") != OK:
		return false
	settings.set_value("application", "config/name", _reports.get_file())
	settings.set_value("application", "run/main_scene", "res://startup.tscn")
	var plugins := PackedStringArray(["res://addons/jres/plugin.cfg"])
	if editor:
		if not _copy("res://tests/editor", folder.path_join("addons/qa")):
			return false
		if not _copy("res://tests/fixtures/inheritance", folder.path_join("examples/inheritance")):
			return false
		plugins.append("res://addons/qa/plugin.cfg")
		var hit := folder.path_join("examples/hit.gd")
		var extra := '\n@export var preview_only: String = "editor preview"\n'
		if not _write(hit, FileAccess.get_file_as_string(hit) + extra):
			return false
	settings.set_value("editor_plugins", "enabled", plugins)
	return settings.save(folder.path_join("project.godot")) == OK


func _consumer(folder: String) -> bool:
	if not _install(folder, false) or not _run(folder, "consumer-import", ["--import"], "first_scan_filesystem"):
		return false
	if not _run(folder, "consumer", ["--quit-after", "100"], "JRES_CONSUMER PASSED"):
		return false
	if not _run(folder, "assignment", ["--script", "res://assignment.gd", "--quit-after", "100"], "JRES_ASSIGNMENT PASSED"):
		return false
	for extension: String in [".jres", ".jres.uid"]:
		var source := folder.path_join("examples/shared" + extension)
		if DirAccess.rename_absolute(source, folder.path_join("examples/moved" + extension)) != OK:
			return false
	if not _run(folder, "move-import", ["--import"], "first_scan_filesystem"):
		return false
	if not _run(folder, "move", ["--quit-after", "100", "--", "--moved"], "JRES_CONSUMER PASSED"):
		return false
	var scene := FileAccess.get_file_as_string(folder.path_join("startup.tscn"))
	if not _write(folder.path_join("refusal.tscn"), scene.replace("startup.gd", "refusal.gd")):
		return false
	if not _write(folder.path_join("denied.jres"), '{"$version":1,"$schema":1,"$type":"Unlisted","value":10}'):
		return false
	if not _write(folder.path_join("rejected_preload.gd"), 'extends Node\nconst UNKNOWN = preload("res://denied.jres")\n'):
		return false
	return _run(folder, "refusal", ["res://refusal.tscn", "--quit-after", "100"],
			"JRES_REFUSAL external=true unlisted=true preload=true valid=true")


func _editor(folder: String) -> bool:
	if not _install(folder, true):
		return false
	for mode: String in MODES:
		var args := PackedStringArray(["--editor", "--single-window", "--rendering-method", "gl_compatibility",
				"--resolution", "1600x1000", "--language", "en", "--quit-after", "650", "--", "--jres-ui", mode])
		var passed := _run(folder, mode, args, "JRES_EDITOR %s PASSED" % mode)
		var cache := folder.path_join(".godot")
		var copied := 0
		for file in DirAccess.get_files_at(cache):
			if file.begins_with(mode + "-") and file.ends_with(".png"):
				if DirAccess.copy_absolute(cache.path_join(file), _reports.path_join(file)) != OK:
					return false
				copied += 1
		if not passed or copied == 0:
			return false
	if not _write(folder.path_join("check_native.gd"), NATIVE_CHECK):
		return false
	var scene := FileAccess.get_file_as_string(folder.path_join("startup.tscn"))
	if not _write(folder.path_join("check_native.tscn"), scene.replace("startup.gd", "check_native.gd")):
		return false
	if not _run(folder, "native-runtime", ["res://check_native.tscn", "--quit-after", "100"], "JRES_NATIVE PASSED"):
		return false
	return _run(folder, "native-script", ["--script", "res://standalone.gd", "--quit-after", "100"], "JRES_SCRIPT PASSED")


func _run(folder: String, label: String, args: PackedStringArray, expected: String) -> bool:
	var log_path := _reports.path_join(label + ".log")
	var command := PackedStringArray(["--path", folder])
	if label not in MODES:
		command.append("--headless")
	command.append_array(args)
	var output := []
	var code := OS.execute(OS.get_executable_path(), command, output, true)
	# Godot closes its log file before reporting leaked objects and resources.
	# Capture both streams through process exit, including shutdown diagnostics.
	var text := "".join(output)
	if not _write(log_path, text):
		printerr("Cannot write ", log_path)
		return false
	if code != 0 or not text.contains(expected) or not _check_log(label, text):
		printerr("FAIL ", label, " (", code, ") ", log_path)
		return false
	print("PASS ", label)
	return true


func _check_log(label: String, text: String) -> bool:
	var diagnostics := PackedStringArray()
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("FAIL "):
			return false
		if line.begins_with("ERROR:") or line.begins_with("SCRIPT ERROR:") or line.begins_with("FATAL:") or line.begins_with("WARNING:"):
			diagnostics.append(line)
	if label == "assignment":
		return diagnostics.size() == 2 and diagnostics[0] == "ERROR: RectangleShape2D size cannot be negative." and diagnostics[1] == diagnostics[0]
	if label == "refusal":
		for line in diagnostics:
			if not REFUSALS.any(func(prefix: String) -> bool: return line.begins_with(prefix)):
				return false
		for prefix: String in REFUSALS:
			if not text.contains(prefix):
				return false
		return true
	if label == "vest" and RegEx.create_from_string(r"JRES_TESTS count=[1-9]\d* success=true").search(text) == null:
		return false
	return diagnostics.is_empty()
