# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends Resource

var previous := 0

@export_range(0, 100, 1) var amount: int = 0:
	set(value):
		previous = value
		amount = clampi(value, 0, 100)
