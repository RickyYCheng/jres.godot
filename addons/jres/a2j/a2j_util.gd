# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

## Returns true if the array consists of only numbers (int or float).
static func is_number_array(array: Array) -> bool:
	return array.all(func(item: Variant) -> bool:
		return item is int or item is float
	)


## Returns true if the array consists of only strings.
static func is_string_array(array: Array) -> bool:
	return array.all(func(item: Variant) -> bool:
		return item is String
	)


# Match Godot's text loader. The destination container already knows its exact
# type, including abstract scripts that never need to be instantiated.
static func type_dictionary(dict: Dictionary, target: Variant) -> Dictionary:
	if not target is Dictionary or dict.is_same_typed(target):
		return dict
	return Dictionary(dict,
		target.get_typed_key_builtin(), target.get_typed_key_class_name(), target.get_typed_key_script(),
		target.get_typed_value_builtin(), target.get_typed_value_class_name(), target.get_typed_value_script(),
	)


static func type_array(array: Array, target: Variant) -> Array:
	if not target is Array or array.is_same_typed(target):
		return array
	return Array(array, target.get_typed_builtin(), target.get_typed_class_name(), target.get_typed_script())
