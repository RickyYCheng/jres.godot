<p align="center">
  <img src=".github/banner.png" width="640" alt="jres.godot. Resource = JSON. A resource in the Inspector and its saved JSON data.">
</p>

<h1 align="center">jres.godot</h1>

jres.godot lets you **load Godot resources safely** and **serialize them as JSON**. Edit game data in the Inspector and use the same resource types for **save games** and mod settings. The plugin reads and writes only the types and fields you allow. External data cannot instruct it to load scripts or open other files.

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#project-resources">Project resources</a> ·
  <a href="#json-serialization">JSON serialization</a> ·
  <a href="#save-games-and-mods">Save games and mods</a> ·
  <a href="#security">Security</a>
</p>

## Installation

Requires Godot 4.8 Standard.

1. Search for **jres.godot** in the **Godot Asset Library** or **Godot Asset Store** and install it. For a manual installation, copy `addons/jres` into your project.
2. Enable **JRes** in **Project Settings → Plugins**.

## Project resources

Create a resource with a global class name and a constructor that needs no arguments. You can use a regular `Resource` script without `@tool`.

```gdscript
class_name HitData
extends Resource

@export var power: int = 10
@export var offset: Vector2 = Vector2.ZERO
```

1. Open **Project → Tools → JRes Allowlist…**, select `HitData`, check `power` and `offset`, then click **Save to Project**.
2. In the FileSystem dock, create a new `HitData` resource and save it as `res://hit.jres`. Registered types default to `.jres`. The usual `.tres` and `.res` options remain available.
3. Double-click the file, change a value in the Inspector, and save it. Only checked fields go to disk.

Load trusted project files with Godot's usual `preload()` or `load()` calls.

```gdscript
const HIT := preload("res://hit.jres")

func read_hit() -> HitData:
	return load("res://hit.jres") as HitData
```

To inspect the saved allowlist, search for `jres` in **Project Settings → General** and select **Jres → Types**. In code, read the same setting with `ProjectSettings.get_setting("jres/types", {})`.

### Built-in resources

You can use built-in resources without a custom base class. Search for **CircleShape2D** in the allowlist and check **radius**. Create a CircleShape2D in the FileSystem dock, save it as `circle.jres`, change its radius in the Inspector, and save again. After reopening, `load("res://circle.jres") as CircleShape2D` returns the built-in resource with no attached script.

Choose fields once per type. For a nested resource such as the gradient of a `GradientTexture1D`, also configure the fields of `Gradient`.

### Inheritance

Select a concrete class in **JRes Allowlist…**. Fields are grouped by the class that declares them, starting with the selected class and continuing up the inheritance chain. Check the fields you want to save. **Project Settings → General → Jres → Types** stores them together under the selected class. Each subclass has its own permissions.

Godot controls Inspector visibility. An inherited `@export` field stays visible even when unchecked. An `@export_storage` field can be saved without appearing in the Inspector.

Fields, arrays, and dictionaries can use an abstract base type. For example, an `Array[Shape2D]` can hold registered circles and rectangles. Register `CircleShape2D` and `RectangleShape2D` with their own fields. The abstract `Shape2D` needs no entry. The same applies to `@abstract` scripts.

Give script types used in field declarations a `class_name` so JRes can check them before construction. Godot can report an inner class as just `Resource`. For a single field, JRes can then enforce only that base type and the allowlist. Typed arrays and dictionaries also expose the actual element script on the instance. JRes checks it before assigning fields, when approved constructors may already have run.

## JSON serialization

Use `JRes.stringify()` to turn a resource into JSON text. Pass the expected resource type to `JRes.parse()` to restore it. Both calls work in memory.

```gdscript
func copy_hit(hit: HitData) -> HitData:
	var text := JRes.stringify(hit)
	if text.is_empty():
		return null
	return JRes.parse(text, HitData) as HitData
```

## Save games and mods

Use `JRes.save()` and `JRes.load()` for save slots and external mod settings. Your game chooses the file and the expected type. The same allowlist applies to every entry point by default.

```gdscript
func save_hit(hit: HitData) -> Error:
	return JRes.save(hit, "user://hit.jres")

func load_hit() -> HitData:
	var report := JRes.Report.new()
	var hit := JRes.load("user://hit.jres", HitData, null, report) as HitData
	if report.error != OK:
		push_warning(str(report))
	return hit
```

Saving in the editor and at runtime follows Godot's standard `FileAccess` behavior. A serialization error leaves the destination file untouched.

Each save includes the allowed fields of nested resources. Loading a save never follows references to other files.

| Call | Success | Failure |
| --- | --- | --- |
| `JRes.stringify(resource)` | JSON string | Empty string |
| `JRes.parse(text, expected)` | Resource | `null` |
| `JRes.from_native(resource)` | JSON-compatible Dictionary | Empty dictionary |
| `JRes.to_native(data, expected)` | Resource | `null` |
| `JRes.save(resource, path)` | `OK` | Godot error code |
| `JRes.load(path, expected)` | Resource | `null` |

For `expected`, pass the exact registered script or type ID of the root resource. When loading a project file through Godot's `ResourceLoader`, you can use a base class as a type hint.

Each call accepts two optional trailing arguments, `profile` and `report`. A `JRes.Report` records the error code, field path (such as `$.steps[2].power`), and message. Without a report, the plugin logs conversion errors to Godot.

## Optional rules

Pass a `JRes.Profile` when a particular use needs its own permissions or validation. It replaces the default rules for that call.

```gdscript
func read_mod(text: String) -> HitData:
	var rules := JRes.Profile.new()
	if not rules.allow_type(HitData, ["power"], &"hit"):
		return null
	rules.validate_field(&"hit", "power", func(value: Variant) -> bool:
		return (value is int or value is float) and value >= 0 and value <= 100)
	return JRes.parse(text, HitData, rules) as HitData
```

This profile accepts a record with just the `power` field.

```json
{
	"$version": 1,
	"$schema": 1,
	"$type": "hit",
	"power": 42
}
```

- `allow_type(script, fields, id)` registers the exact script. The default ID is the global class name. Register each subclass separately. A base class field accepts compatible registered subclasses.
- `allow_builtin(type, fields)` registers an instantiable built-in resource by name. For example, `rules.allow_builtin(&"CircleShape2D", ["radius"])` uses `&"CircleShape2D"` as the expected ID. Empty field lists are invalid.
- `validate_field(id, field, check)` and `validate_with(id, check)` validate fields and records in both directions. Each callback receives a copy of the JSON representation, including reference markers, and returns a boolean.
- `allow_reference(id, resource)` optionally binds an ID to an existing object supplied by the caller. It never opens a file.
- Invalid or duplicate registrations invalidate a profile. Check `is_valid()` and finish configuration before conversion.

## Properties and references

The plugin validates the document, references, types, and explicit rules before constructing resources. It sets fields in Godot property order, independently of JSON key order or the order in which you checked fields. Inspector range and enum hints do not impose extra validation.

Setters can clamp values, ignore writes, or update other fields. The plugin assigns each field once and saves the values returned by the getters. For example, if a setter clamps 120 to 100, loading succeeds and the next save writes 100. Godot retains its own diagnostics.

- **Project files.** Drag a `.jres` file into a compatible Inspector field and save the parent. Godot keeps the link when you move or rename the file in the FileSystem dock.
- **Shared files.** Saving the parent stores a reference without reading or rewriting the shared file. In the Inspector, open the resource field's drop-down menu and choose **Save** to write that file while staying on the parent. Choose **Edit** to inspect the shared resource on its own.
- **Bundled files.** Pass `ResourceSaver.FLAG_BUNDLE_RESOURCES` to `ResourceSaver.save()` to embed the current values of linked resources. The original files stay separate and unchanged.
- **Embedded resources.** A resource without its own file is stored in its parent. Numeric `$id` and `$ref` markers preserve object identity across repeated and forward references.
- **Cycles.** The plugin can restore a resource pointing to itself or back to another resource, including through typed collections and between files. The Inspector can prevent you from creating a cycle interactively. Break any strong cycles you own before releasing the last outside reference. Godot's reference counting cannot reclaim a group that keeps itself alive.

## Format and limits

`$version` identifies the `.jres` format and `$schema` identifies the application data version. Both default to 1. Each resource record contains `$type` and every allowed field. Unknown or missing fields, duplicate JSON keys, incompatible types, and unresolved references fail validation.

For versioned data, set `profile.version` and register `migrate_from(previous, callback)` for each upgrade. Each callback receives a copy of the old document and returns a dictionary with `$schema` incremented by one. Keep the root type and format version unchanged. The resulting document must pass validation.

- Values include booleans, integers, finite floats, strings, `StringName`, `NodePath`, Godot math types, packed arrays, arrays, and dictionaries. Math values use component arrays. Resource slots can be `null`.
- JSON strings and keys cannot contain unpaired UTF-16 surrogates or the null character (`\u0000`). Godot would replace the null character with U+FFFD. An escaped backslash in `\\u0000` preserves the literal text.
- JSON text uses Godot's full-precision float formatting. Parsing can round the last digits or turn extremely small values into zero.
- Packed byte, integer, and vector arrays use hexadecimal byte strings. Packed floats, colors, and strings use JSON arrays. Colors retain all four components.
- Typed collections retain their declared types, null slots, and dictionary insertion order. Dictionary keys can be strings, `StringName` values, or integers. Untyped collections accept plain data and string keys. Declare the element type for collections of resources.
- Integers outside the exact double-precision range and integers in untyped slots use a decimal string such as `{"$i64":"9223372036854775807"}`. Dictionary keys beginning with `$` gain an extra leading `$` on disk.
- Each operation defaults to 4 MiB, 32 levels, and 100,000 items. The maximum values of `max_bytes`, `max_depth`, and `max_items` are 16 MiB, 64 levels, and 500,000 items. Text counts its full UTF-8 size. Direct dictionaries count the bytes of their string keys and values.

## Security

The allowlist starts empty. JRes checks the entire document, including nested resources and references, against the allowlist and the property metadata Godot exposes before constructing resources. It rejects unexpected types, extra fields, and missing required fields.

Trust the project settings, registered types, and callbacks. Enabling a field authorizes its getter and setter, including any side effects. For external data, choose fields whose setters can safely receive those values. The plugin rejects scripts, scenes, shaders, GDExtensions, callables, signals, and RIDs as data. A document cannot register classes or choose a script to load.

Use Godot's native `load` and `preload` only for trusted project resources. Project file references resolve only to `.jres` files under `res://` and share the same validation rules and limits. Use `JRes.load` or `JRes.parse` for external data. Choose save locations in trusted application code. Do not let external data overwrite project scripts or settings. Files are plain text. Field filtering provides no encryption.

## Testing

For command-line use, let the editor scan the project once. Godot 4.8 parses a `--script` entry before registering custom resource formats. In that entry script, call `load()` from `SceneTree._initialize()` instead of using a top-level `preload()`.

Run the tests from the repository root.

```sh
godot --headless --import
godot --headless --script res://tests/run.gd
```

To run one group, use `godot --headless --script res://tests/run.gd -- ownership`. The runner fails on script errors, missing tests, and failed assertions.

The verification runner tests a standalone installation in a project that declares its own `Report`, `Profile`, and other common class names. It also checks file moves and loading. Add `-- --with-editor` to run the graphical checks on a desktop with a display.

```sh
godot --headless --script res://tools/verify.gd
godot --headless --script res://tools/verify.gd -- --with-editor
```

The runner uses temporary project copies and launches a fresh editor process for each graphical check. The graphical option opens real editor windows. Run it on a separate display or desktop when needed. Logs and captures go to `.artifacts`. The native setter and rejected load cases verify their expected engine errors separately.

## License and credits

jres.godot is MIT licensed, copyright 2026 RickyYCheng. Its serialization code is adapted from Any-JSON 2.0.1, upstream commit `858ec3f`, with the original MIT notice for PhosXD and contributors.
