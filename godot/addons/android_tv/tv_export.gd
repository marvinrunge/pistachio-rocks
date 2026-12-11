@tool
extends EditorExportPlugin
## Prepares the Android export (Gradle build) for Android TV, Google TV and
## Fire TV. Godot's preset option `package/show_in_android_tv` adds the TV
## launcher category; TVs also need:
## - the manifest to say that the app runs without a touch screen (Android
##   otherwise assumes it needs one, and TV stores hide it) and that TVs
##   (leanback) and gamepads are welcome but optional, so one APK fits phones,
##   tablets and TVs;
## - a banner, the 320 x 180 picture TV launchers show in their app rows,
##   made by `tools/make_store_art.gd`. Godot has no option for it, so it is
##   copied into the Gradle build template and named in its main manifest.

const BANNER := "res://platform/android/tv_banner.png"
const BUILD_DIR := "res://android/build"
const BANNER_RESOURCE := "res/drawable-xhdpi/tv_banner.png"
const MANIFEST := "src/main/AndroidManifest.xml"
const BANNER_ATTRIBUTE := "android:banner=\"@drawable/tv_banner\""
const FEATURES := """    <uses-feature android:name="android.hardware.touchscreen" android:required="false" />
    <uses-feature android:name="android.hardware.faketouch" android:required="false" />
    <uses-feature android:name="android.software.leanback" android:required="false" />
    <uses-feature android:name="android.hardware.gamepad" android:required="false" />"""


func _get_name() -> String:
	return "AndroidTV"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return FEATURES


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	if not features.has("android") or not get_option("gradle_build/use_gradle_build"):
		return
	var error := add_banner(ProjectSettings.globalize_path(BUILD_DIR), ProjectSettings.globalize_path(BANNER))
	if error != OK:
		push_error("Android TV: could not add the banner to the Android build template (%s)." % error_string(error))


## Copies the banner into the Gradle project in [param build_dir] and names it
## in the main manifest's <application> element. Safe to run again.
static func add_banner(build_dir: String, banner: String) -> Error:
	var manifest_path := build_dir.path_join(MANIFEST)
	if not FileAccess.file_exists(manifest_path):
		return ERR_FILE_NOT_FOUND
	var target := build_dir.path_join(BANNER_RESOURCE)
	var error := DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if error != OK:
		return error
	error = DirAccess.copy_absolute(banner, target)
	if error != OK:
		return error
	var manifest := FileAccess.get_file_as_string(manifest_path)
	if manifest.contains(BANNER_ATTRIBUTE):
		return OK
	var at := manifest.find("<application")
	if at < 0:
		return ERR_PARSE_ERROR
	at += "<application".length()
	manifest = manifest.substr(0, at) + "\n        " + BANNER_ATTRIBUTE + manifest.substr(at)
	var file := FileAccess.open(manifest_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(manifest)
	return OK
