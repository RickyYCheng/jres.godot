# jres.godot

JRes saves Godot resources as JSON. Edit `.jres` files in the Inspector and use the same resource types for saves and mod settings. JRes reads and writes only the types and fields you allow.

## Try it in the editor

1. Keep the plugin in `res://addons/jres` and enable **JRes** in **Project Settings → Plugins**.
2. Open **Project → Tools → JRes Allowlist…**. Select **CircleShape2D**, check **radius**, and click **Save to Project**.
3. In the FileSystem dock, create a **CircleShape2D** and save it as `res://circle.jres`. Change the radius in the Inspector, save, and reopen the file.

You can also allow a custom `Resource` with a global class name and a constructor that takes no required arguments. Select fields for each concrete type, including nested resources.

## Project resources and saves

Use Godot's `load()` or `preload()` for trusted project resources. For external files, choose the path and expected type in your own code. `JRes.load()` never follows links to other files.

```gdscript
const CIRCLE := preload("res://circle.jres")

func save_circle() -> Error:
	return JRes.save(CIRCLE, "user://circle.jres")

func load_circle() -> CircleShape2D:
	var report := JRes.Report.new()
	var circle := JRes.load("user://circle.jres", &"CircleShape2D", null, report) as CircleShape2D
	if report.error != OK:
		push_warning(str(report))
	return circle
```

For in-memory JSON, use `JRes.stringify()` and `JRes.parse()`. Pass a `JRes.Profile` to restrict fields or validate values for a particular source. Only allow trusted types and properties whose setters can safely receive the data.

JRes and its adaptation of Any-JSON are MIT licensed. The notices are in `LICENSE` and `a2j/LICENSE.txt`.
