extends VestTest

const Values := preload("fixtures/native_values.gd")
const Fields := [
	"node", "cell", "direction", "point", "quad", "region", "area", "bounds", "plane",
	"rotation", "basis", "transform", "projection", "integers", "floats", "doubles",
	"points", "quads", "colors", "names", "path_list",
]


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
