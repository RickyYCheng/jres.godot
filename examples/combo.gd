# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

class_name JResCombo
extends Resource

@export var title: String = ""
@export var embedded: JResHit
@export var repeat_hit: JResHit
@export var shared_hit: JResHit
@export var steps: Array[JResHit] = []
@export var variants: Dictionary[StringName, JResHit] = {}
@export var enabled := true
