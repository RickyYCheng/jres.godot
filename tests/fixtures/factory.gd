# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends RefCounted

const HIT := ["power", "offset"]
const COMBO := ["title", "embedded", "repeat_hit", "shared_hit", "steps", "variants", "enabled"]
const VALUES := ["mode", "number", "speed", "label", "point", "tint", "transform", "bytes", "ids",
	"vectors", "strings", "labels", "counts", "raw", "options", "anything"]


static func rules() -> JRes.Profile:
	var profile := JRes.Profile.new()
	profile.allow_type(JResHit, HIT)
	profile.allow_type(JResCombo, COMBO)
	profile.allow_type(JResTestMeter, ["hit", "charge"])
	profile.validate_field(&"JResHit", "power", func(value: Variant) -> bool:
		return (value is int or value is float) and value >= 0 and value <= 1000)
	profile.validate_field(&"JResTestMeter", "charge", func(value: Variant) -> bool:
		return (value is int or value is float) and value >= 0 and value <= 100)
	return profile


static func hit(power: int = 37) -> JResHit:
	var item := JResHit.new()
	item.power = power
	item.offset = Vector2(-1.25, 4)
	return item


static func combo(shared: JResHit = null) -> JResCombo:
	var item := JResCombo.new()
	item.title = "星光 \"One\"\n🎯"
	item.embedded = hit()
	item.repeat_hit = item.embedded
	item.shared_hit = shared
	item.steps = [item.embedded, null, hit(19), item.embedded]
	item.variants = {&"normal": item.embedded, &"empty": null}
	return item


static func meter_data() -> Dictionary:
	return {
		"$version": 1, "$schema": 1, "$type": "JResTestMeter", "charge": 15,
		"hit": {"$type": "JResHit", "power": 37, "offset": [-1.25, 4]},
	}
