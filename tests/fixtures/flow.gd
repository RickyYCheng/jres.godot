# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends Resource

var assignments: Array[String] = []

@export var first: int:
	set(value):
		assignments.append("first")
		first = value
@export var second: int:
	set(value):
		assignments.append("second")
		second = first + value
@export var refused: int = 7:
	set(value):
		assignments.append("refused")
		if value >= 0:
			refused = value
