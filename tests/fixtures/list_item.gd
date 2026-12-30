class_name JResTestItem
extends Resource

@export var child: JResTestItem
@export var amount := 1
@export_storage var notes: Array[String] = []
@export_storage var journal: Dictionary[String, int] = {}
@export var value: Resource
