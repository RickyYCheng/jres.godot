@tool
extends RefCounted

const Field := preload("field.gd")
const Profile := preload("../profile.gd")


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


# The field descriptor already contains the trusted, decoded property hint.
static func type_dictionary(dict: Dictionary, field: Field, profile: Profile) -> Dictionary:
	if field.key.kind == TYPE_NIL and field.element.kind == TYPE_NIL:
		return dict
	var key_details := type_details(field.key, profile)
	var value_details := type_details(field.element, profile)
	return Dictionary(dict,
		key_details[0], key_details[1], key_details[2],
		value_details[0], value_details[1], value_details[2],
	)


static func type_array(array: Array, field: Field, profile: Profile) -> Array:
	if field.element.kind == TYPE_NIL:
		return array
	var details := type_details(field.element, profile)
	return Array(array, details[0], details[1], details[2])


static func type_details(field: Field, profile: Profile) -> Array:
	var base := &""
	var script: Script
	if field.kind == TYPE_OBJECT:
		script = profile._script_for(field.target)
		base = script.get_instance_base_type() if script != null else field.target
	return [field.kind, base, script]
