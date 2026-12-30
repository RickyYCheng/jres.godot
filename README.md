# JRes

JRes 让 Godot 直接读写以 JSON 保存的强类型 Resource。新建、编辑和保存都在 Godot 编辑器内完成。一个资源只需要一份 `.jres` 源文件，可以配合 Godot 生成的 `.jres.uid` 移动和重命名。

使用 Godot 4.8 标准版。插件使用 GDScript，运行时无需 Vest、Autoload 或其他插件。

## 安装与新建

1. 将 `addons/jres` 复制到项目同名目录，在「项目设置 → 插件」启用 **JRes**。
2. 创建一个可无参实例化的 Resource 脚本。编辑器登记自定义类型时使用 `class_name`，无需 `@tool`。

```gdscript
class_name HitData
extends Resource

@export var power: int = 10
@export var offset: Vector2 = Vector2.ZERO
```

3. 打开「项目 → 工具 → JRes 白名单…」，选择「工程资源」和 `HitData`，勾选 `power`、`offset` 并保存到项目。
4. 在文件系统中新建资源并选择 `HitData`。默认扩展名为 `.jres`，仍可选择 `.tres` 或 `.res`。将文件保存为 `res://hit.jres`。
5. 双击文件，在 Inspector 改值并保存。未登记字段仍按 Godot 自己的规则显示，但不会写入文件。

```gdscript
const HIT := preload("res://hit.jres")

func read_hit() -> HitData:
	return load("res://hit.jres") as HitData
```

Godot 在加载主场景前按全局类名注册格式脚本。首次使用命令行运行新项目时，先让编辑器扫描一次项目。原生加载依赖项目中已保存的白名单，无需在游戏启动脚本中登记。

## 存档和外部数据

工程资源与外部数据的授权分开保存。若直接使用默认接口，需要在「JRes 白名单… → 外部数据」单独登记 `HitData` 和允许读写的字段。默认不允许任何类型。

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

所有直接接口都可在最后传入 `profile` 和 `report`。省略或传入 `null` 配置时只使用「外部数据」权限。读取时需由调用方提供预期的脚本类型或已登记的类型 ID。

| 接口 | 成功结果 | 失败结果 |
| --- | --- | --- |
| `JRes.stringify(resource)` | JSON 字符串 | 空字符串 |
| `JRes.parse(text, expected)` | Resource | `null` |
| `JRes.from_native(resource)` | JSON 兼容的 Dictionary | 空字典 |
| `JRes.to_native(data, expected)` | Resource | `null` |
| `JRes.save(resource, path)` | `OK` | Godot 错误码 |
| `JRes.load(path, expected)` | Resource | `null` |

`JRes.Report` 保存本次操作的 `error`、`path` 和 `message`。字段位置形如 `$.steps[2].power`。未传入报告时，转换错误输出到 Godot 的错误日志。文件接口使用 FileAccess，先完成转换并写入同目录临时文件，再替换目标。Windows 下替换前保留原文件，替换失败会尝试恢复。不提供断电事务保证。

### 为不同用途单独配置

```gdscript
func read_mod(text: String) -> HitData:
	var rules := JRes.Profile.new()
	if not rules.allow_type(HitData, ["power"], &"hit"):
		return null
	rules.validate_field(&"hit", "power", func(value: Variant) -> bool:
		return (value is int or value is float) and value >= 0 and value <= 100)
	return JRes.parse(text, HitData, rules) as HitData
```

上述配置仅授权 `power`，允许的文档可以写成

```json
{
	"$version": 1,
	"$schema": 1,
	"$type": "hit",
	"power": 42
}
```

- `allow_type(script, fields, id)` 按确切脚本登记。省略 ID 时使用全局类名。子类需要单独登记，基类字段可接收已登记的兼容子类。
- `allow_builtin(type, fields)` 登记支持的内置资源。读取时使用类型名作为预期 ID。内置候选类型为 Gradient、CircleShape2D、RectangleShape2D、SphereShape3D 和 BoxShape3D。
- `validate_field(id, field, check)` 和 `validate_with(id, check)` 分别检查单个字段和整个记录。回调收到 JSON 表示的值或记录副本，必须返回布尔值。读写两侧均执行。字段中的引用仍是引用标记。
- `allow_reference(id, resource)` 将 ID 绑定到调用方提供的已登记实例。外部数据不能通过这个 ID 要求插件从磁盘打开文件。
- 无效或重复的类型登记会使这份配置失效。可通过 `is_valid()` 检查。完成配置后再使用，不在转换过程中修改规则。

## 属性与引用

JRes 先校验结构、授权、类型、引用和调用方提供的规则，再按 Godot 的属性列表顺序赋值。白名单勾选顺序和 JSON 对象键顺序不决定 setter 顺序。范围、枚举等 Inspector 提示不会自动变成校验规则。

setter 可以截断、忽略输入或联动修改其他字段。加载后取得的是 Resource 最终保留的值，保存时读取当前属性。插件不会重放赋值或通过比较输入和输出判定成败。Godot 自己报告的属性错误仍由引擎处理。如果业务需要在构造对象前拒绝某些数据，应主动配置校验规则。

- 内嵌资源随所属文件保存。重复引用使用文件内的数字 `$id` 和 `$ref`，支持先引用后定义。指向同一资源的多个位置读回后仍指向同一个实例。循环引用会被拒绝。
- 独立文件先保存为工程内的 `.jres`，再通过「跨文件引用」登记一个 ID，例如 `effects.spark`。工程设置记录 UID，父文件只写 `{"$ref":"effects.spark"}`。使用 Godot 移动文件或同时移动对应的 `.uid`。
- 保存父文件只写父文件。修改共享资源后，通过 Inspector 的「编辑 文件名」切到该资源再保存。未登记的独立文件不会自动变成内嵌副本。
- 工程登记保存在 `project.godot` 的 `jres/types`、`jres/references`，外部默认登记保存在 `jres/external_types`。修改权限后，已缓存的对象仍遵循 Godot 的缓存生命周期。

## 格式与限制

文件是 UTF-8 JSON。`$version` 是 JRes 格式版本，`$schema` 是应用数据版本，当前默认均为 1。每条资源记录包含 `$type` 及已登记的全部字段。缺失字段、额外字段、重复 JSON 键、未知引用和不兼容的类型均会被拒绝。

直接接口可设置 `profile.version` 并使用 `migrate_from(previous, callback)` 登记升级函数。每次接收旧版 JSON 字典的副本，返回 `$schema` 加一的新字典。不得改变根类型或格式版本。迁移后的完整文档仍需经过本次配置的校验。

- 支持布尔、整数、有限浮点数、字符串、StringName、NodePath、Godot 数学类型、Packed 数组、数组和字典。数学类型按分量写入数组。资源槽位可以为 `null`。
- 强类型容器按属性声明恢复，保留数组空位和字典插入顺序。字典键支持 String、StringName 和整数。无类型字典使用字符串键，无类型值限于纯数据。嵌套资源请声明对应的 Resource 类型。
- 超出 JSON 双精度安全整数范围的数值和无类型槽位中的整数使用 `{"$i64":"整数的十进制文本"}`。业务字典中以 `$` 开头的键在文件里额外加一个 `$` 以区分格式标记。
- 默认每次转换限制为 4 MiB、32 层、100000 项。可通过 `max_bytes`、`max_depth`、`max_items` 调整，上限分别为 16 MiB、64 层、500000 项。直接传入字典时字节预算按键和值的字符串内容计算，文本另计完整 UTF-8 大小。

## 信任范围

项目代码、项目设置、类型实现及回调必须可信。项目提供脚本，文档只提供已授权的数据。禁止把 Script、Callable、Signal、RID 或任意对象作为数据还原。JRes 不会根据文档里的字符串加载脚本。允许使用某个自定义类型意味着允许其构造函数和属性访问器按正常方式执行。

原生 `load` 和 `preload` 只用于可信工程路径。外部配置和存档使用 `JRes.load` 或 `JRes.parse` 并传入预期类型。文件位置由应用选择。不要把用户提供的路径直接传给 Godot 的资源加载接口，也不要允许外部文件覆盖工程脚本或项目设置。插件的检查范围限于 JRes 格式和接口，不能限制其他插件、原生资源格式或游戏代码的行为。文件为明文，字段白名单不会加密数据。

## 开发验证

无界面运行 Vest

```sh
godot --headless --import
godot --headless --script res://tests/run.gd
```

运行一组测试例如 `godot --headless --script res://tests/run.gd -- ownership`。测试运行器会检查用例数量、脚本错误和通过状态。

在 PowerShell 7 中运行独立安装、UID 移动、原生加载拒绝和编辑器测试

```powershell
./tools/verify.ps1 -Godot "C:\path\to\godot.exe" -Editor
```

省略 `-Editor` 可只运行无界面验证。图形验证使用独立的 Windows 桌面，通过 Godot 编辑器内部控件新建、修改、保存，启动新进程重新打开。测试副本使用独立目录，日志和截图保存在 `.artifacts`。属性拒写和加载拒绝用例各自核对预期的引擎错误。负尺寸矩形用例对照直接赋值与 JRes 读取，两边应各保留一次相同的 Godot 报错，并得到相同的属性值和保存结果。

## 依赖与来源

插件内部重写了 Any-JSON 2.0.1 的转换逻辑，参考上游提交 `858ec3f`，保留 PhosXD 与贡献者的 MIT 许可。JRes 使用自己的文件格式和 API。Vest 1.10.4 仅用于开发测试，取自原版提交 `480ad18`。
