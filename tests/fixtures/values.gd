# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
class_name JResTestValues
extends Resource

enum Mode { FIRST = 1, SECOND = 5 }

@export var mode: Mode = Mode.FIRST
@export var number: int = 9223372036854775807
@export var speed := 0.125
@export var label := &"run"
@export var point := Vector3i(-2, 4, 6)
@export var tint := Color.PURPLE
@export var transform := Transform2D(0.5, Vector2(1.0, -8.0))
@export var bytes := PackedByteArray([0, 255])
@export var ids := PackedInt64Array([9223372036854775807, -9223372036854775808])
@export var vectors := PackedVector2Array([Vector2(1.5, 0), Vector2(-1, 3)])
@export var strings := PackedStringArray(["", "😺", "hello"])
@export var labels: Array[StringName] = []
@export var counts: Dictionary[int, int] = {}
@export var raw: Array = []
@export var options: Dictionary = {}
@export var anything: Variant
