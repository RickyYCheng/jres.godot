@tool
extends RefCounted

const Field := preload("a2j/field.gd")

## A profile is built by the application, never by the input document.
## Only these native classes have an audited data-only representation.
const _BUILTINS := {
	&"Gradient": ["colors", "offsets", "interpolation_mode", "interpolation_color_space"],
	&"CircleShape2D": ["radius"],
	&"RectangleShape2D": ["size"],
	&"BoxShape3D": ["size"],
	&"SphereShape3D": ["radius"],
}

const MAX_DEPTH := 64
const MAX_BYTES := 16777216
const MAX_ITEMS := 500000

var max_depth: int = 32
var max_bytes: int = 4194304
var max_items: int = 100000
var version: int = 1

var _types: Dictionary[StringName, Definition] = {}
var _objects: Dictionary[StringName, Resource] = {}
var _links: Dictionary[StringName, String] = {}
var _migrations: Dictionary[int, Callable] = {}
var _valid := true


class Definition:
	var id: StringName
	var source: Script
	var base: StringName
	var fields: Dictionary[String, Field] = {}
	var validator: Callable

	func matches(value: Resource) -> bool:
		if source != null:
			return value.get_script() == source
		return value.get_script() == null and value.get_class() == base

	func accepts(target: StringName) -> bool:
		if ClassDB.is_parent_class(base, target):
			return true
		var current := source
		while current != null:
			if current.get_global_name() == target:
				return true
			current = current.get_base_script()
		return false

	func create() -> Resource:
		if source != null:
			return source.new() as Resource
		return ClassDB.instantiate(base) as Resource


static func valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 128:
		return false
	return id.replace(".", "_").replace("-", "_").is_valid_ascii_identifier() and not id.begins_with(".")


func is_valid() -> bool:
	return (_valid and version > 0 and version <= 2147483647
			and max_depth > 0 and max_depth <= MAX_DEPTH
			and max_bytes > 0 and max_bytes <= MAX_BYTES
			and max_items > 0 and max_items <= MAX_ITEMS)


func _reject() -> bool:
	_valid = false
	return false


func allow_type(source: Script, fields: Array, id: StringName = &"") -> bool:
	if source == null or not source is GDScript or source.is_abstract():
		return _reject()
	var base := source.get_instance_base_type()
	if not ClassDB.is_parent_class(base, &"Resource") or ClassDB.is_parent_class(base, &"Script"):
		return _reject()
	if id == &"":
		id = source.get_global_name()
	for item in source.get_script_method_list():
		if item.name == &"_init" and item.args.size() > item.default_args.size():
			return _reject()
	return _register(id, source, base, fields, source.get_script_property_list())


func allow_builtin(type: StringName, fields: Array) -> bool:
	if not _BUILTINS.has(type):
		return _reject()
	for field in fields:
		if field not in _BUILTINS[type]:
			return _reject()
	return _register(type, null, type, fields, ClassDB.class_get_property_list(type))


func _register(id: StringName, source: Script, base: StringName, fields: Array, properties: Array) -> bool:
	if not valid_id(id) or _types.has(id) or fields.is_empty():
		return _reject()
	if source != null and _find_script(source) != null:
		return _reject()
	var definition := Definition.new()
	definition.id = id
	definition.source = source
	definition.base = base
	var selected := {}
	for name in fields:
		if typeof(name) not in [TYPE_STRING, TYPE_STRING_NAME] or not String(name).is_valid_identifier():
			return _reject()
		if name == "script" or selected.has(name):
			return _reject()
		selected[name] = true
	# Match Godot's property order. Neither JSON order nor checkbox order drives setters.
	for prop: Dictionary in properties:
		if not selected.has(prop.name) or not (prop.usage & PROPERTY_USAGE_STORAGE):
			continue
		if source != null and not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var field := Field.new(prop.type, prop.class_name, prop.hint, prop.hint_string)
		if not field.supported() or (prop.usage & PROPERTY_USAGE_READ_ONLY):
			return _reject()
		definition.fields[prop.name] = field
	if definition.fields.size() != selected.size():
		return _reject()
	_types[id] = definition
	return true


## A callback takes a private copy of a record's JSON fields and must return true.
func validate_with(id: StringName, check: Callable) -> bool:
	if not _types.has(id) or not check.is_valid():
		return _reject()
	_types[id].validator = check
	return true


## Optional application rule. The callback receives the JSON value of this field.
func validate_field(id: StringName, field: String, check: Callable) -> bool:
	if not check.is_valid() or not _types.has(id) or not _types[id].fields.has(field):
		return _reject()
	_types[id].fields[field].validator = check
	return true


## The migration must return a JSON document with its data version incremented by one.
func migrate_from(previous: int, migrate: Callable) -> bool:
	if previous < 1 or previous >= version or not migrate.is_valid() or _migrations.has(previous):
		return _reject()
	_migrations[previous] = migrate
	return true


## An external profile may reference only existing objects supplied by trusted code.
func allow_reference(id: StringName, value: Resource) -> bool:
	if not valid_id(id) or _objects.has(id) or _links.has(id) or value == null:
		return _reject()
	if _objects.values().has(value) or _definition(value) == null:
		return _reject()
	_objects[id] = value
	return true


func _find_script(source: Script) -> Definition:
	for item in _types.values():
		if item.source == source:
			return item
	return null


func _definition(value: Resource) -> Definition:
	for item in _types.values():
		if item.matches(value):
			return item
	return null


func _expected(expected: Variant) -> Definition:
	if expected is Script:
		return _find_script(expected)
	if typeof(expected) in [TYPE_STRING, TYPE_STRING_NAME]:
		return _types.get(expected)
	return null


func _script_for(target: StringName) -> Script:
	for item in _types.values():
		if item.source != null and item.source.get_global_name() == target:
			return item.source
	return null
