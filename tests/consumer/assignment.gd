# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends SceneTree


# Run apart from Vest so the two real engine errors remain visible and countable.
func _initialize() -> void:
	var profile := JRes.Profile.new()
	if not profile.allow_builtin(&"RectangleShape2D", ["size"]):
		quit(1)
		return
	var direct := RectangleShape2D.new()
	var initial := direct.size
	direct.size = Vector2(-2, 5)
	var report := JRes.Report.new()
	var text := '{"$version":1,"$schema":1,"$type":"RectangleShape2D","size":[-2,5]}'
	var loaded := JRes.parse(text, &"RectangleShape2D", profile, report) as RectangleShape2D
	if report.error != OK or loaded == null or direct.size != initial or loaded.size != direct.size:
		quit(1)
		return
	var saved := JRes.stringify(loaded, profile, report)
	if report.error != OK or saved.is_empty() or saved != JRes.stringify(direct, profile):
		quit(1)
		return
	print("JRES_ASSIGNMENT PASSED")
	quit(0)
