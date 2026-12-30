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
@export var items: Array[JResTestItem] = []
@export var links: Dictionary[StringName, JResTestItem] = {}
