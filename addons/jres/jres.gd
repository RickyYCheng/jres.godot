# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
@icon("res://addons/jres/icons/jres.svg")
class_name JRes
extends RefCounted

## Direct JSON and FileAccess API. Use the project's types unless a profile is supplied.
const Profile := preload("profile.gd")
const Report := preload("report.gd")
const _JResCodec := preload("a2j/codec.gd")
const _JResSettings := preload("settings.gd")
const _JResStorage := preload("storage.gd")


static func from_native(resource: Resource, profile: JRes.Profile = null, report: JRes.Report = null) -> Dictionary:
	var output := _begin(report)
	var data := _JResCodec.encode(resource, _rules(profile), output)
	_finish(output, report)
	return data


static func to_native(data: Dictionary, expected: Variant,
		profile: JRes.Profile = null, report: JRes.Report = null) -> Resource:
	var output := _begin(report)
	var result := _JResCodec.decode(data, expected, _rules(profile), output)
	_finish(output, report)
	return result


static func stringify(resource: Resource, profile: JRes.Profile = null, report: JRes.Report = null) -> String:
	var output := _begin(report)
	var text := _JResCodec.stringify(resource, _rules(profile), output)
	_finish(output, report)
	return text


static func parse(text: String, expected: Variant,
		profile: JRes.Profile = null, report: JRes.Report = null) -> Resource:
	var output := _begin(report)
	var result := _JResCodec.decode(text, expected, _rules(profile), output)
	_finish(output, report)
	return result


static func save(resource: Resource, path: String, profile: JRes.Profile = null, report: JRes.Report = null) -> Error:
	var output := _begin(report)
	var text := _JResCodec.stringify(resource, _rules(profile), output)
	if output.error == OK:
		_JResStorage.write(path, text, output)
	_finish(output, report)
	return output.error


static func load(path: String, expected: Variant,
		profile: JRes.Profile = null, report: JRes.Report = null) -> Resource:
	var output := _begin(report)
	var rules := _rules(profile)
	var result: Resource
	if not rules.is_valid() or rules._expected(expected) == null:
		output.fail("$", "Invalid allowlist or expected type.")
	else:
		var text := _JResStorage.read(path, rules.max_bytes, output)
		if output.error == OK:
			result = _JResCodec.decode(text, expected, rules, output)
	_finish(output, report)
	return result


static func _rules(profile: JRes.Profile) -> JRes.Profile:
	return profile if profile != null else _JResSettings.profile()


static func _begin(report: JRes.Report) -> JRes.Report:
	if report == null:
		return JRes.Report.new()
	report.reset()
	return report


static func _finish(output: JRes.Report, report: JRes.Report) -> void:
	if report == null and output.error != OK:
		push_error(str(output))
