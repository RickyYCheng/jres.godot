# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

## Handles serialization for the Dictionary type.
@tool
extends "a2j_type_handler.gd"


func _init() -> void:
	error_strings = [
		'Cannot convert from an invalid JSON representation.',
		'Could not resolve dictionary key.'
	]


func to_json(dict: Variant, ruleset: Dictionary) -> Variant:
	var context: _JResGraph = ruleset.context
	var field: _JResField = ruleset.field
	var member: _JResField = field.element if field.kind == TYPE_DICTIONARY else field
	var key_kind: int = field.key.kind if field.kind == TYPE_DICTIONARY else TYPE_NIL
	if key_kind == TYPE_NIL and member.kind == TYPE_NIL and dict.is_typed():
		report.fail(ruleset.path, "Declare the dictionary member types.")
		return null
	var result := {}
	for key: Variant in dict:
		if typeof(key) != (TYPE_STRING if key_kind == TYPE_NIL else key_kind):
			report.fail(ruleset.path, "Unexpected dictionary key type.")
			return null
		var value: Variant = dict[key]
		var name := str(key)
		if name.begins_with("$"):
			name = "$" + name
		var path := "%s[%d]" % [ruleset.path, result.size()]
		var new_value: Variant = context._to_json(value, member, path, ruleset.depth + 1)
		if report.error != OK:
			return null
		result.set(name, new_value)
	return result


func from_json(json: Variant, ruleset: Dictionary) -> Variant:
	if not json is Dictionary:
		report_error(0)
		return null
	var context: _JResGraph = ruleset.context
	var field: _JResField = ruleset.field
	var member: _JResField = field.element if field.kind == TYPE_DICTIONARY else field
	var key_kind: int = field.key.kind if field.kind == TYPE_DICTIONARY else TYPE_NIL
	var result := {}
	for source_key: String in json:
		var key: Variant = source_key
		if source_key.begins_with("$$"):
			key = source_key.substr(1)
		elif source_key.begins_with("$"):
			report.fail(ruleset.path, "Reserved dictionary key.")
			return null
		# Decode only the key type declared by the trusted property.
		if key_kind == TYPE_INT:
			if not _JResDocument.decimal_integer(key):
				report.fail(ruleset.path, "Invalid integer key.")
				return null
			key = key.to_int()
		elif key_kind == TYPE_STRING_NAME:
			key = StringName(key)
		var value: Variant = json[source_key]
		var path := "%s[%d]" % [ruleset.path, result.size()]
		var new_value: Variant = context._from_json(value, member, ruleset.scope, ruleset.owner, path, ruleset.depth + 1)
		if report.error != OK:
			return null
		result.set(key, new_value)
	return result
