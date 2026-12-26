class_name WaterMemory
extends RefCounted


## Exact exposure since the last pour. Keep the lifetime and place totals
## intact so rewatering can change a recipe without erasing a plant's history.
var seconds: float = -1.0
var moisture_seconds: float = 0.0
var submerged_seconds: float = 0.0


func begin() -> void:
	seconds = 0.0
	moisture_seconds = 0.0
	submerged_seconds = 0.0


func add(duration: float, moisture: float, submerged: float) -> void:
	if seconds < 0.0:
		return
	seconds += duration
	moisture_seconds += moisture
	submerged_seconds += submerged


func moisture(current: float, historical: float, tuning: MvpTuning) -> float:
	if seconds < 0.0:
		return historical
	if seconds == 0.0:
		return current
	return lerpf(moisture_seconds / seconds, current, tuning.current_moisture_share)


func to_dict() -> Dictionary:
	return {
		"seconds": seconds,
		"moisture": moisture_seconds,
		"submerged": submerged_seconds,
	}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in ["seconds", "moisture", "submerged"]:
		var value: Variant = data.get(key, -1 if key == "seconds" else 0)
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	seconds = float(data.get("seconds", -1))
	moisture_seconds = float(data.get("moisture", 0))
	submerged_seconds = float(data.get("submerged", 0))
	return (
		(seconds == -1.0 or seconds >= 0.0)
		and moisture_seconds >= 0.0 and moisture_seconds <= maxf(seconds, 0.0) + 0.001
		and submerged_seconds >= 0.0 and submerged_seconds <= maxf(seconds, 0.0) + 0.001
	)
