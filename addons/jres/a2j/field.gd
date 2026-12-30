@tool
extends RefCounted

## Read type information from trusted class metadata, never from serialized code.
var kind: int
var target: StringName
var key: RefCounted
var element: RefCounted
var _hint: int
var _hint_text: String


func _init(type: int, class_id: StringName = &"", hint: int = PROPERTY_HINT_NONE, text: String = "") -> void:
	kind = type
	target = class_id
	_hint = hint
	_hint_text = text
	if kind == TYPE_OBJECT and target == &"" and hint == PROPERTY_HINT_RESOURCE_TYPE:
		target = text
	if kind == TYPE_ARRAY:
		element = _part(text)
	if kind == TYPE_DICTIONARY:
		key = _part(text.get_slice(";", 0))
		element = _part(text.get_slice(";", 1))


func _part(text: String) -> RefCounted:
	# Godot encodes a container member as "type[/hint]:hint_string".
	if text.is_empty():
		return get_script().new(TYPE_NIL)
	var tag := text.get_slice(":", 0)
	var suffix := text.substr(tag.length() + 1)
	if tag.get_slice("/", 0).is_valid_int():
		return get_script().new(tag.get_slice("/", 0).to_int(), &"", tag.get_slice("/", 1).to_int(), suffix)
	# Non-exported typed storage has simple type names.
	for value_type in TYPE_MAX:
		if type_string(value_type) == text:
			return get_script().new(value_type)
	return get_script().new(TYPE_OBJECT, text)


func supported() -> bool:
	if kind in [TYPE_RID, TYPE_CALLABLE, TYPE_SIGNAL]:
		return false
	if kind == TYPE_OBJECT:
		return target != &"" and not ClassDB.is_parent_class(target, &"Script")
	if kind == TYPE_ARRAY:
		return element.supported()
	if kind == TYPE_DICTIONARY:
		return key.kind in [TYPE_NIL, TYPE_STRING, TYPE_STRING_NAME, TYPE_INT] and element.supported()
	return true


func in_range(value: Variant) -> bool:
	if _hint == PROPERTY_HINT_RANGE and kind in [TYPE_INT, TYPE_FLOAT]:
		var options := _hint_text.split(",")
		if options.size() >= 2:
			if "or_less" not in options and value < options[0].to_float():
				return false
			if "or_greater" not in options and value > options[1].to_float():
				return false
	if _hint == PROPERTY_HINT_ENUM:
		var number := 0
		for option in _hint_text.split(","):
			if option.contains(":"):
				number = option.get_slice(":", 1).to_int()
			if kind == TYPE_INT and number == value:
				return true
			if kind in [TYPE_STRING, TYPE_STRING_NAME] and option.get_slice(":", 0) == value:
				return true
			number += 1
		return false
	return true
