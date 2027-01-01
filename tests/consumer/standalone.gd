# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends SceneTree


# Godot parses a --script entry before registering custom formats. Runtime load
# is available by the time SceneTree calls _initialize().
func _initialize() -> void:
	var circle := load("res://circle.jres") as CircleShape2D
	if circle == null or circle.get_script() != null or circle.radius != 43.0:
		quit(1)
		return
	print("JRES_SCRIPT PASSED")
	quit(0)
