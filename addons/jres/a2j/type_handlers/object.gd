# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

## Handles serialization for the Object type.
@tool
extends "a2j_type_handler.gd"

const _JResStorage := preload("../../storage.gd")


func _init() -> void:
	init_data = {
		'object_ids': {},
		'encoded_objects': {},
	}


func to_json(object: Variant, ruleset: Dictionary) -> Variant:
	var context: _JResGraph = ruleset.context
	var field: _JResField = ruleset.field
	var path: String = ruleset.path
	if not object is Resource:
		report.fail(path, "Expected a registered resource.")
		return null
	var definition := context._profile._definition(object)
	if definition == null or (field != null and not definition.accepts(field.target)):
		report.fail(path, "Resource type not allowed here.")
		return null

	# A repeated object, including a reference to the root, has a local ID.
	var object_ids: Dictionary = context._process_data.object_ids
	var encoded: Dictionary = context._process_data.encoded_objects
	if object_ids.has(object):
		var previous: int = object_ids[object]
		encoded[previous]["$id"] = previous
		return _make_reference(previous)

	if field != null:
		if ruleset.automatic_resource_references and not object.is_built_in():
			if not _JResStorage.project_path(object.resource_path):
				report.fail(path, "Expected a project .jres resource.")
				return null
			return _make_reference(ResourceUID.path_to_uid(object.resource_path))
		var name: Variant = ruleset.property_reference_values.find_key(object)
		if name != null:
			return _make_reference(String(name))

	# Register before recursion, as in Any-JSON. Assign an on-disk ID only when used.
	var id := object_ids.size() + 1
	object_ids.set(object, id)
	var result := {"$type": String(definition.id)}
	encoded.set(id, result)
	for property in definition.fields:
		var property_value: Variant = object.get(property)
		var new_value: Variant = context._to_json(property_value, definition.fields[property],
				path + "." + property, ruleset.depth + 1)
		if report.error != OK:
			return null
		result.set(property, new_value)
	return result


func from_json(json: Variant, ruleset: Dictionary) -> Variant:
	var context: _JResGraph = ruleset.context
	var scope: _JResGraph._JResFileScope = ruleset.scope
	var owner: _JResGraph._JResRecord = ruleset.owner
	var path: String = ruleset.path
	if not json.get("$type") is String or not _JResProfile.valid_id(json["$type"]):
		report.fail(path, "Invalid resource type.")
		return -1
	var object_class: StringName = json["$type"]
	var definition: _JResProfile._JResDefinition = context._profile._types.get(object_class)
	if definition == null:
		report.fail(path, "Unknown resource type.")
		return -1
	var index := context._records.size()
	var record := _JResGraph._JResRecord.new()
	record.definition = definition
	record.location = path
	context._records.append(record)
	var count := 3 if owner == null else 1
	if json.has("$id"):
		var id: Variant = json["$id"]
		if not _JResDocument.integer(id) or id <= 0 or scope.ids_to_objects.has(int(id)):
			report.fail(path, "Invalid or duplicate local ID.")
			return -1
		scope.ids_to_objects.set(int(id), index)
		count += 1
	if json.size() != count + definition.fields.size():
		report.fail(path, "Unexpected or missing fields.")
		return -1

	# Use approved script metadata, never a script or field list from the input.
	for key in definition.fields:
		var field := definition.fields[key]
		var child_path := path + "." + key
		if not json.has(key):
			report.fail(child_path, "Missing required field.")
			return -1
		var new_value: Variant = context._from_json(json[key], field, scope, record, child_path, ruleset.depth + 1)
		if report.error != OK:
			return -1
		if not field.validator.is_null() and not _approved(field.validator, json[key]):
			report.fail(child_path, "Field validation failed.")
			return -1
		record.fields.set(key, new_value)
	if not definition.validator.is_null() and not _approved(definition.validator, json):
		report.fail(path, "Record validation failed.")
		return -1
	if owner == null:
		return index
	var link := _JResGraph._JResLink.new()
	link.index = index
	link.field = ruleset.field
	link.path = path
	owner.edges.append(link)
	return link


func _make_reference(name: Variant) -> Dictionary:
	return {"$ref": name}


# Any-JSON's deferred reference pass runs after validation and allocation.
func resolve_references(context: _JResGraph, record: _JResGraph._JResRecord) -> void:
	for property in record.fields:
		var field := record.definition.fields[property]
		var target: Variant
		var member_script: Script
		if field.kind in [TYPE_ARRAY, TYPE_DICTIONARY]:
			target = record.instance.get(property)
			if target is Array:
				member_script = target.get_typed_script()
			elif target is Dictionary:
				member_script = target.get_typed_value_script()
		var value: Variant = _resolve_reference(record.fields[property], field, context, member_script)
		if report.error != OK:
			return
		if field.kind == TYPE_ARRAY:
			value = _JResUtil.type_array(value, target)
		elif field.kind == TYPE_DICTIONARY:
			value = _JResUtil.type_dictionary(value, target)
		record.fields[property] = value


func _resolve_reference(value: Variant, field: _JResField, context: _JResGraph, member_script: Script) -> Variant:
	if value is _JResGraph._JResLink:
		var instance := context._records[value.index].instance
		# Property metadata can describe a local script only by its native base.
		# The typed container retains the actual script, even for an inner class.
		if member_script != null and not is_instance_of(instance, member_script):
			report.fail(value.path, "Reference has the wrong collection element type.")
			return null
		return instance
	if field.kind == TYPE_ARRAY:
		if field.element.kind == TYPE_OBJECT:
			for i in value.size():
				value[i] = _resolve_reference(value[i], field.element, context, member_script)
	if field.kind == TYPE_DICTIONARY:
		if field.element.kind == TYPE_OBJECT:
			for key: Variant in value:
				value[key] = _resolve_reference(value[key], field.element, context, member_script)
	return value


static func _approved(check: Callable, value: Variant) -> bool:
	if value is Dictionary or value is Array:
		value = value.duplicate(true)
	var accepted: Variant = check.call(value)
	return typeof(accepted) == TYPE_BOOL and accepted
