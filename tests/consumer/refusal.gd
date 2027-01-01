# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends Node

# Run only in an isolated copy. The engine is expected to reject all three loads.
func _ready() -> void:
	var fresh := JResHit.new()
	var path := "user://external.jres"
	if JRes.save(fresh, path) != OK:
		get_tree().quit(1)
		return
	var external := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var unlisted := ResourceLoader.load("res://denied.jres", "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	var invalid_source := ResourceLoader.load("res://rejected_preload.gd", "GDScript") as GDScript
	var denied := external == null and unlisted == null and (invalid_source == null or not invalid_source.can_instantiate())
	var allowed := JRes.load(path, JResHit) as JResHit
	var passed := denied and allowed != null and allowed.power == fresh.power
	print("JRES_REFUSAL external=", external == null, " unlisted=", unlisted == null,
			" preload=", invalid_source == null or not invalid_source.can_instantiate(), " valid=", allowed != null)
	var removed := DirAccess.remove_absolute(path)
	get_tree().quit(0 if passed and removed == OK else 1)
