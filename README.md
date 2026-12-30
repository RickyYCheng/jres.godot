# JRes

JRes lets you create and edit typed Godot resources in the Inspector and keep them as UTF-8 JSON files with the `.jres` extension. Use the same resource classes and field list for project assets, save games, and mod data.

Requires Godot 4.8 Standard. The plugin uses GDScript and runs without an autoload, Vest, or any other plugin.

## Getting started

1. Copy `addons/jres` into your project and enable **JRes** in **Project Settings → Plugins**.
2. Define a resource with a global class name and a constructor that needs no arguments. The script can run without `@tool`.

```gdscript
class_name HitData
extends Resource

@export var power: int = 10
@export var offset: Vector2 = Vector2.ZERO
```

3. Open **Project → Tools → JRes Allowlist…**, select `HitData`, check `power` and `offset`, then click **Save to Project**.
4. In the FileSystem dock, create a new `HitData` resource and save it as `res://hit.jres`. Registered types default to `.jres`. The usual `.tres` and `.res` options remain available.
5. Double-click the file, change a value in the Inspector, and save it. Only checked fields go to disk. Other properties keep their usual Inspector behavior.

```gdscript
const HIT := preload("res://hit.jres")

func read_hit() -> HitData:
	return load("res://hit.jres") as HitData
```

Let the editor scan a fresh project once before running it from the command line. Godot 4.8 registers custom formats before loading the main scene. It parses the top-level `--script` entry earlier, so use `load()` in `SceneTree._initialize()` for that entry. Scene scripts can use both `load()` and `preload()`.

The allowlist is stored in `project.godot` under `[jres]`. After saving it, search for `jres` in **Project Settings → General** and select **Jres → Types** to inspect the dictionary. The checkbox dialog and `ProjectSettings.get_setting("jres/types", {})` use that same setting.

### Built-in resources

JRes has no required base class. Search for **CircleShape2D** in the allowlist and check **radius**. Create a CircleShape2D in the FileSystem dock, save it as `circle.jres`, change its radius in the Inspector, and save again. After reopening, `load("res://circle.jres") as CircleShape2D` returns the built-in resource with no attached script.

JRes discovers built-in types and their stored properties from Godot. Choose the fields to persist once per type. The internal Any-JSON handlers convert values using the declared property types. For a nested resource such as the gradient of a `GradientTexture1D`, also configure the fields of `Gradient`. A script that extends a built-in type can include both inherited and script-defined properties.

## Save games and external files

The same `jres/types` allowlist applies to every entry point. A new project allows no types until you configure them. The caller chooses the file and expected root type.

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

The direct API uses `FileAccess` for files. It never uses an external document's UID or path to open another resource. When saving a resource graph, these calls store the allowed values of nested resources in the document. No resource path or UID is needed.

| Call | Success | Failure |
| --- | --- | --- |
| `JRes.stringify(resource)` | JSON string | Empty string |
| `JRes.parse(text, expected)` | Resource | `null` |
| `JRes.from_native(resource)` | JSON-compatible Dictionary | Empty dictionary |
| `JRes.to_native(data, expected)` | Resource | `null` |
| `JRes.save(resource, path)` | `OK` | Godot error code |
| `JRes.load(path, expected)` | Resource | `null` |

Pass a script or a registered type ID as `expected`. Each call accepts two optional trailing arguments, `profile` and `report`. A `JRes.Report` records the error code, field path (such as `$.steps[2].power`), and message. Without a report, JRes logs conversion errors to Godot.

File writes use a temporary file in the same directory. JRes preserves the previous file during replacement and tries to restore it if the rename fails. This does not guarantee recovery after power loss.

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

JRes validates the document, references, types, and explicit rules before constructing resources. It sets fields in Godot property order, independently of JSON key order or the order in which you checked fields. Inspector range and enum hints do not impose extra validation.

Setters can clamp values, ignore writes, or update other fields. JRes assigns each field once and saves the values returned by the getters. For example, if a setter clamps 120 to 100, loading succeeds and the next save writes 100. Godot retains its own diagnostics.

- **Project files.** Drag an existing `.jres` into a compatible Inspector field and save the parent. Godot supplies the UID. JRes uses `ResourceUID.path_to_uid()`, which returns the project path for a file without a UID. Keep the `.jres.uid` sidecar with the file. No per-file registration is required.
- **Shared files.** Saving the parent only writes the parent. In the Inspector, open the resource field's drop-down menu and choose **Save** to write that file while staying on the parent. Choose **Edit** to inspect the shared resource on its own.
- **Embedded resources.** A resource without its own file is stored in its parent. Numeric `$id` and `$ref` markers preserve object identity across repeated and forward references.
- **Cycles.** JRes can restore a resource pointing to itself or back to another resource, including through typed collections and between files. The Inspector can prevent you from creating a cycle interactively. Break any strong cycles you own before releasing the last outside reference. Godot's reference counting cannot reclaim a group that keeps itself alive.

## Format and limits

`$version` identifies the JRes format and `$schema` identifies the application data version. Both default to 1. Each resource record contains `$type` and every allowed field. Unknown or missing fields, duplicate JSON keys, incompatible types, and unresolved references fail validation.

For versioned data, set `profile.version` and register `migrate_from(previous, callback)` for each upgrade. Each callback receives a copy of the old document and returns a dictionary with `$schema` incremented by one. Keep the root type and format version unchanged. The resulting document must pass validation.

- Values include booleans, integers, finite floats, strings, `StringName`, `NodePath`, Godot math types, packed arrays, arrays, and dictionaries. Math values use component arrays. Resource slots can be `null`.
- Packed byte, integer, and vector arrays use hexadecimal byte strings. Packed floats, colors, and strings use JSON arrays. Colors retain all four components.
- Typed collections retain their declared types, null slots, and dictionary insertion order. Dictionary keys can be strings, `StringName` values, or integers. Untyped collections accept plain data and string keys. Declare the element type for collections of resources.
- Integers outside the exact double-precision range and integers in untyped slots use a decimal string such as `{"$i64":"9223372036854775807"}`. Dictionary keys beginning with `$` gain an extra leading `$` on disk.
- Each operation defaults to 4 MiB, 32 levels, and 100,000 items. The maximum values of `max_bytes`, `max_depth`, and `max_items` are 16 MiB, 64 levels, and 500,000 items. Text counts its full UTF-8 size. Direct dictionaries count the bytes of their string keys and values.

## Trust boundaries

Trust the project settings, registered types, and callbacks. Enabling a field authorizes its getter and setter, including any side effects. For external data, choose fields whose setters can safely receive those values. JRes rejects scripts, scenes, shaders, GDExtensions, callables, signals, and RIDs as data. A document cannot register classes or choose a script to load.

Use Godot's native `load` and `preload` only for trusted project resources. Project file references resolve only to `.jres` files under `res://` and share the same validation rules and limits. Use `JRes.load` or `JRes.parse` for external data. Choose save locations in trusted application code. Do not let external data overwrite project scripts or settings. Files are plain text. Field filtering provides no encryption.

## Testing

Run the Vest suite from the repository root.

```sh
godot --headless --import
godot --headless --script res://tests/run.gd
```

To run one group, use `godot --headless --script res://tests/run.gd -- ownership`. The runner fails on script errors, missing tests, and failed assertions.

Run the standalone installation, file move, and loading checks with the same Godot executable. Add `-- --with-editor` to run the graphical checks on a desktop with a display.

```sh
godot --headless --script res://tools/verify.gd
godot --headless --script res://tools/verify.gd -- --with-editor
```

The runner uses temporary project copies and launches a fresh editor process for each graphical check. The graphical option opens real editor windows. Run it on a separate display or desktop when needed. Logs and captures go to `.artifacts`. The native setter and rejected load cases verify their expected engine errors separately.

## License and credits

JRes is MIT licensed, copyright 2026 RickyYCheng. Its private serialization code is adapted from Any-JSON 2.0.1, upstream commit `858ec3f`, with the original MIT notice for PhosXD and contributors. The development suite uses unmodified Vest 1.10.4 from commit `480ad18`.
