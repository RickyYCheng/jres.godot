# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends SceneTree

class Errors extends Logger:
	var failed := false

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_reason: String, _notify: bool, kind: int, _trace: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_WARNING:
			failed = true


func _initialize() -> void:
	var errors := Errors.new()
	OS.add_logger(errors)
	Vest._register_scene_tree(self)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var pattern := "res://tests/*.test.gd"
	if not args.is_empty():
		pattern = "res://tests/%s.test.gd" % args[0]
	var files := Vest.glob(pattern)
	var runner := VestLocalRunner.new()
	var result := await runner.run_glob(pattern, Vest.__.ONLY_DISABLED)
	print(TAPReporter.report(result))
	var complete := result.size() > 0 and result.subsuites.size() == files.size()
	for suite in result.subsuites:
		complete = complete and suite.size() > 0
	if not complete:
		printerr("No tests or incomplete test discovery.")
	OS.remove_logger(errors)
	var success := complete and not errors.failed and result.get_aggregate_status() == VestResult.TEST_PASS
	print("JRES_TESTS count=%d success=%s" % [result.size(), success])
	quit(0 if success else 1)
