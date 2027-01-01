# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@abstract
class_name JResTestEffectBase
extends Resource

@export var base_value := 3
@export var preview_label := "Preview"
@export_storage var stored_code := 7
var runtime_value := 0


@abstract func evaluate() -> int
