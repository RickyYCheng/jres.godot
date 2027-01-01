# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

## Handles serialization for the Array type.
@tool
extends "a2j_type_handler.gd"


func _init() -> void:
	error_strings = [
		'Expected array or dictionary.',
	]


func to_json(array: Variant, ruleset: Dictionary) -> Variant:
	var context: _JResGraph = ruleset.context
	var field: _JResField = ruleset.field
	var member: _JResField = field.element if field.kind == TYPE_ARRAY else field
	if member.kind == TYPE_NIL and array.is_typed():
		report.fail(ruleset.path, "Declare the array member type.")
		return null
	var result: Array = []
	# Convert all items, keeping null slots in their original positions.
	for value: Variant in array:
		var path := "%s[%d]" % [ruleset.path, result.size()]
		var new_value: Variant = context._to_json(value, member, path, ruleset.depth + 1)
		if report.error != OK:
			return null
		result.append(new_value)
	return result


func from_json(json: Variant, ruleset: Dictionary) -> Variant:
	if not json is Array:
		report_error(0)
		return null
	var context: _JResGraph = ruleset.context
	var field: _JResField = ruleset.field
	var member: _JResField = field.element if field.kind == TYPE_ARRAY else field
	var result: Array = []
	for value: Variant in json:
		var path := "%s[%d]" % [ruleset.path, result.size()]
		var new_value: Variant = context._from_json(value, member, ruleset.scope, ruleset.owner, path, ruleset.depth + 1)
		if report.error != OK:
			return null
		# Keep the position of a forward reference until the next pass.
		result.append(new_value)
	return result
