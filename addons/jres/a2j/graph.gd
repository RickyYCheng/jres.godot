# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
@abstract
extends RefCounted

const _JResDocument := preload("document.gd")
const _JResField := preload("field.gd")
const _JResProfile := preload("../profile.gd")
const _JResReport := preload("../report.gd")
const _JResStorage := preload("../storage.gd")

enum _JResFileLinks { NONE, WRITE, READ }

# Indices keep even malformed cyclic inputs from creating reference-counted cycles.
class _JResLink:
	var index := -1
	var id: int
	var field: _JResField
	var path: String


class _JResFileScope:
	var ids_to_objects: Dictionary[int, int] = {}
	var pending: Array[_JResLink] = []


class _JResRecord:
	var definition: _JResProfile._JResDefinition
	var fields: Dictionary = {}
	var edges: Array[_JResLink] = []
	var location: String
	var state := 0
	var file: String
	var instance: Resource
	var refresh: Resource


# Per-conversion state shared with the Any-JSON handlers.
var _process_data: Dictionary = {}
var _document: _JResDocument
var _profile: _JResProfile
var _report: _JResReport
var _mode: int
var _file_links := _JResFileLinks.NONE
var _records: Array[_JResRecord] = []
var _files: Dictionary[String, int] = {}
var _order: Array[int] = []


func _init(document: _JResDocument, mode: int = ResourceLoader.CACHE_MODE_REUSE) -> void:
	_document = document
	_profile = document.profile
	_report = document.report
	_mode = mode


@abstract func _to_json(value: Variant, field: _JResField, path: String, depth: int) -> Variant
@abstract func _from_json(value: Variant, field: _JResField, scope: _JResFileScope,
		owner: _JResRecord, path: String, depth: int) -> Variant


func check(data: Variant, expected: _JResProfile._JResDefinition, file: String = "") -> bool:
	if not _profile.is_valid() or not data is Dictionary or not data.get("$type") is String:
		return _report.fail("$", "Invalid document or allowlist.")
	if expected == null or expected.id != data["$type"]:
		return _report.fail("$", "Unexpected root type.")
	if not file.is_empty():
		if not _JResStorage.project_path(file):
			return _report.fail("$", "Invalid project resource path.")
		_file_links = _JResFileLinks.READ
		_files[file] = 0
	if _root(data, "$", 0) < 0:
		return false
	_records[0].file = file
	return _visit(0, 0)


func _root(data: Dictionary, path: String, depth: int) -> int:
	var upgraded := _document.upgrade(data)
	if _report.error != OK:
		return -1
	var scope := _JResFileScope.new()
	var index: int = _from_json(upgraded, null, scope, null, path, depth)
	if index < 0:
		return -1
	for link in scope.pending:
		if not scope.ids_to_objects.has(link.id):
			_report.fail(link.path, "Unknown local reference.")
			return -1
		link.index = scope.ids_to_objects[link.id]
	return index


func _bound(value: Resource, path: String) -> int:
	var definition := _profile._definition(value)
	if definition == null:
		_report.fail(path, "Referenced type not allowed.")
		return -1
	var record := _JResRecord.new()
	record.definition = definition
	record.location = path
	record.instance = value
	_records.append(record)
	return _records.size() - 1


func _project_file(ref: String, path: String, depth: int) -> int:
	var file := _JResStorage.reference_path(ref)
	if file.is_empty():
		_report.fail(path, "Invalid project .jres reference.")
		return -1
	if _files.has(file):
		return _files[file]
	if _mode not in [ResourceLoader.CACHE_MODE_IGNORE_DEEP, ResourceLoader.CACHE_MODE_REPLACE_DEEP]:
		var cached := ResourceLoader.get_cached_ref(file)
		if cached != null:
			_files[file] = _bound(cached, path)
			return _files[file]
	# All referenced files share this operation's limits and allowlist.
	var text := _JResStorage.read(file, _document.bytes_left, _report)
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
	# A back-edge points to a record already checked or being checked.
	if record.state != 0:
		return true
	if depth > _profile.max_depth:
		return _report.fail(record.location, "Reference nesting limit exceeded.")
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


func _cache(record: _JResRecord) -> bool:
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
