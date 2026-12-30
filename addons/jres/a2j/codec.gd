@tool
extends RefCounted

const A2J := preload("a2j.gd")
const Document := preload("document.gd")
const Profile := preload("../profile.gd")
const Report := preload("../report.gd")


static func encode(resource: Resource, profile: Profile, report: Report, file: String = "") -> Dictionary:
	var data := A2J.new(Document.new(profile, report)).to_json(resource, file)
	if report.error != OK:
		return {}
	# Apply the same structural, reference and application rules in both directions.
	var doc := Document.new(profile, report)
	if not doc.plain(data) or not A2J.new(doc).check(data, profile._definition(resource), file):
		return {}
	return data


static func stringify(resource: Resource, profile: Profile, report: Report, file: String = "") -> String:
	var data := encode(resource, profile, report, file)
	if report.error != OK:
		return ""
	var text := JSON.stringify(data, "\t", false, true) + "\n"
	if text.to_utf8_buffer().size() > profile.max_bytes:
		report.fail("$", "Output size limit exceeded.")
		return ""
	return text


static func decode(input: Variant, expected: Variant, profile: Profile, report: Report,
		file: String = "", mode: int = ResourceLoader.CACHE_MODE_REUSE) -> Resource:
	if not profile.is_valid():
		report.fail("$", "Invalid allowlist.")
		return null
	var doc := Document.new(profile, report)
	var data: Variant
	if input is String:
		data = doc.parse(input)
	elif input is Dictionary and doc.plain(input):
		data = input
	if report.error != OK or not data is Dictionary:
		report.fail("$", "Expected a JSON document.")
		return null
	var definition := profile._expected(expected)
	if not file.is_empty() and data.get("$type") is String and Profile.valid_id(data["$type"]):
		definition = profile._types.get(data["$type"])
	return A2J.new(doc, mode).from_json(data, definition, file)
