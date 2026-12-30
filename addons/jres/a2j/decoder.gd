@tool
extends RefCounted

const Document := preload("document.gd")
const Field := preload("field.gd")
const Profile := preload("../profile.gd")
const Report := preload("../report.gd")
const Scalars := preload("scalars.gd")
const Storage := preload("../storage.gd")

# Indices keep even malformed cyclic inputs from creating reference-counted cycles.
class Link:
	var index := -1
	var id: int
	var field: Field
	var path: String


class FileScope:
	var ids: Dictionary[int, int] = {}
	var pending: Array[Link] = []


class Record:
	var definition: Profile.Definition
	var fields: Dictionary = {}
	var edges: Array[Link] = []
	var location: String
	var state := 0
	var file: String
	var instance: Resource
	var refresh: Resource


var _document: Document
var _profile: Profile
var _report: Report
var _mode: int
var _records: Array[Record] = []
var _files: Dictionary[String, int] = {}
var _order: Array[int] = []


func _init(document: Document, mode: int = ResourceLoader.CACHE_MODE_REUSE) -> void:
	_document = document
	_profile = document.profile
	_report = document.report
	_mode = mode


func check(data: Variant, expected: Profile.Definition, file: String = "") -> bool:
	if not _profile.is_valid() or not data is Dictionary or not data.get("$type") is String:
		return _report.fail("$", "Invalid document or allowlist.")
	if expected == null or expected.id != data["$type"]:
		return _report.fail("$", "Unexpected root type.")
	if not file.is_empty():
		_files[file] = 0
	if _root(data, "$", 0) < 0:
		return false
	_records[0].file = file
	return _visit(0, 0)


func _root(data: Dictionary, path: String, depth: int) -> int:
	var upgraded := _document.upgrade(data)
	if _report.error != OK:
		return -1
	var scope := FileScope.new()
	var index := _record(upgraded, scope, path, depth, true)
	if index < 0:
		return -1
	for link in scope.pending:
		if not scope.ids.has(link.id):
			_report.fail(link.path, "Unknown local reference.")
			return -1
		link.index = scope.ids[link.id]
	return index


func _record(data: Dictionary, scope: FileScope, path: String, depth: int, root: bool) -> int:
	if (depth > _profile.max_depth or not data.get("$type") is String
			or not Profile.valid_id(data["$type"]) or not _profile._types.has(data["$type"])):
		_report.fail(path, "Unknown resource type or nesting limit exceeded.")
		return -1
	var record := Record.new()
	record.definition = _profile._types[data["$type"]]
	record.location = path
	var index := _records.size()
	_records.append(record)
	var count := 3 if root else 1
	if not root and data.has("$id"):
		var id: Variant = data["$id"]
		if not Document.integer(id) or id <= 0 or scope.ids.has(int(id)):
			_report.fail(path, "Invalid or duplicate local ID.")
			return -1
		scope.ids[int(id)] = index
		count += 1
	if data.size() != count + record.definition.fields.size():
		_report.fail(path, "Unexpected or missing fields.")
		return -1
	for name in record.definition.fields:
		var field := record.definition.fields[name]
		var location := path + "." + name
		if not data.has(name):
			_report.fail(location, "Missing required field.")
			return -1
		var value: Variant = _value(data[name], field, scope, record, location, depth + 1)
		if _report.error != OK:
			return -1
		if not field.validator.is_null() and not _approved(field.validator, data[name]):
			_report.fail(location, "Field validation failed.")
			return -1
		record.fields[name] = value
	if not record.definition.validator.is_null() and not _approved(record.definition.validator, data):
		_report.fail(path, "Record validation failed.")
		return -1
	return index


static func _approved(check: Callable, value: Variant) -> bool:
	if value is Dictionary or value is Array:
		value = value.duplicate(true)
	var accepted: Variant = check.call(value)
	return typeof(accepted) == TYPE_BOOL and accepted


func _link(data: Dictionary, field: Field, scope: FileScope, owner: Record, path: String, depth: int) -> Link:
	var link := Link.new()
	link.field = field
	link.path = path
	owner.edges.append(link)
	if not data.has("$ref"):
		link.index = _record(data, scope, path, depth, false)
		return link
	var id: Variant = data["$ref"]
	if data.size() != 1:
		_report.fail(path, "Unexpected reference fields.")
	elif Document.integer(id) and id > 0:
		link.id = int(id)
		scope.pending.append(link)
	elif id is String and Profile.valid_id(id):
		link.index = _external(id, path, depth)
	else:
		_report.fail(path, "Invalid reference ID.")
	return link


func _bound(value: Resource, path: String) -> int:
	var definition := _profile._definition(value)
	if definition == null:
		_report.fail(path, "Referenced type not allowed.")
		return -1
	var record := Record.new()
	record.definition = definition
	record.location = path
	record.instance = value
	_records.append(record)
	return _records.size() - 1


func _external(id: StringName, path: String, depth: int) -> int:
	if _profile._objects.has(id):
		return _bound(_profile._objects[id], path)
	if not _profile._links.has(id):
		_report.fail(path, "Unregistered reference ID.")
		return -1
	var file := _profile._links[id]
	if _files.has(file):
		return _files[file]
	if _mode not in [ResourceLoader.CACHE_MODE_IGNORE_DEEP, ResourceLoader.CACHE_MODE_REPLACE_DEEP]:
		var cached := ResourceLoader.get_cached_ref(file)
		if cached != null:
			_files[file] = _bound(cached, path)
			return _files[file]
	# Parse only a registered project file. Never dispatch a document string to load().
	var text := Storage.read(file, _document.bytes_left, _report)
	if _report.error != OK:
		return -1
	var data: Variant = _document.parse(text)
	if not data is Dictionary:
		_report.fail(path, "Invalid linked document.")
		return -1
	_files[file] = _records.size()
	var index := _root(data, path, depth)
	if index >= 0:
		_records[index].file = file
	return index


func _visit(index: int, depth: int) -> bool:
	var record := _records[index]
	if depth > _profile.max_depth or record.state == 1:
		return _report.fail(record.location, "Cyclic or too deeply nested reference.")
	if record.state == 2:
		return true
	if not record.file.is_empty() and (_mode == ResourceLoader.CACHE_MODE_REPLACE_DEEP
			or (index == 0 and _mode == ResourceLoader.CACHE_MODE_REPLACE)):
		record.refresh = ResourceLoader.get_cached_ref(record.file)
		if record.refresh != null and not record.definition.matches(record.refresh):
			return _report.fail(record.location, "Incompatible cached type.")
	record.state = 1
	for edge in record.edges:
		if edge.index < 0 or not _records[edge.index].definition.accepts(edge.field.target):
			return _report.fail(edge.path, "Reference has the wrong resource type.")
		if not _visit(edge.index, depth + 1):
			return false
	record.state = 2
	_order.append(index)
	return true


func _value(data: Variant, field: Field, scope: FileScope, owner: Record, path: String, depth: int) -> Variant:
	if depth > _profile.max_depth:
		_report.fail(path, "Nesting limit exceeded.")
		return null
	var kind := field.kind
	if kind == TYPE_NIL:
		if data == null:
			return null
		kind = typeof(data)
		if kind == TYPE_DICTIONARY and data.has("$i64"):
			return Scalars.decode(data, TYPE_INT, _report, path)
	if kind == TYPE_OBJECT:
		if data == null:
			return null
		if not data is Dictionary:
			_report.fail(path, "Expected a resource or reference.")
			return null
		return _link(data, field, scope, owner, path, depth)
	if kind == TYPE_ARRAY:
		if not data is Array:
			_report.fail(path, "Expected an array.")
			return null
		var member: Field = field.element if field.kind == TYPE_ARRAY else field
		if not _known(member, path):
			return null
		var result := []
		for i in data.size():
			result.append(_value(data[i], member, scope, owner, "%s[%d]" % [path, i], depth + 1))
			if _report.error != OK:
				return null
		return result
	if kind == TYPE_DICTIONARY:
		if not data is Dictionary:
			_report.fail(path, "Expected a dictionary.")
			return null
		var member: Field = field.element if field.kind == TYPE_DICTIONARY else field
		if not _known(member, path):
			return null
		var key_kind: int = field.key.kind if field.kind == TYPE_DICTIONARY else TYPE_NIL
		var result := {}
		for source_key: String in data:
			var key := source_key
			if key.begins_with("$$"):
				key = key.substr(1)
			elif key.begins_with("$"):
				_report.fail(path, "Reserved dictionary key.")
				return null
			var converted: Variant = key
			if key_kind == TYPE_INT:
				if key.length() > 20 or not key.is_valid_int() or str(key.to_int()) != key:
					_report.fail(path, "Invalid integer key.")
					return null
				converted = key.to_int()
			elif key_kind == TYPE_STRING_NAME:
				converted = StringName(key)
			result[converted] = _value(data[source_key], member, scope, owner, "%s[%d]" % [path, result.size()], depth + 1)
			if _report.error != OK:
				return null
		return result
	return Scalars.decode(data, kind, _report, path)


func _known(field: Field, path: String) -> bool:
	if field.kind == TYPE_OBJECT and not ClassDB.class_exists(field.target) and _profile._script_for(field.target) == null:
		return _report.fail(path, "Unregistered container member type.")
	return true


## No user Resource constructor or setter runs until every document has passed check().
func build() -> Resource:
	if _report.error != OK or _order.is_empty():
		return null
	for index in _order:
		var record := _records[index]
		if record.instance != null:
			continue
		# Never copy all storage properties over a cached object. A refresh only owns
		# the declared fields and must call each of their setters once.
		var instance := record.refresh if record.refresh != null else record.definition.create()
		if instance == null:
			_report.fail(record.location, "Cannot instantiate the registered type.")
			return null
		for name in record.fields:
			instance.set(name, _materialize(record.fields[name], record.definition.fields[name]))
		record.instance = instance
		if index != 0 and record.refresh == null and not record.file.is_empty() and not _cache(record):
			return null
	return _records[0].instance


func _cache(record: Record) -> bool:
	if _mode == ResourceLoader.CACHE_MODE_IGNORE_DEEP:
		record.instance.set_path_cache(record.file)
		return true
	var existing := ResourceLoader.get_cached_ref(record.file)
	if existing == null:
		record.instance.resource_path = record.file
		return true
	if not record.definition.matches(existing):
		return _report.fail(record.location, "Incompatible cached type.")
	record.instance = existing
	return true


func _materialize(value: Variant, field: Field) -> Variant:
	if value is Link:
		return _records[value.index].instance
	if field.kind not in [TYPE_ARRAY, TYPE_DICTIONARY]:
		return value
	var member: Field = field.element
	var base: StringName
	var source: Script
	if member.kind == TYPE_OBJECT:
		source = _profile._script_for(member.target)
		base = source.get_instance_base_type() if source != null else member.target
	if field.kind == TYPE_ARRAY:
		if member.kind == TYPE_NIL:
			return value
		var result := Array([], member.kind, base, source)
		for item: Variant in value:
			result.append(_materialize(item, member))
		return result
	if member.kind == TYPE_NIL and field.key.kind == TYPE_NIL:
		return value
	var mapped := Dictionary({}, field.key.kind, &"", null, member.kind, base, source)
	for key: Variant in value:
		mapped[key] = _materialize(value[key], member)
	return mapped
