class_name ZoneEnvironment
extends WorldEnvironment
## 目前區域的環境光與霧。走進亮度不同的區域時漸變，畫面才不會突然跳一下。

## 越大變得越快；1.5 約兩秒完成
const RATE: float = 1.5
const BLENDED: Array[StringName] = [&"background_color", &"ambient_light_color", &"ambient_light_energy", &"fog_light_color", &"fog_density"]

var _target: Environment


## 換世界時直接套用。
func snap(target: Environment) -> void:
	environment = target
	_target = null


func blend_to(target: Environment) -> void:
	_target = target


func advance(delta: float) -> void:
	if _target == null:
		return
	var weight: float = 1.0 - exp(-RATE * delta)
	for key: StringName in BLENDED:
		environment.set(key, lerp(environment.get(key), _target.get(key), weight))
