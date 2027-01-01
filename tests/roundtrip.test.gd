# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const F := preload("fixtures/factory.gd")


func test_text_and_native_data() -> void:
	var profile := F.rules()
	expect_true(profile.is_valid())
	var data := JRes.from_native(F.hit(), profile)
	expect_equal(data, {"$version": 1, "$schema": 1, "$type": "JResHit", "power": 37, "offset": [-1.25, 4.0]})
	var result := JRes.to_native(data, JResHit, profile) as JResHit
	expect_not_null(result)
	if result:
		expect_equal(result.power, 37)
		expect_equal(result.offset, Vector2(-1.25, 4))
		var text := JRes.stringify(result, profile)
		expect_equal(JRes.stringify(JRes.parse(text, JResHit, profile), profile), text)


func test_json_control_characters_and_literal_backslashes() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, ["strings", "options"]))
	var original := JResTestValues.new()
	var controls := ""
	for code in range(1, 32):
		controls += String.chr(code)
	original.strings.append(controls)
	for count in range(5):
		original.strings.append("\\".repeat(count) + String.chr(11))
		original.strings.append("\\".repeat(count) + "v")
	original.options = {controls: "literal \\u000b"}
	var text := JRes.stringify(original, profile)
	expect_contains(text, r"\u0001")
	expect_contains(text, r"\u000b")
	expect_contains(text, r"\u001f")
	var copy := JRes.parse(text, JResTestValues, profile) as JResTestValues
	expect_not_null(copy)
	if copy:
		expect_equal(copy.strings, original.strings)
		expect_equal(copy.options, original.options)
	# Godot's JSON parser represents all JSON numbers as floats.
	expect_equal(JSON.parse_string(text), {
		"$version": 1.0, "$schema": 1.0, "$type": "JResTestValues",
		"strings": Array(original.strings), "options": original.options,
	})
	var report := JRes.Report.new()
	profile.max_bytes = text.to_utf8_buffer().size() - 1
	expect_equal(JRes.stringify(original, profile, report), "")
	expect_not_equal(report.error, OK)


func test_unicode_escapes_must_decode_without_replacement() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResCombo, ["title"]))
	var report := JRes.Report.new()
	var text := '{"$version":1,"$schema":1,"$type":"JResCombo","title":"%s"}'
	for escaped: String in [r"a\u0000b", r"\\\u0000", r"\uD83D", r"\uDE0C"]:
		expect_null(JRes.parse(text % escaped, JResCombo, profile, report))
		expect_not_equal(report.error, OK)
	var valid := text % r"\\u0000 \uFFFD \uD83D\uDE0C"
	var combo := JRes.parse(valid, JResCombo, profile, report) as JResCombo
	expect_not_null(combo)
	expect_equal(report.error, OK)
	if combo:
		expect_equal(combo.title, "\\u0000 \uFFFD 😌")


func test_nested_aliased_and_sparse() -> void:
	var profile := F.rules()
	var original := F.combo()
	var text := JRes.stringify(original, profile)
	var item := JRes.parse(text, JResCombo, profile) as JResCombo
	expect_not_null(item)
	if not item:
		return
	expect_equal(item.title, original.title)
	expect_equal(item.steps.size(), 4)
	expect_equal(item.steps.get_typed_script(), JResHit)
	expect_true(is_same(item.embedded, item.repeat_hit))
	expect_true(is_same(item.steps[0], item.steps[3]))
	expect_true(is_same(item.embedded, item.steps[0]))
	expect_equal(item.steps[2].power, 19)
	expect_null(item.steps[1])
	expect_null(item.variants[&"empty"])
	expect_equal(item.variants.get_typed_key_builtin(), TYPE_STRING_NAME)
	expect_equal(item.variants.get_typed_value_script(), JResHit)
	expect_true(is_same(item.embedded, item.variants[&"normal"]))
	expect_equal(JRes.stringify(item, profile), text)


func test_forward_references_survive_json_key_reordering() -> void:
	var profile := F.rules()
	var data := JRes.from_native(F.combo(), profile)
	if data.is_empty():
		expect_not_empty(data)
		return
	var moved := {"steps": data.steps, "variants": data.variants, "repeat_hit": data.repeat_hit}
	moved.merge(data)
	var item := JRes.parse(JSON.stringify(moved, "", false), JResCombo, profile) as JResCombo
	expect_not_null(item)
	if item:
		expect_equal(item.steps.size(), 4)
		expect_true(is_same(item.steps[0], item.embedded))
		expect_true(is_same(item.steps[3], item.variants[&"normal"]))


func test_named_external_reference_is_never_copied() -> void:
	var shared := F.hit(23)
	var profile := F.rules()
	expect_true(profile.allow_reference("effects.spark", shared))
	var text := JRes.stringify(F.combo(shared), profile)
	expect_contains(text, "effects.spark")
	var a := JRes.parse(text, JResCombo, profile) as JResCombo
	var b := JRes.parse(text, JResCombo, profile) as JResCombo
	expect_not_null(a)
	expect_not_null(b)
	if a and b:
		expect_true(is_same(a.shared_hit, shared))
		expect_true(is_same(b.shared_hit, a.shared_hit))
		expect_false(is_same(a.embedded, b.embedded))


func test_value_types_and_full_width_integers() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, F.VALUES))
	var original := JResTestValues.new()
	original.labels = [&"abc", &"测试"]
	original.mode = JResTestValues.Mode.SECOND
	original.counts = {-3: 0, 7: -8}
	original.raw = [1, 1.0, null, ["x", false], {"n": 2}]
	original.options = {"empty": [], "k": null}
	var text := JRes.stringify(original, profile)
	var result := JRes.parse(text, JResTestValues, profile)
	expect_not_null(result)
	if result:
		for property in F.VALUES:
			expect_equal(result.get(property), original.get(property), property)
		expect_equal(typeof(result.raw[0]), TYPE_INT)
		expect_equal(typeof(result.raw[1]), TYPE_FLOAT)
		expect_equal(JRes.stringify(result, profile), text)


func test_native_resource_fields() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"CircleShape2D", ["radius"]))
	var shape := CircleShape2D.new()
	shape.radius = 5.5
	var output := JRes.parse(JRes.stringify(shape, profile), &"CircleShape2D", profile) as CircleShape2D
	expect_not_null(output)
	if output:
		expect_equal(output.radius, shape.radius)
