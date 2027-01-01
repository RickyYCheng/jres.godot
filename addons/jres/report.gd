# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends RefCounted

## One report per operation. Messages never include values from the document.
var error: Error = OK
var path: String = ""
var message: String = ""


func reset() -> void:
	error = OK
	path = ""
	message = ""


func fail(location: String, reason: String, code: Error = ERR_INVALID_DATA) -> bool:
	if error == OK:
		error = code
		path = location
		message = reason
	return false


func _to_string() -> String:
	if error == OK:
		return "OK"
	return "JRes %s: %s" % [path, message]
