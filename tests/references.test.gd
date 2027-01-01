# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const FIELDS := ["child", "amount", "items", "links"]


func _rules() -> JRes.Profile:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestItem, FIELDS))
	return profile


func _file(name: String) -> String:
	return "res://.godot/%s-%d.jres" % [name, Time.get_ticks_usec()]


func _use_project_type() -> Dictionary:
	var original: Dictionary = ProjectSettings.get_setting("jres/types")
	var types := original.duplicate(true)
	types.JResTestItem = PackedStringArray(FIELDS)
	ProjectSettings.set_setting("jres/types", types)
	return original


func test_parent_child_cycle_and_one_assignment_per_object() -> void:
	var profile := _rules()
	var root := JResTestItem.new()
	var next := JResTestItem.new()
	root.child = next
	next.child = root
	next.amount = 7
	var text := JRes.stringify(root, profile)
	next.child = null
	expect_not_empty(text)
	var copy := JRes.parse(text, JResTestItem, profile) as JResTestItem
	expect_not_null(copy)
	if copy and copy.child:
		expect_equal(copy.child.amount, 7)
		expect_true(is_same(copy, copy.child.child))
		expect_false(is_same(copy, root))
		expect_equal(copy.child_writes, 1)
		expect_equal(copy.child.child_writes, 1)
		expect_equal(JRes.stringify(copy, profile), text)
		var observer := weakref(copy) as WeakRef
		copy.child.child = null
		copy = null
		expect_null(observer.get_ref())


func test_cycles_and_aliases_through_typed_containers_in_a_save_file() -> void:
	var profile := _rules()
	var root := JResTestItem.new()
	var leaf := JResTestItem.new()
	root.items = [leaf, null, root, leaf]
	root.links = {&"same": leaf}
	leaf.links = {&"parent": root, &"self": leaf}
	var file := "user://cycle-%d.jres" % Time.get_ticks_usec()
	var error := JRes.save(root, file, profile)
	root.items.clear()
	leaf.links.clear()
	expect_equal(error, OK)
	if error != OK:
		return
	var copy := JRes.load(file, JResTestItem, profile) as JResTestItem
	expect_not_null(copy)
	if copy:
		expect_equal(copy.items.get_typed_script(), JResTestItem)
		expect_equal(copy.links.get_typed_value_script(), JResTestItem)
		expect_equal(copy.items.size(), 4)
		expect_null(copy.items[1])
		expect_true(is_same(copy.items[0], copy.items[3]))
		expect_true(is_same(copy, copy.items[2]))
		expect_true(is_same(copy.items[0], copy.links[&"same"]))
		var embedded := copy.items[0]
		expect_true(is_same(copy, embedded.links[&"parent"]))
		expect_true(is_same(embedded, embedded.links[&"self"]))
		expect_equal(JRes.stringify(copy, profile), FileAccess.get_file_as_string(file))
		var root_ref := weakref(copy) as WeakRef
		var leaf_ref := weakref(embedded) as WeakRef
		embedded.links.clear()
		copy.items.clear()
		embedded = null
		copy = null
		expect_null(root_ref.get_ref())
		expect_null(leaf_ref.get_ref())
	expect_false(FileAccess.file_exists(file + ".uid"))
	expect_equal(DirAccess.remove_absolute(file), OK)


func test_disk_parent_with_temporary_child_linking_back_to_disk_parent() -> void:
	var original := _use_project_type()
	var path := _file("parent")
	expect_equal(ResourceSaver.save(JResTestItem.new(), path), OK)
	var root := ResourceLoader.load(path) as JResTestItem
	expect_not_null(root)
	if root:
		root.child = JResTestItem.new()
		root.child.child = root
		root.child.amount = 8
		root.items = [root.child]
		expect_equal(ResourceSaver.save(root), OK)
		root.child.child = null
		var record := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
		expect_equal(record.child.child, {"$ref": record["$id"]})
		expect_equal(record.items[0], {"$ref": record.child["$id"]})
		var copy := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResTestItem
		expect_not_null(copy)
		if copy and copy.child:
			expect_false(is_same(copy, root))
			expect_true(is_same(copy.child.child, copy))
			expect_true(is_same(copy.items[0], copy.child))
			expect_true(copy.child.resource_path.is_empty())
			expect_equal(copy.child.amount, 8)
			copy.child.child = null
	ProjectSettings.set_setting("jres/types", original)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_two_disk_files_referencing_each_other_load_from_either_end() -> void:
	var original := _use_project_type()
	var first := _file("left")
	var second := _file("right")
	expect_equal(ResourceSaver.save(JResTestItem.new(), first), OK)
	var a := ResourceLoader.load(first) as JResTestItem
	var fresh := JResTestItem.new()
	fresh.amount = 2
	fresh.child = a
	expect_equal(ResourceSaver.save(fresh, second), OK)
	var b := ResourceLoader.load(second) as JResTestItem
	expect_not_null(a)
	expect_not_null(b)
	if a and b:
		a.child = b
		a.items = [b, null]
		expect_equal(ResourceSaver.save(a), OK)
		var bundle := _file("bundled-cycle")
		expect_equal(ResourceSaver.save(a, bundle, ResourceSaver.FLAG_BUNDLE_RESOURCES), OK)
		var packed := ResourceLoader.load(bundle, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResTestItem
		expect_not_null(packed)
		if packed:
			expect_empty(packed.child.resource_path)
			expect_true(is_same(packed.child, packed.items[0]))
			expect_true(is_same(packed, packed.child.child))
			packed.child.child = null
		expect_equal(DirAccess.remove_absolute(bundle), OK)
		a.child = null
		a.items.clear()
		b.child = null
		fresh.child = null
		a = null
		b = null
		for path: String in [first, second]:
			var root := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResTestItem
			expect_not_null(root)
			if root and root.child:
				expect_true(is_same(root.child.child, root))
				expect_false(is_same(root.child, root))
				expect_equal(root.child.resource_path, second if path == first else first)
				expect_equal(root.amount + root.child.amount, 3)
				var left := root if path == first else root.child
				expect_true(is_same(left.items[0], left.child))
				expect_null(left.items[1])
				expect_equal(root.child_writes, 1)
				expect_equal(root.child.child_writes, 1)
				left.items.clear()
				root.child.child = null
		var cached := ResourceLoader.load(first) as JResTestItem
		var peer := ResourceLoader.load(second) as JResTestItem
		expect_not_null(cached)
		expect_not_null(peer)
		if cached and peer:
			expect_true(is_same(cached.child, peer))
			expect_true(is_same(peer.child, cached))
			peer.child = null
	ProjectSettings.set_setting("jres/types", original)
	expect_equal(DirAccess.remove_absolute(first), OK)
	expect_equal(DirAccess.remove_absolute(second), OK)


func test_unresolved_and_duplicate_ids_still_fail_before_writing_fields() -> void:
	var rules := _rules()
	var item := JResTestItem.new()
	item.child = JResTestItem.new()
	var data := JRes.from_native(item, rules)
	data["$id"] = 1
	data.child["$id"] = 1
	data.child.child = {"$ref": 1}
	var report := JRes.Report.new()
	expect_null(JRes.to_native(data, JResTestItem, rules, report))
	expect_equal(report.path, "$.child")
	data.child["$id"] = 2
	data.items = [{"$ref": 3}]
	expect_null(JRes.to_native(data, JResTestItem, rules, report))
	expect_equal(report.path, "$.items[0]")
