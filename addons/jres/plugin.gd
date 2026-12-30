@tool
extends EditorPlugin

const Inspector := preload("editor/inspector.gd")
const Config := preload("editor/config.gd")
const MENU := "JRes 白名单…"
const Loader := preload("format/loader.gd")
const Saver := preload("format/saver.gd")
var _config: Config
var _inspector: Inspector
var _bootstrap: Loader
var _saver: Saver


func _enter_tree() -> void:
	# A fresh editor may have no global class cache on its first filesystem scan.
	if "jres" not in ResourceLoader.get_recognized_extensions_for_type("Resource"):
		_bootstrap = Loader.new()
		ResourceLoader.add_resource_format_loader(_bootstrap)
	_install_saver()
	_config = Config.new()
	EditorInterface.get_base_control().add_child(_config)
	add_tool_menu_item(MENU, _config.open)
	_inspector = Inspector.new()
	add_inspector_plugin(_inspector)
	EditorInterface.get_resource_filesystem().script_classes_updated.connect(_classes_updated)


func _exit_tree() -> void:
	remove_inspector_plugin(_inspector)
	remove_tool_menu_item(MENU)
	_config.queue_free()
	EditorInterface.get_resource_filesystem().script_classes_updated.disconnect(_classes_updated)
	if _bootstrap != null:
		ResourceLoader.remove_resource_format_loader(_bootstrap)
		_bootstrap = null
	if _saver != null:
		ResourceSaver.remove_resource_format_saver(_saver)
		_saver = null


func _classes_updated() -> void:
	# The editor removes all script-based savers immediately after this signal.
	_bootstrap = null
	_saver = null
	_install_saver.call_deferred()


func _install_saver() -> void:
	if _saver == null and is_inside_tree():
		_saver = Saver.new()
		_saver.editor_priority = true
		ResourceSaver.add_resource_format_saver(_saver, true)
