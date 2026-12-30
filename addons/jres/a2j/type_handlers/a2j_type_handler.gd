@tool
@abstract
extends RefCounted

# Adapted from Any-JSON 2.0.1. Handler errors belong to one conversion only.
const Util := preload("../a2j_util.gd")
const Graph := preload("../graph.gd")
const Field := preload("../field.gd")
const Document := preload("../document.gd")
const Profile := preload("../../profile.gd")
const Report := preload("../../report.gd")

@abstract func to_json(value: Variant, ruleset: Dictionary) -> Variant
@abstract func from_json(value: Variant, ruleset: Dictionary) -> Variant

var error_strings: Array[String] = []
var init_data: Dictionary = {}
var report: Report
var location: String


func report_error(error: int) -> void:
	report.fail(location, error_strings[error])
