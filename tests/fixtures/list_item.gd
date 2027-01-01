# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

class_name JResTestItem
extends Resource

var child_writes := 0

@export var child: JResTestItem:
	set(value):
		child_writes += 1
		child = value
@export var amount := 1
@export_storage var notes: Array[String] = []
@export_storage var journal: Dictionary[String, int] = {}
@export var value: Resource
# Literal export defaults retain their element script, which here is this same script.
@export var items: Array[JResTestItem] = _empty_items()
@export var links: Dictionary[StringName, JResTestItem] = _empty_links()


static func _empty_items() -> Array[JResTestItem]:
	return []


static func _empty_links() -> Dictionary[StringName, JResTestItem]:
	return {}
