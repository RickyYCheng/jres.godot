# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const Values := preload("fixtures/native_values.gd")
const Fields := [
	"node", "cell", "direction", "point", "quad", "region", "area", "bounds", "plane",
	"rotation", "basis", "transform", "projection", "integers", "floats", "doubles",
	"points", "quads", "colors", "names", "path_list",
]


class StoredTypes extends Resource:
	enum State { WAIT, MOVE }
	@export_storage var states: Array[State] = []
	@export_storage var labels: Dictionary[JResTestValues.Mode, String] = {}
	@export_storage var keys: Dictionary[Key, MouseButton] = {}
	@export_storage var hits: Array[JResHit] = []


class LocalEntry extends Resource:
	@export var power: int


class DerivedEntry extends LocalEntry:
	pass


class LocalCollections extends Resource:
	static var writes := 0
	@export var entry: Resource:
		set(value):
			writes += 1
			entry = value
	@export var items: Array[LocalEntry]
	@export_storage var lookup: Dictionary[StringName, LocalEntry]


func test_local_script_collections_reject_incompatible_references_before_assignment() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(LocalCollections, ["entry", "items", "lookup"], &"container"))
	expect_true(profile.allow_type(LocalEntry, ["power"], &"entry"))
	expect_true(profile.allow_type(DerivedEntry, ["power"], &"derived"))
	expect_true(profile.allow_type(JResHit, ["power"]))
	var report := JRes.Report.new()
	var data := {
		"$version": 1, "$schema": 1, "$type": "container",
		"entry": {"$type": "entry", "$id": 1, "power": 7},
		"items": [null, {"$ref": 1}, {"$type": "derived", "power": 16}],
		"lookup": {"key": {"$ref": 1}},
	}
	var copy := JRes.to_native(data, LocalCollections, profile, report) as LocalCollections
	expect_not_null(copy, str(report))
	if copy:
		expect_true(is_same(copy.entry, copy.items[1]))
		expect_true(is_same(copy.entry, copy.lookup[&"key"]))
		expect_true(copy.items[2] is DerivedEntry)
		expect_equal(copy.items.get_typed_script(), LocalEntry)
		expect_equal(copy.lookup.get_typed_value_script(), LocalEntry)
	data.entry["$type"] = "JResHit"
	LocalCollections.writes = 0
	expect_null(JRes.to_native(data, LocalCollections, profile, report))
	expect_equal(report.path, "$.items[1]")
	data.items = []
	expect_null(JRes.to_native(data, LocalCollections, profile, report))
	expect_equal(report.path, "$.lookup[0]")
	expect_equal(LocalCollections.writes, 0)
	data.lookup = {}
	copy = JRes.to_native(data, LocalCollections, profile, report)
	expect_true(copy != null and copy.entry is JResHit)
	expect_equal(LocalCollections.writes, 1)


func test_typed_storage_distinguishes_enums_and_resource_classes() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(StoredTypes, ["states", "labels", "keys", "hits"], &"stored"))
	expect_true(profile.allow_type(JResHit, ["power"]))
	var original := StoredTypes.new()
	original.states = [StoredTypes.State.MOVE, StoredTypes.State.WAIT]
	original.labels = {JResTestValues.Mode.SECOND: "two"}
	original.keys = {KEY_SPACE: MOUSE_BUTTON_LEFT}
	original.hits = [JResHit.new(), null]
	var text := JRes.stringify(original, profile)
	var copy := JRes.parse(text, StoredTypes, profile) as StoredTypes
	expect_not_null(copy)
	if copy:
		expect_equal(copy.states, original.states)
		expect_equal(copy.labels, original.labels)
		expect_equal(copy.keys, original.keys)
		expect_equal(copy.hits.get_typed_script(), JResHit)
		expect_equal(copy.hits[0].power, original.hits[0].power)
		expect_null(copy.hits[1])


func test_math_packed_and_container_values_match_the_original() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(Values, Fields, &"values"))
	var original := Values.new()
	var report := JRes.Report.new()
	var text := JRes.stringify(original, profile, report)
	expect_not_empty(text, str(report))
	var result := JRes.parse(text, Values, profile, report) as Values
	expect_not_null(result, str(report))
	if result:
		for name in Fields:
			expect_equal(typeof(result.get(name)), typeof(original.get(name)), name)
			expect_equal(result.get(name), original.get(name), name)
		expect_equal(result.names.get_typed_value_builtin(), TYPE_STRING_NAME)
		expect_equal(result.path_list.get_typed_builtin(), TYPE_NODE_PATH)
		expect_equal(JRes.stringify(result, profile), text)


func test_float_text_matches_godot_and_direct_data_retains_precision() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(Values, ["doubles"], &"values"))
	var original := Values.new()
	var smallest := "0100000000000000".hex_decode().decode_double(0)
	original.doubles = PackedFloat64Array([0.1, PI, 1e-30, 1e-307, 1e307, smallest])
	var native := JSON.stringify(original.doubles, "", false, true)
	var parsed := JRes.parse(JRes.stringify(original, profile), Values, profile) as Values
	expect_not_null(parsed)
	if parsed:
		expect_equal(parsed.doubles, PackedFloat64Array(JSON.parse_string(native)))
	var direct := JRes.to_native(JRes.from_native(original, profile), Values, profile) as Values
	expect_not_null(direct)
	if direct:
		expect_equal(direct.doubles, original.doubles)


func test_out_of_range_integer_representations_fail_cleanly() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, ["number", "counts"]))
	var report := JRes.Report.new()
	for number in ["-9223372036854775809", "9223372036854775808", "18446744073709551616", "-0", "+12", "01", ""]:
		var data := JRes.from_native(JResTestValues.new(), profile)
		data.number = {"$i64": number}
		expect_null(JRes.to_native(data, JResTestValues, profile, report))
		expect_equal(report.path, "$.number")
		data.number = 42
		data.counts = {number: 1}
		expect_null(JRes.to_native(data, JResTestValues, profile, report))
		expect_equal(report.path, "$.counts")


func test_packed_vectors_must_be_finite_in_both_directions() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, ["vectors"]))
	expect_true(profile.allow_type(Values, ["points", "quads"], &"values"))
	var report := JRes.Report.new()
	for pair: Array in [
		[JResTestValues, "vectors", PackedVector2Array([Vector2(INF, 0)])],
		[Values, "points", PackedVector3Array([Vector3(0, -INF, 0)])],
		[Values, "quads", PackedVector4Array([Vector4(0, 0, NAN, 0)])],
	]:
		var script: GDScript = pair[0]
		var original: Resource = script.new()
		var key: String = pair[1]
		var data := JRes.from_native(original, profile)
		data[key] = pair[2].to_byte_array().hex_encode()
		expect_null(JRes.to_native(data, script, profile, report))
		expect_equal(report.path, "$.%s[0]" % key)
		original.set(key, pair[2])
		expect_empty(JRes.stringify(original, profile, report))
		expect_equal(report.path, "$.%s[0]" % key)
