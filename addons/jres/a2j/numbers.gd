# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

const _JResDocument := preload("document.gd")
const _JResReport := preload("../report.gd")
const _SIZE := {
	TYPE_VECTOR2: 2, TYPE_VECTOR2I: 2, TYPE_VECTOR3: 3, TYPE_VECTOR3I: 3,
	TYPE_VECTOR4: 4, TYPE_VECTOR4I: 4, TYPE_COLOR: 4, TYPE_RECT2: 4, TYPE_RECT2I: 4,
	TYPE_PLANE: 4, TYPE_QUATERNION: 4, TYPE_TRANSFORM2D: 6, TYPE_AABB: 6,
	TYPE_BASIS: 9, TYPE_TRANSFORM3D: 12, TYPE_PROJECTION: 16,
}
# Byte widths in Godot Standard. Validate before invoking packed array conversions.
const _BYTES := {
	TYPE_PACKED_BYTE_ARRAY: 1, TYPE_PACKED_INT32_ARRAY: 4, TYPE_PACKED_INT64_ARRAY: 8,
	TYPE_PACKED_VECTOR2_ARRAY: 8, TYPE_PACKED_VECTOR3_ARRAY: 12, TYPE_PACKED_VECTOR4_ARRAY: 16,
}
const _INT32 := [TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_VECTOR4I, TYPE_RECT2I]


static func write_int(value: int) -> Variant:
	if value < -_JResDocument.EXACT_INT or value > _JResDocument.EXACT_INT:
		return {"$i64": str(value)}
	return value


static func read_int(value: Variant) -> Variant:
	if _JResDocument.integer(value):
		return int(value)
	if value is Dictionary and value.size() == 1 and value.get("$i64") is String:
		var decimal: String = value["$i64"]
		if _JResDocument.decimal_integer(decimal):
			return decimal.to_int()
	return null


static func primitive(value: Variant, kind: int, report: _JResReport, path: String) -> Variant:
	match kind:
		TYPE_NIL:
			if value == null:
				return null
		TYPE_BOOL, TYPE_STRING:
			if typeof(value) == kind:
				return value
		TYPE_INT:
			var number: Variant = read_int(value)
			if number != null:
				return number
		TYPE_FLOAT:
			if (value is float or value is int) and is_finite(value):
				return float(value)
	report.fail(path, "Expected %s." % type_string(kind))
	return null


static func valid_parts(value: Variant, kind: int, report: _JResReport, path: String) -> bool:
	if kind in [TYPE_STRING_NAME, TYPE_NODE_PATH]:
		return value is String or report.fail(path, "Expected a string.")
	if _BYTES.has(kind):
		if not value is String or value.length() % (2 * _BYTES[kind]) != 0:
			return report.fail(path, "Invalid packed array byte count.")
		# is_valid_hex_number also accepts a leading sign.
		if not value.is_empty() and (value[0] in ["-", "+"] or not value.is_valid_hex_number(false)):
			return report.fail(path, "Invalid packed array data.")
		return true
	if not value is Array or (_SIZE.has(kind) and value.size() != _SIZE[kind]):
		return report.fail(path, "Invalid component count.")
	if kind == TYPE_PACKED_STRING_ARRAY:
		return true
	if kind == TYPE_PACKED_COLOR_ARRAY and value.size() % 4 != 0:
		return report.fail(path, "Invalid color component count.")
	for i in value.size():
		var item: Variant = value[i]
		var valid: bool
		if kind in _INT32:
			valid = _JResDocument.integer(item) and item >= -2147483648 and item <= 2147483647
		else:
			valid = (item is int or item is float) and is_finite(item)
			if valid and kind != TYPE_PACKED_FLOAT64_ARRAY:
				valid = absf(item) <= 3.4028234663852886e38
		if not valid:
			return report.fail("%s[%d]" % [path, i], "Invalid component.")
	return true


static func packed_count(value: String, kind: int) -> int:
	@warning_ignore("integer_division")
	return value.length() / (2 * int(_BYTES[kind]))
