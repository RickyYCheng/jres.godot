# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
class_name JResTestMeter
extends Resource

static var constructions := 0
static var assignments := 0

@export var hit: JResHit
@export_range(0, 100, 1) var charge: int = 50:
	set(value):
		assignments += 1
		charge = value
@export var secret := "not-public"
@export_storage var internal := "hidden"
@export var unsafe: Script


func _init() -> void:
	constructions += 1
