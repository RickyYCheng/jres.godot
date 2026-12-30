## Handles serialization for the Object type.
@tool
extends "a2j_type_handler.gd"

const Storage := preload("../../storage.gd")


func _init() -> void:
	init_data = {
		'ids_to_objects': {},
		'object_ids': {},
		'encoded_objects': {},
	}


func to_json(object: Variant, ruleset: Dictionary) -> Variant:
	var context: Graph = ruleset.context
	var field: Field = ruleset.field
	var path: String = ruleset.path
	if not object is Resource:
		report.fail(path, "Expected a registered resource.")
		return null
	var definition := context._profile._definition(object)
	if definition == null or (field != null and not definition.accepts(field.target)):
		report.fail(path, "Resource type not allowed here.")
		return null

	# A repeated object, including a reference to the root, has a local ID.
	var ids_to_objects: Dictionary = context._process_data.ids_to_objects
	var object_ids: Dictionary = context._process_data.object_ids
	var encoded: Dictionary = context._process_data.encoded_objects
	if object_ids.has(object):
		var previous: int = object_ids[object]
		encoded[previous]["$id"] = previous
		return _make_reference(previous)

	if field != null:
		if ruleset.automatic_resource_references and not object.is_built_in():
			if not Storage.project_path(object.resource_path):
				report.fail(path, "Expected a project .jres resource.")
				return null
			return _make_reference(ResourceUID.path_to_uid(object.resource_path))
		var name: Variant = ruleset.property_reference_values.find_key(object)
		if name != null:
			return _make_reference(String(name))

	# Register before recursion, as in Any-JSON. Assign an on-disk ID only when used.
	var id := ids_to_objects.size() + 1
	ids_to_objects.set(id, object)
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
	var context: Graph = ruleset.context
	var scope: Graph.FileScope = ruleset.scope
	var owner: Graph.Record = ruleset.owner
	var path: String = ruleset.path
	if not json.get("$type") is String or not Profile.valid_id(json["$type"]):
		report.fail(path, "Invalid resource type.")
		return -1
	var object_class: StringName = json["$type"]
	var definition: Profile.Definition = context._profile._types.get(object_class)
	if definition == null:
		report.fail(path, "Unknown resource type.")
		return -1
	var index := context._records.size()
	var record := Graph.Record.new()
	record.definition = definition
	record.location = path
	context._records.append(record)
	var count := 3 if owner == null else 1
	if json.has("$id"):
		var id: Variant = json["$id"]
		if not Document.integer(id) or id <= 0 or scope.ids_to_objects.has(int(id)):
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
	var link := Graph.Link.new()
	link.index = index
	link.field = ruleset.field
	link.path = path
	owner.edges.append(link)
	return link


func _make_reference(name: Variant) -> Dictionary:
	return {"$ref": name}


# Any-JSON's deferred reference pass runs after validation and allocation.
func resolve_references(context: Graph, record: Graph.Record) -> void:
	for property in record.fields:
		var field := record.definition.fields[property]
		var value: Variant = _resolve_reference(record.fields[property], field, context)
		record.instance.set(property, value)


func _resolve_reference(value: Variant, field: Field, context: Graph) -> Variant:
	if value is Graph.Link:
		return context._records[value.index].instance
	if field.kind == TYPE_ARRAY:
		if field.element.kind == TYPE_OBJECT:
			for i in value.size():
				value[i] = _resolve_reference(value[i], field.element, context)
		return Util.type_array(value, field, context._profile)
	if field.kind == TYPE_DICTIONARY:
		if field.element.kind == TYPE_OBJECT:
			for key: Variant in value:
				value[key] = _resolve_reference(value[key], field.element, context)
		return Util.type_dictionary(value, field, context._profile)
	return value


static func _approved(check: Callable, value: Variant) -> bool:
	if value is Dictionary or value is Array:
		value = value.duplicate(true)
	var accepted: Variant = check.call(value)
	return typeof(accepted) == TYPE_BOOL and accepted
