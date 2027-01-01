# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

## Read type information from trusted class metadata, never from serialized code.
var kind: int
var target: StringName
var key: RefCounted
var element: RefCounted
var validator: Callable


static func data_class(type: StringName) -> bool:
	if not ClassDB.class_exists(type) or not ClassDB.is_parent_class(type, &"Resource"):
		return false
	for base: StringName in [&"Script", &"GDExtension", &"PackedScene", &"Shader", &"ShaderInclude"]:
		if ClassDB.is_parent_class(type, base):
			return false
	return true


func _init(type: int, class_id: StringName = &"", hint: int = PROPERTY_HINT_NONE, text: String = "") -> void:
	kind = type
	target = class_id
	if kind == TYPE_OBJECT and target == &"" and hint == PROPERTY_HINT_RESOURCE_TYPE:
		target = text
	if kind == TYPE_OBJECT and "," in String(target):
		target = _resource_base(target)
	if kind == TYPE_ARRAY:
		element = _part(text, hint == PROPERTY_HINT_ARRAY_TYPE)
	if kind == TYPE_DICTIONARY:
		key = _part(text.get_slice(";", 0), hint == PROPERTY_HINT_DICTIONARY_TYPE)
		element = _part(text.get_slice(";", 1), hint == PROPERTY_HINT_DICTIONARY_TYPE)


## Native resource pickers can list several classes and exclusions. Only the
## shared type matters for assignment. Concrete instances still need permission.
static func _resource_base(names: String) -> StringName:
	var base := &""
	for name in names.split(",", false):
		if name.begins_with("-"):
			continue
		if not data_class(name):
			return &""
		if base == &"":
			base = name
		while not ClassDB.is_parent_class(name, base):
			base = ClassDB.get_parent_class(base)
	return base


func _part(text: String, named_type: bool) -> RefCounted:
	# Godot encodes a container member as "type[/hint]:hint_string".
	if text.is_empty() or text == "Variant":
		return get_script().new(TYPE_NIL)
	var tag := text.get_slice(":", 0)
	var suffix := text.substr(tag.length() + 1)
	if tag.get_slice("/", 0).is_valid_int():
		return get_script().new(tag.get_slice("/", 0).to_int(), &"", tag.get_slice("/", 1).to_int(), suffix)
	# Non-exported typed storage has simple type names.
	for value_type in TYPE_MAX:
		if type_string(value_type) == text:
			return get_script().new(value_type)
	# @export_storage describes enums by name (e.g. Key or MyClass.Mode).
	# A class declaration takes precedence and never grants permission to instantiate it.
	if named_type and not ClassDB.class_exists(text):
		for entry in ProjectSettings.get_global_class_list():
			if entry["class"] == text:
				return get_script().new(TYPE_OBJECT, text)
		return get_script().new(TYPE_INT)
	return get_script().new(TYPE_OBJECT, text)


func supported() -> bool:
	if kind in [TYPE_RID, TYPE_CALLABLE, TYPE_SIGNAL]:
		return false
	if kind == TYPE_OBJECT:
		return target != &"" and (not ClassDB.class_exists(target) or data_class(target))
	if kind == TYPE_ARRAY:
		return element.supported()
	if kind == TYPE_DICTIONARY:
		return key.kind in [TYPE_NIL, TYPE_STRING, TYPE_STRING_NAME, TYPE_INT] and element.supported()
	return true
