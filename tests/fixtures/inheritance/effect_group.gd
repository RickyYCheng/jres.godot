# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

class_name JResTestEffectGroup
extends Resource

@export var primary: JResTestEffectBase
@export var effects: Array[JResTestEffectBase] = []
@export var lookup: Dictionary[String, JResTestScaledEffect] = {}
@export var shapes: Array[Shape2D] = []
@export var by_name: Dictionary[StringName, Shape2D] = {}
