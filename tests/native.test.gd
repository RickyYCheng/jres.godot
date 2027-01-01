# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const ALPHA := preload("res://examples/alpha.jres")
const BETA := preload("res://examples/beta.jres")
const SHARED := preload("res://examples/shared.jres")
const PATH := "res://examples/alpha.jres"


func test_native_types_and_fields_require_explicit_permission() -> void:
	var original := StyleBoxFlat.new()
	original.bg_color = Color.CORAL
	original.draw_center = false
	var report := JRes.Report.new()
	expect_empty(JRes.stringify(original, null, report))
	expect_not_equal(report.error, OK)
	var profile := JRes.Profile.new()
	expect_false(profile.allow_builtin(&"StyleBoxFlat", []))
	profile = JRes.Profile.new()
	expect_true(profile.allow_builtin(&"StyleBoxFlat", ["bg_color"]))
	var data := JRes.from_native(original, profile)
	expect_true(data.has("bg_color"))
	expect_false(data.has("draw_center"))
	var copy := JRes.to_native(data, &"StyleBoxFlat", profile) as StyleBoxFlat
	expect_not_null(copy)
	if copy:
		expect_null(copy.get_script())
		expect_equal(copy.bg_color, original.bg_color)
		expect_true(copy.draw_center)
	data.draw_center = false
	expect_null(JRes.to_native(data, &"StyleBoxFlat", profile, report))
	expect_not_equal(report.error, OK)


func test_native_strings_and_names_use_their_declared_type() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"Translation", ["locale"]))
	expect_true(profile.allow_builtin(&"InputEventAction", ["action"]))
	var translations := Translation.new()
	translations.locale = "fr"
	var restored := JRes.parse(JRes.stringify(translations, profile), &"Translation", profile) as Translation
	expect_not_null(restored)
	if restored:
		expect_equal(restored.locale, "fr")
	var event := InputEventAction.new()
	event.action = &"jump"
	var copy := JRes.parse(JRes.stringify(event, profile), &"InputEventAction", profile) as InputEventAction
	expect_not_null(copy)
	if copy:
		expect_equal(typeof(copy.action), TYPE_STRING_NAME)
		expect_equal(copy.action, event.action)


func test_empty_native_resource_slots_serialize_as_null_without_a_child_registration() -> void:
	var profile := JRes.Profile.new()
	var report := JRes.Report.new()
	for pair: Array in [[GradientTexture1D.new(), "gradient"], [BoxMesh.new(), "material"],
			[LabelSettings.new(), "font"], [AtlasTexture.new(), "atlas"]]:
		var original: Resource = pair[0]
		var property: String = pair[1]
		var type := original.get_class()
		expect_true(profile.allow_builtin(type, [property]))
		expect_null(original.get(property))
		var data := JRes.from_native(original, profile, report)
		expect_equal(report.error, OK, str(report))
		expect_true(data.has(property))
		expect_equal(typeof(data.get(property)), TYPE_NIL)
		var text := JRes.stringify(original, profile, report)
		expect_not_empty(text, str(report))
		var copy := JRes.parse(text, type, profile, report)
		expect_not_null(copy, str(report))
		if copy:
			expect_null(copy.get(property))


func test_nested_native_resource_needs_its_own_type_permission() -> void:
	var report := JRes.Report.new()
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"GradientTexture1D", ["gradient", "width"]))
	var texture := GradientTexture1D.new()
	texture.width = 42
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color.CORAL, Color.AQUA])
	expect_empty(JRes.stringify(texture, profile, report))
	expect_equal(report.path, "$.gradient")
	expect_true(profile.allow_builtin(&"Gradient", ["colors", "offsets"]))
	var text := JRes.stringify(texture, profile, report)
	expect_not_empty(text, str(report))
	var copy := JRes.parse(text, &"GradientTexture1D", profile, report) as GradientTexture1D
	expect_not_null(copy, str(report))
	if copy:
		expect_equal(copy.width, texture.width)
		expect_not_null(copy.gradient)
		if copy.gradient:
			expect_equal(copy.gradient.colors, texture.gradient.colors)
			expect_false(is_same(copy.gradient, texture.gradient))


func test_native_property_names_can_include_slashes() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"Environment", ["glow_levels/2"]))
	var original := Environment.new()
	original.set("glow_levels/2", 0.5)
	var data := JRes.from_native(original, profile)
	expect_equal(data.get("glow_levels/2"), 0.5)
	expect_false(data.has("glow_levels/3"))
	var copy := JRes.to_native(data, &"Environment", profile)
	expect_not_null(copy)
	if copy:
		expect_equal(copy.get("glow_levels/2"), original.get("glow_levels/2"))


func test_resource_picker_lists_are_not_single_class_names() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"BoxMesh", ["material"]))
	expect_true(profile.allow_builtin(&"StandardMaterial3D", ["albedo_color"]))
	var mesh := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.CORAL
	mesh.material = material
	var data := JRes.from_native(mesh, profile)
	var copy := JRes.to_native(data, &"BoxMesh", profile) as BoxMesh
	expect_not_null(copy)
	if copy:
		expect_true(copy.material is StandardMaterial3D)
		expect_equal(copy.material.get("albedo_color"), material.albedo_color)
	expect_true(profile.allow_builtin(&"CircleShape2D", ["radius"]))
	data.material = {"$type": "CircleShape2D", "radius": 5.0}
	var report := JRes.Report.new()
	expect_null(JRes.to_native(data, &"BoxMesh", profile, report))
	expect_equal(report.path, "$.material")


func test_resource_picker_filters_in_native_arrays() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"Shortcut", ["events"]))
	expect_true(profile.allow_builtin(&"InputEventAction", ["action"]))
	var event := InputEventAction.new()
	event.action = &"jump"
	var shortcut := Shortcut.new()
	shortcut.events = [event]
	var copy := JRes.parse(JRes.stringify(shortcut, profile), &"Shortcut", profile) as Shortcut
	expect_not_null(copy)
	if copy:
		expect_equal(copy.events.size(), 1)
		expect_true(copy.events[0] is InputEventAction)
		expect_equal(copy.events[0].action, &"jump")


func test_scripted_native_subclass_combines_fields_and_keeps_its_identity() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"CircleShape2D", ["radius"]))
	var circle := JResTestCircle.new()
	circle.radius = 34.0
	circle.caption = "base and script"
	var report := JRes.Report.new()
	expect_empty(JRes.stringify(circle, profile, report))
	expect_not_equal(report.error, OK)
	expect_true(profile.allow_type(JResTestCircle, ["caption", "radius"], &"captioned"))
	var text := JRes.stringify(circle, profile, report)
	expect_not_empty(text, str(report))
	var copy := JRes.parse(text, JResTestCircle, profile, report) as JResTestCircle
	expect_not_null(copy, str(report))
	if copy:
		expect_equal(copy.radius, circle.radius)
		expect_equal(copy.caption, circle.caption)
	expect_null(JRes.parse(text, &"CircleShape2D", profile, report))
	expect_not_equal(report.error, OK)


func test_project_lookup_by_native_base_preserves_the_script_and_permissions() -> void:
	var original: Dictionary = ProjectSettings.get_setting("jres/types")
	var types := original.duplicate(true)
	types.JResTestCircle = PackedStringArray(["caption", "radius"])
	ProjectSettings.set_setting("jres/types", types)
	var path := "res://.godot/circle-%d.jres" % Time.get_ticks_usec()
	var circle := JResTestCircle.new()
	circle.radius = 24.0
	circle.caption = "round"
	expect_equal(ResourceSaver.save(circle, path), OK)
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(CircleShape2D.new()), "jres")
	expect_contains(ResourceLoader.get_recognized_extensions_for_type("Shape2D"), "jres")
	expect_true(ResourceLoader.exists(path, "Shape2D"))
	expect_equal(ResourceLoader.get_resource_type(path), "CircleShape2D")
	var copy := ResourceLoader.load(path, "Shape2D", ResourceLoader.CACHE_MODE_IGNORE) as JResTestCircle
	expect_not_null(copy)
	if copy:
		expect_equal(copy.caption, circle.caption)
		expect_equal(copy.radius, circle.radius)
	ProjectSettings.set_setting("jres/types", original)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_project_native_texture_references_gradient_and_external_save_embeds_it() -> void:
	var original: Dictionary = ProjectSettings.get_setting("jres/types")
	var types := original.duplicate(true)
	types.GradientTexture1D = PackedStringArray(["width", "gradient"])
	types.Gradient = PackedStringArray(["offsets", "colors"])
	ProjectSettings.set_setting("jres/types", types)
	var name := "texture-%d" % Time.get_ticks_usec()
	var path := "res://.godot/%s.jres" % name
	var child_path := "res://.godot/%s-gradient.jres" % name
	var save_path := "user://%s.jres" % name
	var texture := GradientTexture1D.new()
	expect_equal(ResourceSaver.save(texture, path), OK)
	var empty := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as GradientTexture1D
	expect_not_null(empty)
	if empty:
		expect_null(empty.gradient)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.CORAL, Color.AQUA])
	expect_equal(ResourceSaver.save(gradient, child_path), OK)
	texture.width = 129
	texture.gradient = ResourceLoader.load(child_path, "Gradient") as Gradient
	expect_equal(ResourceSaver.save(texture, path), OK)
	var data := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	expect_equal(data.gradient, {"$ref": ResourceUID.path_to_uid(child_path)})
	expect_true(ResourceLoader.exists(path, "Texture2D"))
	var copy := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as GradientTexture1D
	expect_not_null(copy)
	if copy:
		expect_equal(copy.width, texture.width)
		expect_false(is_same(copy.gradient, texture.gradient))
		expect_equal(copy.gradient.colors, gradient.colors)
		expect_equal(copy.gradient.resource_path, child_path)
	var report := JRes.Report.new()
	expect_null(JRes.to_native(data, &"GradientTexture1D", null, report))
	expect_equal(report.path, "$.gradient")
	expect_equal(JRes.save(texture, save_path), OK)
	var external := JRes.load(save_path, &"GradientTexture1D") as GradientTexture1D
	expect_not_null(external)
	if external:
		expect_equal(external.gradient.colors, gradient.colors)
		expect_empty(external.gradient.resource_path)
	expect_false(FileAccess.file_exists(save_path + ".uid"))
	ProjectSettings.set_setting("jres/types", original)
	for file: String in [path, child_path, save_path]:
		expect_equal(DirAccess.remove_absolute(file), OK)


func test_native_preload_and_load_use_the_same_resource() -> void:
	var item := load(PATH) as JResCombo
	expect_not_null(item)
	expect_true(is_same(ALPHA, item))
	expect_true(is_same(ALPHA.shared_hit, SHARED))
	expect_true(is_same(BETA.shared_hit, SHARED))
	expect_true(is_same(ALPHA.embedded, ALPHA.steps[3]))
	expect_equal(SHARED.power, 23)
	expect_equal(item.resource_path, PATH)
	expect_equal(item.shared_hit.resource_path, "res://examples/shared.jres")
	expect_equal(item.embedded.resource_path, "")


func test_cache_ignore_and_deep_ignore() -> void:
	var fresh := ResourceLoader.load(PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE) as JResCombo
	expect_not_null(fresh)
	if fresh:
		expect_false(is_same(fresh, ALPHA))
		expect_true(is_same(fresh.shared_hit, SHARED))
	var deep := ResourceLoader.load(PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResCombo
	expect_not_null(deep)
	if deep:
		expect_false(is_same(deep.shared_hit, SHARED))
		expect_equal(deep.shared_hit.power, 23)
		expect_equal(deep.shared_hit.resource_path, SHARED.resource_path)
		expect_true(is_same(ResourceLoader.get_cached_ref(SHARED.resource_path), SHARED))


func test_dependency_metadata_from_godot_uids() -> void:
	expect_true(ResourceLoader.exists(PATH))
	expect_true(ResourceLoader.exists(PATH, "JResCombo"))
	var deps := ResourceLoader.get_dependencies(PATH)
	expect_equal(deps.size(), 3)
	var paths := []
	for dep in deps:
		paths.append(dep.split("::")[-1])
	expect_contains(paths, SHARED.resource_path)
	expect_contains(paths, "res://examples/combo.gd")
	expect_contains(paths, "res://examples/hit.gd")
	expect_equal(ResourceLoader.get_resource_type(PATH), "Resource")


func test_loader_only_handles_project_jres_metadata() -> void:
	var loader := JResFormatLoader.new()
	for path: String in ["res://examples/hit.gd", "res://project.godot", "user://external.jres"]:
		expect_false(loader._recognize_path(path, &"Resource"))
		expect_empty(loader._get_resource_type(path))
		expect_empty(loader._get_resource_script_class(path))
		expect_empty(loader._get_dependencies(path, true))
	expect_true(loader._recognize_path(PATH, &"JResCombo"))
	expect_equal(loader._get_resource_script_class(PATH), "JResCombo")
	expect_equal(loader._get_dependencies(PATH, true).size(), 3)


func test_saver_is_selective() -> void:
	expect_contains(ResourceSaver.get_recognized_extensions(ALPHA), "jres")
	expect_contains(ResourceSaver.get_recognized_extensions(ALPHA), "tres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(Resource.new()), "jres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(JResTestMeter.new()), "jres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(JResHit), "jres")


func test_external_file_is_not_a_native_resource() -> void:
	var path := "user://external-%d.jres" % Time.get_ticks_usec()
	expect_equal(JRes.save(SHARED, path), OK)
	expect_false(ResourceLoader.exists(path))
	expect_equal(ResourceLoader.get_resource_type(path), "")
	expect_equal(ResourceSaver.save(SHARED, path), ERR_FILE_UNRECOGNIZED)
	var copy := JRes.load(path, JResHit) as JResHit
	expect_not_null(copy)
	if copy:
		expect_equal(copy.power, 23)
		expect_true(copy.resource_path.is_empty())
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_one_type_list_with_separate_file_access() -> void:
	var report := JRes.Report.new()
	expect_false(ProjectSettings.has_setting("jres/external_types"))
	expect_false(ProjectSettings.has_setting("jres/references"))
	expect_null(JRes.load(PATH, JResCombo, null, report))
	expect_not_equal(report.error, OK)
	expect_equal(report.path, "$.shared_hit")
	var snapshot := JRes.stringify(ALPHA, null, report)
	expect_not_empty(snapshot)
	expect_equal(report.error, OK)
	expect_false(snapshot.contains("uid://"))
	expect_false(snapshot.contains("res://"))
	var copy := JRes.parse(snapshot, JResCombo, null, report) as JResCombo
	expect_not_null(copy)
	if copy:
		expect_equal(copy.shared_hit.power, SHARED.power)
		expect_false(is_same(copy.shared_hit, SHARED))
		expect_true(is_same(copy.embedded, copy.repeat_hit))
	expect_not_empty(JRes.stringify(SHARED, null, report))
	expect_equal(report.error, OK)


func test_native_save_and_cold_read() -> void:
	var path := "res://.godot/check-%d.jres" % Time.get_ticks_usec()
	expect_equal(ResourceSaver.save(ALPHA, path), OK)
	var data := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	expect_equal(data.shared_hit, {"$ref": "uid://cyy2igosjlnnt"})
	expect_equal(data.embedded.power, 37)
	var item := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as JResCombo
	expect_not_null(item)
	if item:
		expect_equal(item.steps.size(), 4)
		expect_true(is_same(item.shared_hit, SHARED))
	expect_equal(DirAccess.remove_absolute(path), OK)
