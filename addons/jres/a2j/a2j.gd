# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends "graph.gd"

# Private adaptation of Any-JSON 2.0.1 (858ec3f). Each operation owns its state.
const _JResNumbers := preload("numbers.gd")
const _JResTypeHandler := preload("type_handlers/a2j_type_handler.gd")
const _JResArrayTypeHandler := preload("type_handlers/array.gd")
const _JResDictionaryTypeHandler := preload("type_handlers/dictionary.gd")
const _JResVectorTypeHandler := preload("type_handlers/vector.gd")
const _JResPackedArrayTypeHandler := preload("type_handlers/packed_array.gd")
const _JResMiscTypeHandler := preload("type_handlers/misc.gd")
const _JResObjectTypeHandler := preload("type_handlers/object.gd")
const _JResReferenceTypeHandler := preload("type_handlers/reference.gd")

## Primitive types that do not require handlers.
const primitive_types: Array[Variant.Type] = [
	TYPE_NIL,
	TYPE_BOOL,
	TYPE_INT,
	TYPE_FLOAT,
	TYPE_STRING,
]

var _vector_type_handler := _JResVectorTypeHandler.new()
var _packed_array_type_handler := _JResPackedArrayTypeHandler.new()
var _misc_type_handler := _JResMiscTypeHandler.new()
var _object_type_handler := _JResObjectTypeHandler.new()
var _array_type_handler := _JResArrayTypeHandler.new()
var _dictionary_type_handler := _JResDictionaryTypeHandler.new()
## TypeHandlers that can be used.
var type_handlers: Dictionary[String, _JResTypeHandler] = {
	'A2JRef': _JResReferenceTypeHandler.new(),
	'Obj': _object_type_handler, 'Object': _object_type_handler,
	'Array': _array_type_handler,
	'Dictionary': _dictionary_type_handler,
	'Vector': _vector_type_handler, 'VectorI': _vector_type_handler, 'Vector2': _vector_type_handler, 'Vector2i': _vector_type_handler,
	'Vector3': _vector_type_handler, 'Vector3i': _vector_type_handler,
	'Vector4': _vector_type_handler, 'Vector4i': _vector_type_handler,
	'PackedByteArray': _packed_array_type_handler,
	'PackedInt32Array': _packed_array_type_handler, 'PackedInt64Array': _packed_array_type_handler,
	'PackedFloat32Array': _packed_array_type_handler, 'PackedFloat64Array': _packed_array_type_handler,
	'PackedVector2Array': _packed_array_type_handler, 'PackedVector3Array': _packed_array_type_handler, 'PackedVector4Array': _packed_array_type_handler,
	'PackedColorArray': _packed_array_type_handler,
	'PackedStringArray': _packed_array_type_handler,
	'StringName': _misc_type_handler,
	'NodePath': _misc_type_handler,
	'Color': _misc_type_handler,
	'Plane': _misc_type_handler,
	'Quaternion': _misc_type_handler,
	'Rect2': _misc_type_handler, 'Rect2i': _misc_type_handler,
	'AABB': _misc_type_handler,
	'Basis': _misc_type_handler,
	'Transform2D': _misc_type_handler, 'Transform3D': _misc_type_handler,
	'Projection': _misc_type_handler,
}

var _process_next_pass_functions: Array[Callable] = []


func _init(document: _JResDocument, mode: int = ResourceLoader.CACHE_MODE_REUSE) -> void:
	super(document, mode)
	for handler in type_handlers.values():
		handler.report = _report
		_process_data.merge(handler.init_data.duplicate(true))


func to_json(value: Resource, link_files: bool) -> Dictionary:
	if value == null or not _profile.is_valid():
		_report.fail("$", "Invalid resource or allowlist.")
		return {}
	if link_files:
		_file_links = _JResFileLinks.WRITE
	var result: Variant = _to_json(value, null, "$", 0)
	if _report.error != OK or not result is Dictionary:
		return {}
	var data := {"$version": _JResDocument.FORMAT, "$schema": _profile.version}
	data.merge(result)
	# Validate the final document once local IDs have been assigned.
	_document = _JResDocument.new(_profile, _report)
	if not _document.plain(data) or not check(data, _profile._definition(value)):
		return {}
	return data


func _to_json(value: Variant, field: _JResField, path: String, depth: int) -> Variant:
	if not _document.tick(depth, path):
		return null
	var kind := typeof(value)
	var expected := field.kind if field != null else TYPE_OBJECT
	# Empty native resource slots can have TYPE_OBJECT even when equal to null.
	if value == null and expected in [TYPE_NIL, TYPE_OBJECT]:
		return null
	if expected == TYPE_NIL:
		if kind == TYPE_INT:
			return {"$i64": str(value)}
		if kind not in primitive_types and kind not in [TYPE_ARRAY, TYPE_DICTIONARY]:
			_report.fail(path, "Unsupported untyped value.")
			return null
	elif kind != expected:
		_report.fail(path, "Value does not match the declared type.")
		return null
	if kind in primitive_types:
		return _JResNumbers.write_int(value) if kind == TYPE_INT else value
	var type := type_string(kind)
	var handler: _JResTypeHandler = type_handlers.get(type)
	if handler == null:
		_report.fail(path, "Unsupported field type.")
		return null
	if kind >= TYPE_PACKED_BYTE_ARRAY and value.size() > _document.items_left:
		_report.fail(path, "Packed array exceeds the item limit.")
		return null
	handler.location = path
	var ruleset := {"context": self, "field": field, "path": path, "depth": depth,
			"automatic_resource_references": _file_links == _JResFileLinks.WRITE, "property_reference_values": _profile._objects}
	var result: Variant = handler.to_json(value, ruleset)
	if _report.error != OK or kind in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
		return result
	# Typed fields already carry their type, so only AJSON's payload goes on disk.
	return result.v


func from_json(data: Dictionary, expected: _JResProfile._JResDefinition, file: String) -> Resource:
	if not check(data, expected, file):
		return null
	# No Resource is constructed before the complete graph passes validation.
	for index in _order:
		var record := _records[index]
		if record.instance != null:
			continue
		record.instance = record.refresh if record.refresh != null else record.definition.create()
		if record.instance == null:
			_report.fail(record.location, "Cannot instantiate the registered type.")
			_process_next_pass_functions.clear()
			return null
		_process_next_pass_functions.append(_object_type_handler.resolve_references.bind(record))
	return _call_next_pass_functions()


func _from_json(value: Variant, field: _JResField, scope: _JResFileScope,
		owner: _JResRecord, path: String, depth: int) -> Variant:
	if depth > _profile.max_depth:
		_report.fail(path, "Nesting limit exceeded.")
		return null
	var kind := field.kind if field != null else TYPE_OBJECT
	if kind == TYPE_NIL:
		kind = typeof(value)
		if kind == TYPE_DICTIONARY and value.has("$i64"):
			kind = TYPE_INT
	if kind in primitive_types:
		return _JResNumbers.primitive(value, kind, _report, path)
	var type := type_string(kind)
	if kind == TYPE_OBJECT:
		if value == null and field != null:
			return null
		if not value is Dictionary:
			_report.fail(path, "Expected a resource or reference.")
			return null
		type = "A2JRef" if field != null and value.has("$ref") else "Obj"
	elif kind not in [TYPE_ARRAY, TYPE_DICTIONARY]:
		if not _JResNumbers.valid_parts(value, kind, _report, path):
			return null
		if kind >= TYPE_PACKED_BYTE_ARRAY and value is String:
			_document.items_left -= _JResNumbers.packed_count(value, kind)
			if _document.items_left < 0:
				_report.fail(path, "Packed array exceeds the item limit.")
				return null
		# The declared property supplies the AJSON tag, never the input document.
		var tag := type
		if kind in [TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_VECTOR4I]:
			tag = "VectorI"
		value = {".t": tag, "v": value}
	var handler: _JResTypeHandler = type_handlers.get(type)
	if handler == null:
		_report.fail(path, "Unsupported field type.")
		return null
	handler.location = path
	var ruleset := {"context": self, "field": field, "path": path, "depth": depth,
			"scope": scope, "owner": owner, "property_reference_values": _profile._objects}
	return handler.from_json(value, ruleset)


func _call_next_pass_functions() -> Resource:
	# Finish all typed containers before invoking any setter, including on cached resources.
	for callable: Callable in _process_next_pass_functions:
		callable.call(self)
		if _report.error != OK:
			_process_next_pass_functions.clear()
			return null
	_process_next_pass_functions.clear()
	# Populate children first. Back-edges already have an instance to point to.
	for index in _order:
		var record := _records[index]
		for property in record.fields:
			record.instance.set(property, record.fields[property])
	for index in _order:
		var record := _records[index]
		if index != 0 and record.refresh == null and not record.file.is_empty() and not _cache(record):
			return null
	return _records[0].instance
