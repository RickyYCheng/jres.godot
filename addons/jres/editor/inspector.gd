@tool
extends EditorInspectorPlugin

const Settings := preload("../settings.gd")
const Storage := preload("../storage.gd")


func _can_handle(object: Object) -> bool:
	return object is Resource and Storage.project_path(object.resource_path)


func _parse_begin(object: Object) -> void:
	var profile := Settings.profile(true)
	var definition := profile._definition(object)
	if definition == null:
		return
	var external := {}
	for name in definition.fields:
		if definition.fields[name].kind in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
			_collect(object.get(name), external)
	if external.is_empty():
		return
	var panel := VBoxContainer.new()
	var label := Label.new()
	label.text = "共享资源需打开后单独保存"
	panel.add_child(label)
	for path: String in external:
		var button := Button.new()
		button.text = "编辑 " + path.get_file()
		button.tooltip_text = path
		button.pressed.connect(EditorInterface.edit_resource.bind(external[path]))
		panel.add_child(button)
	add_custom_control(panel)


static func _collect(value: Variant, links: Dictionary) -> void:
	if value is Resource and Storage.project_path(value.resource_path):
		links[value.resource_path] = value
	elif value is Array:
		for item: Variant in value:
			if item is Resource and Storage.project_path(item.resource_path):
				links[item.resource_path] = item
	elif value is Dictionary:
		_collect(value.values(), links)
