# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

## Bound work before building objects. A shared budget covers all referenced files.
const _JResProfile := preload("../profile.gd")
const _JResReport := preload("../report.gd")
const EXACT_INT := 9007199254740991
const FORMAT := 1

var profile: _JResProfile
var report: _JResReport
var bytes_left: int
var items_left: int
var _text: String
var _pos: int
var _number := RegEx.create_from_string(r"\G-?(?:0|[1-9][0-9]*+)(?:\.[0-9]++)?(?:[eE][+-]?[0-9]++)?")
# Godot replaces U+0000 with U+FFFD. Reject the escape but preserve literal backslashes.
var _string := RegEx.create_from_string(r'\G"(?:[^"\\\x00-\x1f]++|\\(?:["\\/bfnrt]|u(?!0000)[0-9a-fA-F]{4}))*+"')
var _decoder := JSON.new()


func _init(rules: _JResProfile, output: _JResReport) -> void:
	profile = rules
	report = output
	bytes_left = rules.max_bytes
	items_left = rules.max_items


func tick(depth: int, path: String) -> bool:
	items_left -= 1
	if depth > profile.max_depth or items_left < 0:
		return report.fail(path, "Nesting or item limit exceeded.")
	return true


func parse(text: String) -> Variant:
	if text.length() > bytes_left:
		report.fail("$", "Input size limit exceeded.")
		return null
	bytes_left -= text.to_utf8_buffer().size()
	if bytes_left < 0:
		report.fail("$", "Input size limit exceeded.")
		return null
	_text = text
	_pos = 0
	var result: Variant = _value(0)
	if _next() != "" or report.error != OK:
		report.fail("$", "Invalid JSON at offset %d." % _pos)
		return null
	return result


func _next() -> String:
	while _pos < _text.length():
		var c := _text[_pos]
		if c not in [" ", "\r", "\n", "\t"]:
			return c
		_pos += 1
	return ""


func _invalid() -> Variant:
	report.fail("$", "Invalid JSON at offset %d." % _pos)
	return null


func _read_string() -> Variant:
	var token := _string.search(_text, _pos)
	if token == null:
		return _invalid()
	var start := _pos
	_pos = token.get_end()
	var inner := _text.substr(start + 1, _pos - start - 2)
	if "\\" not in inner:
		return inner
	# JSON.parse reports malformed surrogate pairs without logging the input.
	if _decoder.parse(token.get_string()) != OK or not _decoder.data is String:
		return _invalid()
	return _decoder.data


func _value(depth: int) -> Variant:
	if not tick(depth, "$"):
		return null
	var c := _next()
	if c == "{":
		var object := {}
		_pos += 1
		if _next() != "}":
			while true:
				if _next() != '"':
					return _invalid()
				var key: Variant = _read_string()
				if report.error != OK or object.has(key) or _next() != ":":
					return _invalid()
				_pos += 1
				object[key] = _value(depth + 1)
				if report.error != OK or _next() == "}":
					break
				if _next() != ",":
					return _invalid()
				_pos += 1
		_pos += 1
		return object
	if c == "[":
		var list := []
		_pos += 1
		if _next() != "]":
			while true:
				list.append(_value(depth + 1))
				if report.error != OK or _next() == "]":
					break
				if _next() != ",":
					return _invalid()
				_pos += 1
		_pos += 1
		return list
	if c == '"':
		return _read_string()
	for literal: String in ["null", "true", "false"]:
		if _text.substr(_pos, literal.length()) == literal:
			_pos += literal.length()
			if literal == "null":
				return null
			return literal == "true"
	var token := _number.search(_text, _pos)
	if token == null:
		return _invalid()
	_pos = token.get_end()
	var number := token.get_string()
	if number.is_valid_int():
		if number.length() > 17 or number.to_int() < -EXACT_INT or number.to_int() > EXACT_INT:
			return _invalid()
		return number.to_int()
	if number.length() > 64:
		return _invalid()
	if number.findn("e") >= 0:
		var exponent := number.to_lower().get_slice("e", 1)
		if exponent.length() > 4 or exponent.to_int() < -324 or exponent.to_int() > 308:
			return _invalid()
	var floating := number.to_float()
	if not is_finite(floating):
		return _invalid()
	return floating


## Validate the direct data API before any migration, callback or JSON conversion.
func plain(value: Variant, depth: int = 0) -> bool:
	if not tick(depth, "$"):
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL:
			pass
		TYPE_INT:
			if value < -EXACT_INT or value > EXACT_INT:
				return report.fail("$", "Use the tagged representation for large integers.")
		TYPE_FLOAT:
			if not is_finite(value):
				return report.fail("$", "Non-finite number.")
		TYPE_STRING:
			if value.length() > bytes_left:
				return report.fail("$", "Input size limit exceeded.")
			bytes_left -= value.to_utf8_buffer().size()
		TYPE_ARRAY:
			for item: Variant in value:
				if not plain(item, depth + 1):
					return false
		TYPE_DICTIONARY:
			for key: Variant in value:
				if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME]:
					return report.fail("$", "Expected string keys.")
				if String(key).length() > bytes_left:
					return report.fail("$", "Input size limit exceeded.")
				bytes_left -= String(key).to_utf8_buffer().size()
				if not plain(value[key], depth + 1):
					return false
		_:
			return report.fail("$", "Expected plain JSON values.")
	if bytes_left < 0:
		return report.fail("$", "Input size limit exceeded.")
	return true


static func decimal_integer(text: String) -> bool:
	if text.is_empty() or text.length() > 20 or not text.is_valid_int() or text.begins_with("+"):
		return false
	var negative := text.begins_with("-")
	var digits := text.trim_prefix("-")
	if digits.begins_with("0"):
		return text == "0"
	var bound := "9223372036854775808" if negative else "9223372036854775807"
	return digits.length() < bound.length() or (digits.length() == bound.length() and digits <= bound)


static func integer(value: Variant) -> bool:
	return ((value is int and value >= -EXACT_INT and value <= EXACT_INT)
			or (value is float and is_finite(value) and absf(value) <= EXACT_INT and floorf(value) == value))


func upgrade(data: Variant) -> Dictionary:
	if not data is Dictionary or not integer(data.get("$version")) or data["$version"] != FORMAT:
		report.fail("$", "Unsupported format version.")
		return {}
	if not integer(data.get("$schema")) or data["$schema"] < 1:
		report.fail("$", "Invalid data version.")
		return {}
	var current := int(data["$schema"])
	var root: Variant = data.get("$type")
	if not root is String:
		report.fail("$", "Missing root type.")
		return {}
	while current < profile.version and profile._migrations.has(current):
		data = profile._migrations[current].call(data.duplicate(true))
		current += 1
		if (not data is Dictionary or not plain(data)
				or not data.get("$type") is String or data["$type"] != root
				or not integer(data.get("$version")) or data["$version"] != FORMAT
				or not integer(data.get("$schema")) or data["$schema"] != current):
			report.fail("$", "Invalid migration result.")
			return {}
	if current != profile.version:
		report.fail("$", "Unsupported data version.")
		return {}
	return data
