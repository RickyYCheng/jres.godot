@tool
extends RefCounted

const Document := preload("document.gd")
const Report := preload("../report.gd")
const _SIZE := {
	TYPE_VECTOR2: 2, TYPE_VECTOR2I: 2, TYPE_VECTOR3: 3, TYPE_VECTOR3I: 3,
	TYPE_VECTOR4: 4, TYPE_VECTOR4I: 4, TYPE_COLOR: 4, TYPE_RECT2: 4, TYPE_RECT2I: 4,
	TYPE_PLANE: 4, TYPE_QUATERNION: 4, TYPE_TRANSFORM2D: 6, TYPE_AABB: 6,
	TYPE_BASIS: 9, TYPE_TRANSFORM3D: 12, TYPE_PROJECTION: 16,
}
const _STRIDE := {
	TYPE_PACKED_BYTE_ARRAY: 1, TYPE_PACKED_INT32_ARRAY: 1, TYPE_PACKED_INT64_ARRAY: 1,
	TYPE_PACKED_FLOAT32_ARRAY: 1, TYPE_PACKED_FLOAT64_ARRAY: 1, TYPE_PACKED_STRING_ARRAY: 1,
	TYPE_PACKED_VECTOR2_ARRAY: 2, TYPE_PACKED_VECTOR3_ARRAY: 3,
	TYPE_PACKED_VECTOR4_ARRAY: 4, TYPE_PACKED_COLOR_ARRAY: 4,
}
const _INT32 := [TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_VECTOR4I, TYPE_RECT2I, TYPE_PACKED_INT32_ARRAY]


static func _write_int(value: int) -> Variant:
	if value < -Document.EXACT_INT or value > Document.EXACT_INT:
		return {"$i64": str(value)}
	return value


static func _read_int(value: Variant) -> Variant:
	if Document.integer(value):
		return int(value)
	if value is Dictionary and value.size() == 1 and value.get("$i64") is String:
		var decimal: String = value["$i64"]
		if decimal.length() <= 20 and decimal.is_valid_int() and str(decimal.to_int()) == decimal:
			return decimal.to_int()
	return null


static func encode(value: Variant, kind: int, report: Report, path: String) -> Variant:
	if typeof(value) != kind:
		report.fail(path, "Value does not match the declared type.")
		return null
	match kind:
		TYPE_BOOL, TYPE_STRING:
			return value
		TYPE_INT:
			return _write_int(value)
		TYPE_FLOAT:
			if is_finite(value):
				return value
		TYPE_STRING_NAME, TYPE_NODE_PATH:
			return str(value)
		_:
			if _SIZE.has(kind) or _STRIDE.has(kind):
				var args: Array = JSON.from_native(value, false)["args"]
				for i in args.size():
					if kind == TYPE_PACKED_INT64_ARRAY:
						args[i] = _write_int(args[i])
					elif args[i] is float and not is_finite(args[i]):
						report.fail(path, "Non-finite component.")
						return null
				return args
	report.fail(path, "Unsupported or non-finite value.")
	return null


static func decode(value: Variant, kind: int, report: Report, path: String) -> Variant:
	match kind:
		TYPE_BOOL, TYPE_STRING:
			if typeof(value) == kind:
				return value
		TYPE_INT:
			var number: Variant = _read_int(value)
			if number != null:
				return number
		TYPE_FLOAT:
			if (value is float or value is int) and is_finite(value):
				return float(value)
		TYPE_STRING_NAME:
			if value is String:
				return StringName(value)
		TYPE_NODE_PATH:
			if value is String:
				return NodePath(value)
		_:
			if value is Array and (_SIZE.has(kind) or _STRIDE.has(kind)):
				return _components(value, kind, report, path)
	report.fail(path, "Expected %s." % type_string(kind))
	return null


static func _components(values: Array, kind: int, report: Report, path: String) -> Variant:
	if (_SIZE.has(kind) and values.size() != _SIZE[kind]) or (_STRIDE.has(kind) and values.size() % _STRIDE[kind] != 0):
		report.fail(path, "Invalid component count.")
		return null
	var args: Array = []
	for i in values.size():
		var item: Variant = values[i]
		var valid: bool
		if kind == TYPE_PACKED_STRING_ARRAY:
			valid = item is String
		elif kind == TYPE_PACKED_INT64_ARRAY:
			item = _read_int(item)
			valid = item != null
		elif kind == TYPE_PACKED_BYTE_ARRAY:
			valid = Document.integer(item) and item >= 0 and item <= 255
		elif kind in _INT32:
			valid = Document.integer(item) and item >= -2147483648 and item <= 2147483647
		else:
			valid = (item is int or item is float) and is_finite(item)
			if valid and kind != TYPE_PACKED_FLOAT64_ARRAY:
				valid = absf(item) <= 3.4028234663852886e38
		if not valid:
			report.fail("%s[%d]" % [path, i], "Invalid component.")
			return null
		args.append(item)
	# Only a fixed math or packed-array type and checked primitive components reach Godot.
	return JSON.to_native({"type": type_string(kind), "args": args}, false)
