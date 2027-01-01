# SPDX-FileCopyrightText: 2025 PhosXD & contributors
# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

@tool
@abstract
extends RefCounted

# Adapted from Any-JSON 2.0.1. Handler errors belong to one conversion only.
const _JResUtil := preload("../a2j_util.gd")
const _JResGraph := preload("../graph.gd")
const _JResField := preload("../field.gd")
const _JResDocument := preload("../document.gd")
const _JResProfile := preload("../../profile.gd")
const _JResReport := preload("../../report.gd")

@abstract func to_json(value: Variant, ruleset: Dictionary) -> Variant
@abstract func from_json(value: Variant, ruleset: Dictionary) -> Variant

var error_strings: Array[String] = []
var init_data: Dictionary = {}
var report: _JResReport
var location: String


func report_error(error: int) -> void:
	report.fail(location, error_strings[error])
