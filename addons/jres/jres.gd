@tool
@icon("res://addons/jres/icons/jres.svg")
class_name JRes
extends RefCounted

## Direct JSON and FileAccess API. Use the project's types unless a profile is supplied.
const Profile := preload("profile.gd")
const Report := preload("report.gd")
const _Codec := preload("a2j/codec.gd")
const _Settings := preload("settings.gd")
const _Storage := preload("storage.gd")


static func from_native(resource: Resource, profile: Profile = null, report: Report = null) -> Dictionary:
	var output := _begin(report)
	var data := _Codec.encode(resource, _rules(profile), output)
	_finish(output, report)
	return data


static func to_native(data: Dictionary, expected: Variant, profile: Profile = null, report: Report = null) -> Resource:
	var output := _begin(report)
	var result := _Codec.decode(data, expected, _rules(profile), output)
	_finish(output, report)
	return result


static func stringify(resource: Resource, profile: Profile = null, report: Report = null) -> String:
	var output := _begin(report)
	var text := _Codec.stringify(resource, _rules(profile), output)
	_finish(output, report)
	return text


static func parse(text: String, expected: Variant, profile: Profile = null, report: Report = null) -> Resource:
	var output := _begin(report)
	var result := _Codec.decode(text, expected, _rules(profile), output)
	_finish(output, report)
	return result


static func save(resource: Resource, path: String, profile: Profile = null, report: Report = null) -> Error:
	var output := _begin(report)
	var text := _Codec.stringify(resource, _rules(profile), output)
	if output.error == OK:
		_Storage.write(path, text, output)
	_finish(output, report)
	return output.error


static func load(path: String, expected: Variant, profile: Profile = null, report: Report = null) -> Resource:
	var output := _begin(report)
	var rules := _rules(profile)
	var result: Resource
	if not rules.is_valid() or rules._expected(expected) == null:
		output.fail("$", "Invalid allowlist or expected type.")
	else:
		var text := _Storage.read(path, rules.max_bytes, output)
		if output.error == OK:
			result = _Codec.decode(text, expected, rules, output)
	_finish(output, report)
	return result


static func _rules(profile: Profile) -> Profile:
	return profile if profile != null else _Settings.profile()


static func _begin(report: Report) -> Report:
	if report == null:
		return Report.new()
	report.reset()
	return report


static func _finish(output: Report, report: Report) -> void:
	if report == null and output.error != OK:
		push_error(str(output))
