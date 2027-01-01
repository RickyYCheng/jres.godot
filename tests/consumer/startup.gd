# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends Node

# This must be parsed before _ready(), without an autoload or runtime registration.
const FIRST := preload("res://examples/alpha.jres")
const SECOND := preload("res://examples/beta.jres")
const SHARED := preload("uid://cyy2igosjlnnt")

var _failed := false


func _ready() -> void:
	var loaded := load("res://examples/alpha.jres") as JResCombo
	_check(loaded != null and is_same(loaded, FIRST), "startup preload")
	_check(is_same(FIRST.shared_hit, SECOND.shared_hit) and is_same(SHARED, FIRST.shared_hit), "shared instance")
	_check(is_same(FIRST.embedded, FIRST.steps[3]) and FIRST.steps[1] == null, "typed array")
	_check(FIRST.steps.get_typed_script() == JResHit, "typed elements")
	_check("jres" in ResourceSaver.get_recognized_extensions(loaded), "runtime format saver")
	var expected := "res://examples/moved.jres" if "--moved" in OS.get_cmdline_user_args() else "res://examples/shared.jres"
	_check(SHARED.resource_path == expected, "Godot UID follows the file without a registry")
	_check(not ProjectSettings.has_setting("jres/references"), "no cross-file registry")
	_check(not ProjectSettings.has_setting("jres/external_types"), "one type list")
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.path.begins_with("res://addons/jres/"):
			_check(String(entry["class"]) in ["JRes", "JResFormatLoader", "JResFormatSaver"], "private handlers")
	_check(ResourceLoader.get_resource_uid(SHARED.resource_path) != ResourceUID.INVALID_ID, "resource UID")
	var from_text := JRes.parse(JRes.stringify(SHARED), JResHit) as JResHit
	_check(from_text != null and from_text.power == SHARED.power, "direct conversion")
	_check(not ResourceLoader.exists("user://external.jres"), "user data kept separate")
	_check_host_types()
	print("JRES_CONSUMER ", "FAILED" if _failed else "PASSED")
	get_tree().quit(1 if _failed else 0)


func _check_host_types() -> void:
	var host := load("res://host_Report.gd") as GDScript
	var rules: JRes.Profile = JRes.Profile.new()
	var report: JRes.Report = JRes.Report.new()
	_check(host != null and host.get_global_name() == &"Report" and rules.allow_type(host, ["score"]),
			"host Report is a distinct resource type")
	if _failed:
		return
	var data := {"$version": 1, "$schema": 1, "$type": "Report", "score": 42}
	var resource := JRes.to_native(data, host, rules, report)
	_check(report.error == OK and resource != null and resource.get_script() == host
			and JRes.from_native(resource, rules, report) == data, "host Report round trip")
	data.score = "invalid"
	_check(JRes.to_native(data, host, rules, report) == null and report.error != OK
			and report.path == "$.score", "JRes.Report describes errors in the host Report")


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL ", label)
	else:
		print("PASS ", label)
