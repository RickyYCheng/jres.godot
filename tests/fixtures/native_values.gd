# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends Resource

@export var node := NodePath("Player/Body:position")
@export var cell := Vector2i(3, -4)
@export var direction := Vector3(1, 2.5, 3)
@export var point := Vector4(0.25, -1, 3.5, 12)
@export var quad := Vector4i(-2, 3, -5, 7)
@export var region := Rect2(-2, 3, -4, 5)
@export var area := Rect2i(-1, 1, -3, 3)
@export var bounds := AABB(Vector3(1, 2, 3), Vector3(4, 5, 6))
@export var plane := Plane(Vector3.UP, 4)
@export var rotation := Quaternion(Vector3.UP, 0.25)
@export var basis := Basis.from_scale(Vector3(1, 2, 3))
@export var transform := Transform3D(Basis(Vector3.UP, 0.4), Vector3(-5, 1, 0))
@export var projection := Projection.create_perspective(50, 1.5, 0.2, 100)
@export var integers := PackedInt32Array([-2147483648, 2147483647])
@export var floats := PackedFloat32Array([-3.5, 0.1])
@export var doubles := PackedFloat64Array([1.125, -0.125, 1e-20])
@export var points := PackedVector3Array([Vector3(1, -2, 3)])
@export var quads := PackedVector4Array([Vector4(1, 2, 3, 4)])
@export var colors := PackedColorArray([Color.CORAL, Color.AQUA])
@export var names: Dictionary[String, StringName] = {"go": &"walk"}
@export var path_list: Array[NodePath] = [^"Root/X"]
