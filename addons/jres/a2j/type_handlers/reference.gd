# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
extends "a2j_type_handler.gd"


# Object.to_json emits references as it encounters previously visited instances.
func to_json(_value: Variant, _ruleset: Dictionary) -> Variant:
	return null


func from_json(json: Variant, ruleset: Dictionary) -> Variant:
	var context: _JResGraph = ruleset.context
	var scope: _JResGraph._JResFileScope = ruleset.scope
	var owner: _JResGraph._JResRecord = ruleset.owner
	var named_references: Dictionary = ruleset.property_reference_values
	var name: Variant = json.get("$ref")
	if json.size() != 1:
		report.fail(ruleset.path, "Unexpected reference fields.")
		return null
	if name is String and context._file_links == _JResGraph._JResFileLinks.WRITE:
		# The encoder checked the actual resource, its type and its path.
		# Saving the parent never reads a second copy of the child from disk.
		return json
	var link := _JResGraph._JResLink.new()
	link.field = ruleset.field
	link.path = ruleset.path
	owner.edges.append(link)
	if _JResDocument.integer(name) and name > 0:
		link.id = int(name)
		if scope.ids_to_objects.has(link.id):
			link.index = scope.ids_to_objects[link.id]
		else:
			scope.pending.append(link)
	elif name is String and context._file_links == _JResGraph._JResFileLinks.READ:
		# Never pass a document string to load(). Only the native project reader
		# may follow a reference to a second, independently validated .jres file.
		link.index = context._project_file(name, link.path, ruleset.depth)
	elif name is String and _JResProfile.valid_id(name) and named_references.has(name):
		link.index = context._bound(named_references[name], link.path)
	else:
		report.fail(link.path, "Invalid reference ID.")
	return link
