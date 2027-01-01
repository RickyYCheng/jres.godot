# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

## Handles serialization for various packed array types.
## [br][br][b]Types:[/b]
## [br]- PackedByteArray
## [br]- PackedInt32Array
## [br]- PackedInt64Array
## [br]- PackedFloat32Array
## [br]- PackedFloat64Array
## [br]- PackedColorArray
@tool
extends "a2j_type_handler.gd"

const ARRAY_TYPES := ['PackedStringArray', 'PackedColorArray', 'PackedFloat32Array', 'PackedFloat64Array']


func _init() -> void:
	error_strings = [
		'Cannot convert invalid packed array to JSON.',
		'Cannot construct packed array from invalid JSON representation.',
	]


func to_json(value: Variant, _ruleset: Dictionary) -> Dictionary[String, Variant]:
	var result: Dictionary[String, Variant] = {
		'.t': type_string(typeof(value)),
		'v': null,
	}

	if value is PackedByteArray:
		result.v = value.hex_encode()

	elif value is PackedInt32Array or value is PackedInt64Array \
	or value is PackedVector2Array or value is PackedVector3Array \
	or value is PackedVector4Array:
		result.v = value.to_byte_array().hex_encode()

	# Preserve HDR components and float precision instead of reducing to HTML colors.
	elif value is PackedColorArray:
		var components: Array[float] = []
		for color: Color in value:
			components.append_array([color.r, color.g, color.b, color.a])
		result.v = components

	elif value is PackedStringArray or value is PackedFloat32Array or value is PackedFloat64Array:
		result.v = Array(value)

	# Throw error if not an expected type.
	else:
		report_error(0)
		return {}

	return result


func from_json(json: Variant, _ruleset: Dictionary) -> Variant:
	var type: Variant = json.get('.t')
	if type is not String:
		report_error(1)
		return null
	var value: Variant = json.get('v')
	if (type in ARRAY_TYPES && value is not Array) or (value is not String && type not in ARRAY_TYPES):
		report_error(1)
		return null

	if type == 'PackedByteArray': return value.hex_decode()
	elif type == 'PackedInt32Array': return value.hex_decode().to_int32_array()
	elif type == 'PackedInt64Array': return value.hex_decode().to_int64_array()
	elif type == 'PackedFloat32Array': return PackedFloat32Array(value)
	elif type == 'PackedFloat64Array': return PackedFloat64Array(value)
	elif type == 'PackedVector2Array': return _finite_vectors(value.hex_decode().to_vector2_array())
	elif type == 'PackedVector3Array': return _finite_vectors(value.hex_decode().to_vector3_array())
	elif type == 'PackedVector4Array': return _finite_vectors(value.hex_decode().to_vector4_array())

	elif type == 'PackedColorArray':
		value = value as Array
		var colors := PackedColorArray()
		for i in range(0, value.size(), 4):
			colors.append(Color(value[i], value[i + 1], value[i + 2], value[i + 3]))
		return colors

	elif type == 'PackedStringArray':
		value = value as Array
		if not _JResUtil.is_string_array(value):
			report_error(1)
			return null
		return PackedStringArray(value)

	# Throw error if no conditions match.
	else:
		report_error(1)
		return null


func _finite_vectors(values: Variant) -> Variant:
	# Hex payloads can represent non-finite components that plain JSON cannot.
	for i in values.size():
		if not values[i].is_finite():
			report.fail("%s[%d]" % [location, i], "Invalid vector component.")
			return null
	return values
