# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

const _JResA2J := preload("a2j.gd")
const _JResDocument := preload("document.gd")
const _JResProfile := preload("../profile.gd")
const _JResReport := preload("../report.gd")

static var _raw_control := RegEx.create_from_string(r"[\x01-\x08\x0b\x0c\x0e-\x1f]")
static var _vertical_tab := RegEx.create_from_string(r"(?<!\\)((?:\\\\)*+)\\v")


static func encode(resource: Resource, profile: _JResProfile, report: _JResReport, link_files := false) -> Dictionary:
	return _JResA2J.new(_JResDocument.new(profile, report)).to_json(resource, link_files)


static func stringify(resource: Resource, profile: _JResProfile, report: _JResReport, link_files := false) -> String:
	var data := encode(resource, profile, report, link_files)
	if report.error != OK:
		return ""
	var text := _escape_controls(JSON.stringify(data, "\t", false, true)) + "\n"
	if text.to_utf8_buffer().size() > profile.max_bytes:
		report.fail("$", "Output size limit exceeded.")
		return ""
	return text


# Godot 4.8 emits some raw controls and \v. Escape them for JSON, preserving literal backslashes.
static func _escape_controls(text: String) -> String:
	if "\\v" in text:
		text = _vertical_tab.sub(text, r"$1\u000b", true)
	var token := _raw_control.search(text)
	while token != null:
		var control := token.get_string()
		text = text.replace(control, "\\u%04x" % control.unicode_at(0))
		token = _raw_control.search(text, token.get_start() + 6)
	return text


static func decode(input: Variant, expected: Variant, profile: _JResProfile, report: _JResReport,
		file: String = "", mode: int = ResourceLoader.CACHE_MODE_REUSE) -> Resource:
	if not profile.is_valid():
		report.fail("$", "Invalid allowlist.")
		return null
	var doc := _JResDocument.new(profile, report)
	var data: Variant
	if input is String:
		data = doc.parse(input)
	elif input is Dictionary and doc.plain(input):
		data = input
	if report.error != OK or not data is Dictionary:
		report.fail("$", "Expected a JSON document.")
		return null
	var definition := profile._expected(expected)
	if not file.is_empty() and data.get("$type") is String and _JResProfile.valid_id(data["$type"]):
		definition = profile._types.get(data["$type"])
	return _JResA2J.new(doc, mode).from_json(data, definition, file)
