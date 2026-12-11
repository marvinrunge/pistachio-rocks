@tool
extends EditorPlugin
## Registers [code]tv_export.gd[/code], which prepares the Android export for TVs.

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = preload("tv_export.gd").new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
