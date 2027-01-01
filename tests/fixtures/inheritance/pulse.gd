# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

class_name JResTestPulse
extends JResTestScaledEffect

@export var pulses := 1


func evaluate() -> int:
	return base_value * factor * pulses
