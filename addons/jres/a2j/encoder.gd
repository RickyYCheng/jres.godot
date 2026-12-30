@tool
extends RefCounted

const Document := preload("document.gd")
const Field := preload("field.gd")
const Profile := preload("../profile.gd")
const Report := preload("../report.gd")
const Scalars := preload("scalars.gd")

var _profile: Profile
var _report: Report
var _budget: Document
var _seen: Dictionary[Resource, Dictionary] = {}
var _active: Dictionary[Resource, bool] = {}
var _next_id := 1


func encode(resource: Resource, profile: Profile, report: Report) -> Dictionary:
	_profile = profile
	_report = report
	_budget = Document.new(profile, report)
	if resource == null or not profile.is_valid():
		report.fail("$", "Invalid resource or allowlist.")
		return {}
	var root := _object(resource, null, "$", 0)
	if report.error != OK:
		return {}
	var data := {"$version": Document.FORMAT, "$schema": profile.version}
	data.merge(root)
	return data


func _object(value: Resource, field: Field, path: String, depth: int) -> Dictionary:
	var definition := _profile._definition(value)
	if definition == null or (field != null and not definition.accepts(field.target)):
		_report.fail(path, "Resource type not allowed here.")
		return {}
	if _active.has(value):
		_report.fail(path, "Cyclic resource reference.")
		return {}
	if field != null:
		var id: Variant = _profile._objects.find_key(value)
		if id != null:
			return {"$ref": String(id)}
		if not value.resource_path.is_empty() and not value.resource_path.contains("::"):
			id = _profile._links.find_key(value.resource_path)
			if id == null:
				_report.fail(path, "Unregistered external reference.")
				return {}
			return {"$ref": String(id)}
	if _seen.has(value):
		var original := _seen[value]
		if not original.has("$id"):
			original["$id"] = _next_id
			_next_id += 1
		return {"$ref": original["$id"]}

	var result := {"$type": String(definition.id)}
	_seen[value] = result
	_active[value] = true
	for name in definition.fields:
		var item := definition.fields[name]
		var property: Variant = value.get(name)
		var location := path + "." + name
		result[name] = _value(property, item, location, depth + 1)
		if _report.error != OK:
			return {}
		if not item.in_range(property):
			_report.fail(location, "Value outside allowed range.")
			return {}
	_active.erase(value)
	return result


func _value(value: Variant, field: Field, path: String, depth: int) -> Variant:
	if not _budget.tick(depth, path):
		return null
	var kind := field.kind
	if kind == TYPE_NIL:
		# Variant slots accept plain data only. Tag integers to preserve dynamic types.
		if value == null:
			return null
		kind = typeof(value)
		if kind == TYPE_INT:
			return {"$i64": str(value)}
		if kind not in [TYPE_STRING, TYPE_FLOAT, TYPE_BOOL, TYPE_ARRAY, TYPE_DICTIONARY]:
			_report.fail(path, "Unsupported untyped value.")
			return null
	if kind == TYPE_OBJECT:
		if value == null:
			return null
		if not value is Resource:
			_report.fail(path, "Expected a registered resource.")
			return null
		return _object(value, field, path, depth)
	if typeof(value) != kind:
		_report.fail(path, "Value does not match the declared type.")
		return null
	if kind == TYPE_ARRAY:
		var member: Field = field.element if field.kind == TYPE_ARRAY else field
		if member.kind == TYPE_NIL and value.is_typed():
			_report.fail(path, "Declare the array member type.")
			return null
		var list := []
		for i in value.size():
			list.append(_value(value[i], member, "%s[%d]" % [path, i], depth + 1))
			if _report.error != OK:
				return null
		return list
	if kind == TYPE_DICTIONARY:
		var member: Field = field.element if field.kind == TYPE_DICTIONARY else field
		var key_kind: int = field.key.kind if field.kind == TYPE_DICTIONARY else TYPE_NIL
		var result := {}
		if key_kind == TYPE_NIL and member.kind == TYPE_NIL and value.is_typed():
			_report.fail(path, "Declare the dictionary member types.")
			return null
		for key: Variant in value:
			if typeof(key) != (TYPE_STRING if key_kind == TYPE_NIL else key_kind) or str(key).begins_with("$"):
				_report.fail(path, "Invalid or reserved dictionary key.")
				return null
			result[str(key)] = _value(value[key], member, "%s[%d]" % [path, result.size()], depth + 1)
			if _report.error != OK:
				return null
		result.sort()
		return result
	if kind >= TYPE_PACKED_BYTE_ARRAY and value.size() > _budget.items_left:
		_report.fail(path, "Packed array exceeds the item limit.")
		return null
	return Scalars.encode(value, kind, _report, path)
