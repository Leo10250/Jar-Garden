class_name GameState
extends RefCounted


const SCHEMA_VERSION: int = 6
const WELCOME_RECIPE := &"first_dew"
const DEFAULT_JAR_ID: StringName = &"default_glass"
const DEFAULT_ENVIRONMENT_ID: StringName = &"forest"
const MINIMUM_RECOVERY_PLANTS: int = 2
const USE_SYSTEM_TIMEZONE_BIAS: int = 2147483647
const MIN_TIMEZONE_BIAS_MINUTES: int = -1440
const MAX_TIMEZONE_BIAS_MINUTES: int = 1440
const INITIAL_PLANT_CENTERS: Array[Vector2] = [
	Vector2(0.19, 0.32),
	Vector2(0.46, 0.52),
	Vector2(0.77, 0.34),
	Vector2(0.26, 0.78),
	Vector2(0.68, 0.76),
]
const RECOVERY_PLANT_CENTERS: Array[Vector2] = [
	Vector2(0.34, 0.76),
	Vector2(0.66, 0.76),
	Vector2(0.50, 0.62),
	Vector2(0.22, 0.58),
	Vector2(0.78, 0.58),
]

var last_simulated_unix_seconds: int = 0
var simulation_timezone_bias_minutes: int = 0
var next_plant_sequence: int = 1
var rng_state: int = 1
var plants: Array[PlantState] = []
var water_level: float = 0.0
## Inactive gardens can earn coins during catch-up. Both slots must see them
## before a purchase, a switch or a save, even if discoveries are reordered.
var _wallet := {"coins": 0}
var coins: int:
	get: return _wallet.coins
	set(value): _wallet.coins = value
var journey: Array[StringName] = []
var photographed_variant_ids: Array[StringName] = []
var discovered_variant_ids: Array[StringName] = []
var active_jar_id: StringName = DEFAULT_JAR_ID
var owned_jar_ids: Array[StringName] = [DEFAULT_JAR_ID]
var active_environment_id: StringName = DEFAULT_ENVIRONMENT_ID
var owned_environment_ids: Array[StringName] = [DEFAULT_ENVIRONMENT_ID]
var next_spawn_unix_seconds: int = 0
var reproduction_pair_progress: Dictionary = {}
var first_arrival_pending: bool = false
var second_arrival_pending := false
var welcome_pending := false
var first_pair_pending := false
var met_friend := false
var moved_friend := false
var dew_available := false
var water_memory := WaterMemory.new()
var decoration: int = 0
var pinned_variant_id: StringName = &""
var sanctuary: Array[PlantState] = []
var ancestors: Array[PlantState] = []
var arrival_ids: Array[String] = []
var discovery_ids: Array[StringName] = []
var grew_up: int = 0
var grew_old: int = 0

## One active slot owns the save. The other has its own clock, ecology and
## journal. Both contribute to a single collection and share all purchases.
var garden_number: int = 1
var other_garden: GameState
var sound_enabled: bool = true
var discovered_trait_ids: Array[StringName] = []
## Jar-wide history for the currently selected environment. Plants retain
## their own lifetime counters when this segment resets.
var cultivation_environment_id: StringName = DEFAULT_ENVIRONMENT_ID
var cultivation_segment_started_at_unix_seconds: int = 0
var cultivation_sunlight_seconds: float = 0.0
var cultivation_moonlight_seconds: float = 0.0
var cultivation_direct_water_exposure: float = 0.0
var cultivation_water_level_seconds: float = 0.0
var cultivation_extreme_water_seconds: float = 0.0


static func create_new(
	now_unix_seconds: int,
	tuning: MvpTuning = null,
	timezone_bias_minutes: int = USE_SYSTEM_TIMEZONE_BIAS,
	slot: int = 1,
) -> GameState:
	var effective_tuning := tuning if tuning != null else MvpTuning.new()
	var state := GameState.new()
	state.garden_number = slot
	state.last_simulated_unix_seconds = now_unix_seconds
	state.simulation_timezone_bias_minutes = _resolve_timezone_bias_minutes(timezone_bias_minutes)
	state.cultivation_environment_id = DEFAULT_ENVIRONMENT_ID
	state.cultivation_segment_started_at_unix_seconds = now_unix_seconds
	state.coins = effective_tuning.initial_coins
	var rng := RandomNumberGenerator.new()
	rng.seed = maxi(now_unix_seconds, 1) * 1103515245 + 12345 + slot - 1
	state.rng_state = rng.state
	for center in INITIAL_PLANT_CENTERS:
		state.spawn_plant_with_context(
			PlantState.BASE_VARIANT_ID,
			center,
			now_unix_seconds,
			effective_tuning,
			PlantState.SOURCE_INITIAL,
		)
	state.discover_variant(PlantState.BASE_VARIANT_ID)
	state.first_arrival_pending = effective_tuning.first_arrival_min_seconds > 0
	state.welcome_pending = slot == 1 and state.first_arrival_pending and effective_tuning.welcome_variant != &""
	state.first_pair_pending = slot == 1 and effective_tuning.welcome_pair_seconds > 0
	if state.first_arrival_pending:
		state.next_spawn_unix_seconds = now_unix_seconds + state.roll_int_range(
			effective_tuning.first_arrival_min_seconds,
			maxi(effective_tuning.first_arrival_min_seconds, effective_tuning.first_arrival_max_seconds),
		)
	else:
		state.schedule_next_spawn(now_unix_seconds, effective_tuning)
	return state


func add_plant(
	variant_id: StringName,
	position_normalized: Vector2,
	born_at_unix_seconds: int,
	tuning: MvpTuning,
) -> PlantState:
	# Kept as the backwards-compatible purchase path for the main controller.
	# Simulation births should call spawn_plant_with_context with an explicit
	# source and parent/recipe context.
	return spawn_plant_with_context(
		variant_id,
		position_normalized,
		born_at_unix_seconds,
		tuning,
		PlantState.SOURCE_PURCHASE,
	)


func spawn_plant_with_context(
	variant_id: StringName,
	position_normalized: Vector2,
	born_at_unix_seconds: int,
	tuning: MvpTuning,
	source: StringName,
	parent_instance_ids: Array[String] = [],
	parent_variant_ids: Array[StringName] = [],
	recipe_id: StringName = &"",
) -> PlantState:
	if cultivation_environment_id != active_environment_id:
		reset_cultivation_segment(active_environment_id, born_at_unix_seconds)
	var plant := PlantState.new()
	plant.instance_id = _allocate_instance_id()
	plant.variant_id = variant_id
	plant.born_at_unix_seconds = born_at_unix_seconds
	plant.position_normalized = position_normalized.clamp(Vector2.ZERO, Vector2.ONE)
	plant.birth_source = source if source in PlantState.VALID_BIRTH_SOURCES else PlantState.SOURCE_PURCHASE
	plant.birth_environment_id = active_environment_id
	var birth_snapshot := EnvironmentProvider.get_environment_with_timezone_bias(
		born_at_unix_seconds,
		"",
		tuning.day_start_hour,
		tuning.day_end_hour,
		simulation_timezone_bias_minutes,
	)
	plant.birth_light_state = birth_snapshot.light_state
	plant.birth_water_level = water_level
	plant.birth_recipe_id = recipe_id
	plant.parent_instance_ids.assign(parent_instance_ids)
	plant.parent_variant_ids.assign(parent_variant_ids)
	plant.cultivation_environment_id = active_environment_id
	plant.cultivation_segment_started_at_unix_seconds = born_at_unix_seconds
	plant.wetness = _get_initial_submersion(
		water_level,
		plant.position_normalized.y,
		tuning.plant_water_footprint_height,
	)
	plant.reproduction_limit = roll_int_range(
		tuning.reproduction_limit_min,
		maxi(tuning.reproduction_limit_max, tuning.reproduction_limit_min),
	)
	plants.append(plant)
	var discovered := discover_variant(variant_id)
	if welcome_pending and variant_id == tuning.welcome_variant:
		welcome_pending = false
	if source != PlantState.SOURCE_INITIAL:
		plant.water_memory.begin()
	if source in [PlantState.SOURCE_ENVIRONMENTAL, PlantState.SOURCE_REPRODUCTION]:
		arrival_ids.append(plant.instance_id)
		dew_available = true
		if discovered:
			discovery_ids.append(variant_id)
			coins += tuning.discovery_coins
		if recipe_id != &"" and recipe_id != WELCOME_RECIPE and plant.birth_light_state == PlantState.LIGHT_NIGHT:
			earn(&"night", tuning)
		if source == PlantState.SOURCE_REPRODUCTION:
			earn(&"family", tuning)
			for parent_id in parent_instance_ids:
				var parent := find_relative(parent_id)
				if parent != null and not parent.parent_instance_ids.is_empty():
					earn(&"grandchild", tuning)
					break
		if tuning.rare_trait_chance > 0.0 and roll_float() < tuning.rare_trait_chance:
			plant.trait_id = PlantState.TRAITS[roll_int_range(0, PlantState.TRAITS.size() - 1)]
			if plant.trait_id not in discovered_trait_ids:
				discovered_trait_ids.append(plant.trait_id)
	return plant


func remove_plant(instance_id: String, tuning: MvpTuning = null) -> bool:
	if not can_remove_plant(instance_id):
		return false
	var plant := find_plant(instance_id)
	if plant.reproduction_count > 0:
		ancestors.append(plant)
	_leave_jar(plant, tuning)
	_prune_ancestors()
	return true


func retire_plant(instance_id: String, tuning: MvpTuning) -> bool:
	var plant := find_plant(instance_id)
	if plant == null or is_ecology_anchor(plant):
		return false
	if plant.get_lifecycle_stage(tuning) != PlantState.LifecycleStage.OLD:
		return false
	sanctuary.append(plant)
	_leave_jar(plant, tuning)
	return true


func _leave_jar(plant: PlantState, tuning: MvpTuning) -> void:
	plants.erase(plant)
	arrival_ids.erase(plant.instance_id)
	_remove_pair_progress_for(plant.instance_id)
	ensure_minimum_recovery(tuning)


func find_relative(instance_id: String) -> PlantState:
	for group in [plants, sanctuary, ancestors]:
		for plant in group:
			if plant.instance_id == instance_id:
				return plant
	return null


## Sold parents stay in family trees only while someone still links to them.
func _prune_ancestors() -> void:
	var relatives: Dictionary = {}
	for plant in ancestors:
		relatives[plant.instance_id] = plant
	var pending: Array[PlantState] = plants + sanctuary
	var keep: Dictionary = {}
	while not pending.is_empty():
		var child: PlantState = pending.pop_back()
		for parent_id in child.parent_instance_ids:
			if relatives.has(parent_id) and not keep.has(parent_id):
				keep[parent_id] = true
				pending.append(relatives[parent_id])
	for index in range(ancestors.size() - 1, -1, -1):
		if not keep.has(ancestors[index].instance_id):
			ancestors.remove_at(index)


func has_news() -> bool:
	return grew_up + grew_old > 0 or not arrival_ids.is_empty() or not discovery_ids.is_empty()


func acknowledge_news() -> void:
	grew_up = 0
	grew_old = 0
	arrival_ids.clear()
	discovery_ids.clear()


func earn(goal: StringName, tuning: MvpTuning) -> int:
	if goal in journey or not tuning.journey_coins.has(goal):
		return 0
	journey.append(goal)
	journey.sort()
	var amount := maxi(tuning.journey_coins[goal], 0)
	coins += amount
	return amount


## Only a successfully saved photo counts. A full-jar picture can include
## multiple new varieties, but duplicates and repeat photos pay nothing extra.
func reward_photo(tuning: MvpTuning) -> int:
	var amount := earn(&"photo", tuning)
	for plant in plants:
		if plant.variant_id == PlantState.BASE_VARIANT_ID or plant.variant_id in photographed_variant_ids:
			continue
		photographed_variant_ids.append(plant.variant_id)
		coins += tuning.photo_variant_coins
		amount += tuning.photo_variant_coins
	return amount


func unlock_garden(tuning: MvpTuning) -> bool:
	if other_garden != null or discovered_variant_ids.size() < tuning.second_garden_discoveries:
		return false
	other_garden = create_new(last_simulated_unix_seconds, tuning, simulation_timezone_bias_minutes, 2)
	_share_collection(other_garden)
	return true


func _share_collection(target: GameState) -> void:
	target.discovered_variant_ids = discovered_variant_ids
	target.discovered_trait_ids = discovered_trait_ids
	target.owned_jar_ids = owned_jar_ids
	target.owned_environment_ids = owned_environment_ids
	target._wallet = _wallet
	target.journey = journey
	target.photographed_variant_ids = photographed_variant_ids
	target.sound_enabled = sound_enabled


## A long offline advance may simulate the later discovery first. Resolve only
## newly added entries by actual birth time, with garden one winning exact ties.
func order_new_discoveries(known_varieties: int, known_traits: int) -> void:
	if other_garden == null or (known_varieties == discovered_variant_ids.size()
			and known_traits == discovered_trait_ids.size()):
		return
	var varieties := discovered_variant_ids.slice(known_varieties)
	var traits := discovered_trait_ids.slice(known_traits)
	discovered_variant_ids.resize(known_varieties)
	discovered_trait_ids.resize(known_traits)
	for id in varieties:
		discovery_ids.erase(id)
		other_garden.discovery_ids.erase(id)
	var births := plants + other_garden.plants
	births.sort_custom(func(a: PlantState, b: PlantState) -> bool:
		if a.born_at_unix_seconds == b.born_at_unix_seconds:
			return a.instance_id.naturalnocasecmp_to(b.instance_id) < 0
		return a.born_at_unix_seconds < b.born_at_unix_seconds
	)
	for plant in births:
		if plant.variant_id in varieties and discover_variant(plant.variant_id):
			var garden := self if plant in plants else other_garden
			garden.discovery_ids.append(plant.variant_id)
		if plant.trait_id in traits and plant.trait_id not in discovered_trait_ids:
			discovered_trait_ids.append(plant.trait_id)


## Move the one owning reference. Slots never point at each other in a cycle.
func visit_other_garden() -> GameState:
	if other_garden == null:
		return self
	var destination := other_garden
	other_garden = null
	_share_collection(destination)
	destination.other_garden = self
	return destination


## Recovery-born plants are protected only while they form the last viable pair.
## UI can query this before presenting Sell/Delete; remove_plant enforces it.
func can_remove_plant(instance_id: String) -> bool:
	var plant := find_plant(instance_id)
	return can_sell_plant(plant)


## An ecology anchor is one of the free recovery plants currently required to
## keep the jar viable. Recovery plants stop being anchors once a third plant
## exists, but controllers must still award them zero sale value so the safety
## net cannot become a coin source.
func is_ecology_anchor(plant: PlantState) -> bool:
	return (
		plant != null
		and plant.birth_source == PlantState.SOURCE_RECOVERY
		and plants.size() <= MINIMUM_RECOVERY_PLANTS
	)


func can_sell_plant(plant: PlantState) -> bool:
	if plant == null or find_plant(plant.instance_id) != plant:
		return false
	return not plant.favorite and not is_ecology_anchor(plant)


func needs_minimum_recovery() -> bool:
	return plants.size() < MINIMUM_RECOVERY_PLANTS


## Immediately and deterministically restores a viable pair. The stable source
## marker plus can_remove_plant prevent repeatedly selling the free safety net.
func ensure_minimum_recovery(
	tuning: MvpTuning = null,
	event_unix_seconds: int = -1,
) -> Array[PlantState]:
	var spawned: Array[PlantState] = []
	if not needs_minimum_recovery():
		return spawned
	var effective_tuning := tuning if tuning != null else MvpTuning.new()
	var birth_time := event_unix_seconds
	if birth_time < 0:
		birth_time = last_simulated_unix_seconds
	while plants.size() < MINIMUM_RECOVERY_PLANTS:
		var plant := spawn_plant_with_context(
			PlantState.BASE_VARIANT_ID,
			_get_safest_recovery_position(),
			birth_time,
			effective_tuning,
			PlantState.SOURCE_RECOVERY,
		)
		spawned.append(plant)
	return spawned


func find_plant(instance_id: String) -> PlantState:
	for plant in plants:
		if plant.instance_id == instance_id:
			return plant
	return null


func discover_variant(variant_id: StringName) -> bool:
	if variant_id in discovered_variant_ids:
		return false
	discovered_variant_ids.append(variant_id)
	return true


func owns_jar(jar_id: StringName) -> bool:
	return jar_id in owned_jar_ids


func owns_environment(environment_id: StringName) -> bool:
	return environment_id in owned_environment_ids


func reset_cultivation_segment(
	environment_id: StringName,
	started_at_unix_seconds: int,
) -> void:
	var safe_environment := environment_id if not String(environment_id).is_empty() else DEFAULT_ENVIRONMENT_ID
	water_memory.begin()
	cultivation_environment_id = safe_environment
	cultivation_segment_started_at_unix_seconds = maxi(started_at_unix_seconds, 0)
	cultivation_sunlight_seconds = 0.0
	cultivation_moonlight_seconds = 0.0
	cultivation_direct_water_exposure = 0.0
	cultivation_water_level_seconds = 0.0
	cultivation_extreme_water_seconds = 0.0
	for plant in plants:
		plant.reset_cultivation_segment(safe_environment, started_at_unix_seconds)


func roll_float() -> float:
	var rng := _make_rng()
	var value := rng.randf()
	rng_state = rng.state
	return value


func roll_float_range(minimum: float, maximum: float) -> float:
	var rng := _make_rng()
	var value := rng.randf_range(minimum, maximum)
	rng_state = rng.state
	return value


func roll_int_range(minimum: int, maximum: int) -> int:
	var rng := _make_rng()
	var value := rng.randi_range(minimum, maximum)
	rng_state = rng.state
	return value


func schedule_next_spawn(from_unix_seconds: int, tuning: MvpTuning) -> void:
	if second_arrival_pending and tuning.second_arrival_min_seconds > 0:
		next_spawn_unix_seconds = from_unix_seconds + roll_int_range(
			tuning.second_arrival_min_seconds,
			maxi(tuning.second_arrival_min_seconds, tuning.second_arrival_max_seconds),
		)
		return
	var delay := roll_float_range(
		minf(tuning.spawn_interval_min_seconds, tuning.spawn_interval_max_seconds),
		maxf(tuning.spawn_interval_min_seconds, tuning.spawn_interval_max_seconds),
	)
	next_spawn_unix_seconds = from_unix_seconds + maxi(roundi(delay), 1)


func to_dict() -> Dictionary:
	var data := _garden_data()
	data.merge({
		"schema_version": SCHEMA_VERSION,
		"coins": coins,
		"journey": _string_names_to_strings(journey),
		"photographed_variant_ids": _string_names_to_strings(photographed_variant_ids),
		"sound_enabled": sound_enabled,
		"discovered_variant_ids": _string_names_to_strings(discovered_variant_ids),
		"discovered_trait_ids": _string_names_to_strings(discovered_trait_ids),
		"owned_jar_ids": _string_names_to_strings(owned_jar_ids),
		"owned_environment_ids": _string_names_to_strings(owned_environment_ids),
	})
	if other_garden != null:
		data["other_garden"] = other_garden._garden_data()
	return data


func _garden_data() -> Dictionary:
	return {
		"garden_number": garden_number,
		"first_arrival_pending": first_arrival_pending,
		"second_arrival_pending": second_arrival_pending,
		"first_pair_pending": first_pair_pending,
		"welcome_pending": welcome_pending,
		"met_friend": met_friend,
		"moved_friend": moved_friend,
		"dew_available": dew_available,
		"water_memory": water_memory.to_dict(),
		"decoration": decoration,
		"pinned_variant_id": String(pinned_variant_id),
		"sanctuary": _serialize_plants(sanctuary),
		"ancestors": _serialize_plants(ancestors),
		"arrival_ids": arrival_ids.duplicate(),
		"discovery_ids": _string_names_to_strings(discovery_ids),
		"grew_up": grew_up,
		"grew_old": grew_old,
		"last_simulated_unix_seconds": last_simulated_unix_seconds,
		"simulation_timezone_bias_minutes": simulation_timezone_bias_minutes,
		"next_plant_sequence": next_plant_sequence,
		# JSON numbers cannot exactly preserve Godot's signed 64-bit RNG state.
		"rng_state": str(rng_state),
		"plants": _serialize_plants(plants),
		"water_level": water_level,
		"active_jar_id": String(active_jar_id),
		"active_environment_id": String(active_environment_id),
		"next_spawn_unix_seconds": next_spawn_unix_seconds,
		"reproduction_pair_progress": reproduction_pair_progress.duplicate(true),
		"cultivation_environment_id": String(cultivation_environment_id),
		"cultivation_segment_started_at_unix_seconds": cultivation_segment_started_at_unix_seconds,
		"cultivation_sunlight_seconds": cultivation_sunlight_seconds,
		"cultivation_moonlight_seconds": cultivation_moonlight_seconds,
		"cultivation_direct_water_exposure": cultivation_direct_water_exposure,
		"cultivation_water_level_seconds": cultivation_water_level_seconds,
		"cultivation_extreme_water_seconds": cultivation_extreme_water_seconds,
	}


static func _serialize_plants(group: Array[PlantState]) -> Array[Dictionary]:
	var serialized: Array[Dictionary] = []
	for plant in group:
		serialized.append(plant.to_dict())
	return serialized


static func from_dict(
	data: Dictionary,
	fallback_now_unix_seconds: int,
	tuning: MvpTuning = null,
	fallback_timezone_bias_minutes: int = USE_SYSTEM_TIMEZONE_BIAS,
) -> GameState:
	var effective_tuning := tuning if tuning != null else MvpTuning.new()
	var resolved_timezone_bias := _resolve_timezone_bias_minutes(fallback_timezone_bias_minutes)
	var migrated_data := _migrate_to_current_schema(
		data,
		effective_tuning,
		resolved_timezone_bias,
	)
	if migrated_data.is_empty():
		return null

	var state := _read_garden(migrated_data, fallback_now_unix_seconds, effective_tuning, resolved_timezone_bias)
	if state == null:
		return null
	for key in ["journey", "photographed_variant_ids"]:
		if not _is_string_array(migrated_data.get(key, [])):
			return null
	state.journey.assign(_parse_string_name_array(migrated_data.get("journey", [])))
	state.photographed_variant_ids.assign(_parse_string_name_array(migrated_data.get("photographed_variant_ids", [])))
	if migrated_data.has("other_garden"):
		var second: Variant = migrated_data.other_garden
		if (not second is Dictionary or second.has("other_garden")
				or not second.has_all(["plants", "garden_number", "last_simulated_unix_seconds", "rng_state"])):
			return null
		var other := _read_garden(second, fallback_now_unix_seconds, effective_tuning, resolved_timezone_bias)
		if other == null or other.garden_number == state.garden_number:
			return null
		if not state.owns_jar(other.active_jar_id) or not state.owns_environment(other.active_environment_id):
			return null
		for variant_id in other.discovered_variant_ids:
			state.discover_variant(variant_id)
		state.other_garden = other
		state._share_collection(other)
	elif state.garden_number != 1:
		return null
	return state


static func _read_garden(
	migrated_data: Dictionary,
	fallback_now_unix_seconds: int,
	effective_tuning: MvpTuning,
	resolved_timezone_bias: int,
) -> GameState:
	var raw_plants: Variant = migrated_data.get("plants", [])
	if typeof(raw_plants) != TYPE_ARRAY:
		return null
	var raw_last_simulated: Variant = migrated_data.get(
		"last_simulated_unix_seconds",
		fallback_now_unix_seconds,
	)
	if not _is_integer(raw_last_simulated):
		return null
	var raw_next_sequence: Variant = migrated_data.get("next_plant_sequence", 1)
	var raw_rng_state: Variant = migrated_data.get("rng_state", "1")
	var raw_timezone_bias: Variant = migrated_data.get(
		"simulation_timezone_bias_minutes",
		resolved_timezone_bias,
	)
	var raw_next_spawn: Variant = migrated_data.get(
		"next_spawn_unix_seconds",
		int(raw_last_simulated) + roundi(effective_tuning.spawn_interval_min_seconds),
	)
	var raw_coins: Variant = migrated_data.get("coins", effective_tuning.initial_coins)
	var raw_cultivation_environment: Variant = migrated_data.get(
		"cultivation_environment_id",
		String(DEFAULT_ENVIRONMENT_ID),
	)
	var raw_cultivation_start: Variant = migrated_data.get(
		"cultivation_segment_started_at_unix_seconds",
		raw_last_simulated,
	)
	if (
		not _is_integer(raw_next_sequence)
		or not _is_serialized_int64(raw_rng_state)
		or not _is_valid_timezone_bias(raw_timezone_bias)
		or not _is_integer(raw_next_spawn)
		or not _is_integer(raw_coins)
		or typeof(raw_cultivation_environment) != TYPE_STRING
		or String(raw_cultivation_environment).is_empty()
		or not _is_integer(raw_cultivation_start)
	):
		return null
	var raw_water_level: Variant = migrated_data.get("water_level", 0.0)
	if not _is_finite_number(raw_water_level):
		return null

	var state := GameState.new()
	state.last_simulated_unix_seconds = maxi(int(raw_last_simulated), 0)
	state.simulation_timezone_bias_minutes = int(raw_timezone_bias)
	state.next_plant_sequence = maxi(int(raw_next_sequence), 1)
	var parsed_rng_state := int(raw_rng_state)
	state.rng_state = parsed_rng_state if parsed_rng_state != 0 else 1
	state.next_spawn_unix_seconds = maxi(int(raw_next_spawn), 0)
	state.coins = maxi(int(raw_coins), 0)
	state.water_level = clampf(float(raw_water_level), 0.0, 1.0)
	state.cultivation_environment_id = StringName(String(raw_cultivation_environment))
	state.cultivation_segment_started_at_unix_seconds = maxi(int(raw_cultivation_start), 0)
	var cultivation_counter_keys: Array[String] = [
		"cultivation_sunlight_seconds",
		"cultivation_moonlight_seconds",
		"cultivation_direct_water_exposure",
		"cultivation_water_level_seconds",
		"cultivation_extreme_water_seconds",
	]
	for key in cultivation_counter_keys:
		var raw_counter: Variant = migrated_data.get(key, 0.0)
		if not _is_finite_number(raw_counter) or float(raw_counter) < 0.0:
			return null
		state.set(key, float(raw_counter))

	var default_reproduction_limit := clampi(
		3,
		effective_tuning.reproduction_limit_min,
		maxi(effective_tuning.reproduction_limit_max, effective_tuning.reproduction_limit_min),
	)
	var seen_ids: Dictionary = {}
	for raw_plant in raw_plants:
		if typeof(raw_plant) != TYPE_DICTIONARY:
			return null
		var plant := PlantState.from_dict(
			raw_plant,
			default_reproduction_limit,
			state.cultivation_environment_id,
			state.cultivation_segment_started_at_unix_seconds,
		)
		if plant == null or seen_ids.has(plant.instance_id):
			return null
		seen_ids[plant.instance_id] = true
		state.plants.append(plant)

	for group_name in ["sanctuary", "ancestors"]:
		var group_data: Variant = migrated_data.get(group_name, [])
		if not group_data is Array:
			return null
		var group: Array[PlantState] = state.get(group_name)
		for row in group_data:
			if not row is Dictionary:
				return null
			var member := PlantState.from_dict(row, default_reproduction_limit)
			if member == null or seen_ids.has(member.instance_id):
				return null
			seen_ids[member.instance_id] = true
			group.append(member)

	if not state._read_journal(migrated_data):
		return null
	var raw_discoveries: Variant = migrated_data.get("discovered_variant_ids", [])
	var raw_owned_jars: Variant = migrated_data.get("owned_jar_ids", [])
	var raw_owned_environments: Variant = migrated_data.get("owned_environment_ids", [])
	if (
		not _is_string_array(raw_discoveries)
		or not _is_string_array(raw_owned_jars)
		or not _is_string_array(raw_owned_environments)
	):
		return null
	var discoveries: Array[StringName] = _parse_string_name_array(raw_discoveries)
	var owned_jars: Array[StringName] = _parse_string_name_array(raw_owned_jars)
	var owned_environments: Array[StringName] = _parse_string_name_array(raw_owned_environments)
	state.discovered_variant_ids.assign(discoveries)
	for plant in state.plants:
		state.discover_variant(plant.variant_id)
	state.active_jar_id = StringName(String(migrated_data.get("active_jar_id", DEFAULT_JAR_ID)))
	state.owned_jar_ids.assign(owned_jars)
	if not state.owns_jar(state.active_jar_id):
		state.owned_jar_ids.append(state.active_jar_id)
	state.active_environment_id = StringName(String(
		migrated_data.get("active_environment_id", DEFAULT_ENVIRONMENT_ID)
	))
	state.owned_environment_ids.assign(owned_environments)
	if not state.owns_environment(state.active_environment_id):
		state.owned_environment_ids.append(state.active_environment_id)

	var raw_pair_progress: Variant = migrated_data.get("reproduction_pair_progress", {})
	if typeof(raw_pair_progress) != TYPE_DICTIONARY:
		return null
	for pair_key in raw_pair_progress:
		var raw_progress: Variant = raw_pair_progress[pair_key]
		if typeof(pair_key) != TYPE_STRING or not _is_finite_number(raw_progress):
			return null
		state.reproduction_pair_progress[String(pair_key)] = maxf(float(raw_progress), 0.0)

	state._advance_sequence_past_existing_ids()
	state.ensure_minimum_recovery(effective_tuning, state.last_simulated_unix_seconds)
	return state


func _read_journal(data: Dictionary) -> bool:
	for key in ["decoration", "grew_up", "grew_old", "garden_number"]:
		var value: Variant = data.get(key, get(key))
		if not _is_integer(value) or float(value) < 0.0:
			return false
		set(key, int(value))
	if garden_number not in [1, 2] or decoration > 3:
		return false
	if (
		not data.get("first_arrival_pending", false) is bool
		or not data.get("sound_enabled", true) is bool
		or not data.get("pinned_variant_id", "") is String
		or not water_memory.restore(data.get("water_memory", {}))
	):
		return false
	first_arrival_pending = data.get("first_arrival_pending", false)
	for key in ["second_arrival_pending", "welcome_pending", "first_pair_pending", "met_friend", "moved_friend", "dew_available"]:
		if not data.get(key, false) is bool:
			return false
		set(key, data.get(key, false))
	sound_enabled = data.get("sound_enabled", true)
	pinned_variant_id = StringName(data.get("pinned_variant_id", ""))
	for key in ["arrival_ids", "discovery_ids", "discovered_trait_ids"]:
		if not _is_string_array(data.get(key, [])):
			return false
	arrival_ids.assign(data.get("arrival_ids", []))
	discovery_ids.assign(_parse_string_name_array(data.get("discovery_ids", [])))
	discovered_trait_ids.assign(_parse_string_name_array(data.get("discovered_trait_ids", [])))
	for trait_id in discovered_trait_ids:
		if trait_id not in PlantState.TRAITS:
			return false
	return true


static func make_pair_key(first_id: String, second_id: String) -> String:
	return "%s|%s" % [first_id, second_id] if first_id < second_id else "%s|%s" % [second_id, first_id]


static func _migrate_to_current_schema(
	data: Dictionary,
	tuning: MvpTuning,
	fallback_timezone_bias_minutes: int,
) -> Dictionary:
	if (not _is_integer(data.get("schema_version", 0))
			or not _is_integer(data.get("last_simulated_unix_seconds", 0))):
		return {}
	var schema_version := int(data.get("schema_version", 0))
	if schema_version == SCHEMA_VERSION:
		return data.duplicate(true)
	# Pre-journey saves retain their next event and actual pair seconds.
	# Missing introductory flags default to false in both slots.
	if schema_version == 5:
		var upgraded := data.duplicate(true)
		upgraded["schema_version"] = SCHEMA_VERSION
		return upgraded
	# Preserve v4 birth context and exact cultivation totals. New journal
	# fields use conservative defaults and never replay the opening arrival.
	if schema_version == 4:
		var upgraded := data.duplicate(true)
		upgraded["schema_version"] = SCHEMA_VERSION
		upgraded["first_arrival_pending"] = false
		return upgraded
	if schema_version != 1 and schema_version != 2 and schema_version != 3:
		return {}

	var migrated := data.duplicate(true)
	if schema_version == 1:
		migrated["rng_state"] = maxi(int(data.get("last_simulated_unix_seconds", 1)), 1) * 1103515245 + 12345
		migrated["water_level"] = 0.0
		migrated["coins"] = tuning.initial_coins
		migrated["discovered_variant_ids"] = [String(PlantState.BASE_VARIANT_ID)]
		migrated["active_jar_id"] = String(DEFAULT_JAR_ID)
		migrated["owned_jar_ids"] = [String(DEFAULT_JAR_ID)]
		migrated["active_environment_id"] = String(DEFAULT_ENVIRONMENT_ID)
		migrated["owned_environment_ids"] = [String(DEFAULT_ENVIRONMENT_ID)]
		migrated["next_spawn_unix_seconds"] = int(data.get("last_simulated_unix_seconds", 0)) + roundi(
			tuning.spawn_interval_min_seconds
		)
		migrated["reproduction_pair_progress"] = {}
	if schema_version <= 2:
		var legacy_rng_state: Variant = migrated.get("rng_state", 1)
		if not _is_integer(legacy_rng_state):
			return {}
		migrated["rng_state"] = str(int(legacy_rng_state))
		migrated["simulation_timezone_bias_minutes"] = fallback_timezone_bias_minutes
	elif not migrated.has("simulation_timezone_bias_minutes"):
		# Early schema-v3 development saves predated this field. Freeze the device
		# bias once when they are first loaded, then persist it on the next save.
		migrated["simulation_timezone_bias_minutes"] = fallback_timezone_bias_minutes

	var environment_id := String(migrated.get(
		"active_environment_id",
		String(DEFAULT_ENVIRONMENT_ID),
	))
	if environment_id.is_empty():
		environment_id = String(DEFAULT_ENVIRONMENT_ID)
	var segment_start := maxi(int(migrated.get("last_simulated_unix_seconds", 0)), 0)
	migrated["cultivation_environment_id"] = environment_id
	migrated["cultivation_segment_started_at_unix_seconds"] = segment_start
	migrated["cultivation_sunlight_seconds"] = 0.0
	migrated["cultivation_moonlight_seconds"] = 0.0
	migrated["cultivation_direct_water_exposure"] = 0.0
	migrated["cultivation_water_level_seconds"] = 0.0
	migrated["cultivation_extreme_water_seconds"] = 0.0

	var raw_plants: Variant = migrated.get("plants", [])
	if typeof(raw_plants) != TYPE_ARRAY:
		return {}
	var timezone_bias := int(migrated.get(
		"simulation_timezone_bias_minutes",
		fallback_timezone_bias_minutes,
	))
	for raw_plant in raw_plants:
		if typeof(raw_plant) != TYPE_DICTIONARY:
			return {}
		var plant_data: Dictionary = raw_plant
		var born_at := maxi(int(plant_data.get("born_at_unix_seconds", segment_start)), 0)
		var snapshot := EnvironmentProvider.get_environment_with_timezone_bias(
			born_at,
			"",
			tuning.day_start_hour,
			tuning.day_end_hour,
			timezone_bias,
		)
		plant_data["birth_source"] = String(PlantState.SOURCE_INITIAL)
		plant_data["birth_environment_id"] = environment_id
		plant_data["birth_light_state"] = String(snapshot.light_state)
		plant_data["birth_water_level"] = 0.0
		plant_data["birth_recipe_id"] = ""
		plant_data["parent_instance_ids"] = []
		plant_data["parent_variant_ids"] = []
		plant_data["lifetime_sunlight_seconds"] = 0.0
		plant_data["lifetime_moonlight_seconds"] = 0.0
		plant_data["lifetime_direct_water_exposure"] = 0.0
		plant_data["lifetime_wetness_seconds"] = 0.0
		plant_data["lifetime_submerged_fraction_seconds"] = 0.0
		plant_data["cultivation_environment_id"] = environment_id
		plant_data["cultivation_segment_started_at_unix_seconds"] = segment_start
		plant_data["cultivation_sunlight_seconds"] = 0.0
		plant_data["cultivation_moonlight_seconds"] = 0.0
		plant_data["cultivation_direct_water_exposure"] = 0.0
		plant_data["cultivation_wetness_seconds"] = 0.0
		plant_data["cultivation_submerged_fraction_seconds"] = 0.0
	migrated["schema_version"] = SCHEMA_VERSION
	return migrated


static func _parse_string_name_array(value: Array) -> Array[StringName]:
	var parsed: Array[StringName] = []
	for raw_item in value:
		var item := StringName(String(raw_item))
		if item not in parsed:
			parsed.append(item)
	return parsed


static func _is_string_array(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	for raw_item in value:
		if typeof(raw_item) != TYPE_STRING or String(raw_item).is_empty():
			return false
	return true


static func _string_names_to_strings(values: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		result.append(String(value))
	return result


static func _is_integer(value: Variant) -> bool:
	return _is_finite_number(value) and is_equal_approx(float(value), floorf(float(value)))


static func _is_serialized_int64(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var serialized := String(value)
	if not serialized.is_valid_int():
		return false
	# Requiring the canonical decimal form also rejects values outside Godot's
	# signed 64-bit integer range instead of accepting a clamped conversion.
	return serialized == str(int(serialized))


static func _is_valid_timezone_bias(value: Variant) -> bool:
	if not _is_integer(value):
		return false
	var bias := int(value)
	return bias >= MIN_TIMEZONE_BIAS_MINUTES and bias <= MAX_TIMEZONE_BIAS_MINUTES


static func _resolve_timezone_bias_minutes(requested_bias_minutes: int) -> int:
	if requested_bias_minutes != USE_SYSTEM_TIMEZONE_BIAS:
		return clampi(
			requested_bias_minutes,
			MIN_TIMEZONE_BIAS_MINUTES,
			MAX_TIMEZONE_BIAS_MINUTES,
		)
	var timezone := Time.get_time_zone_from_system()
	return clampi(
		int(timezone.get("bias", 0)),
		MIN_TIMEZONE_BIAS_MINUTES,
		MAX_TIMEZONE_BIAS_MINUTES,
	)


static func _is_finite_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))


func _make_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if rng_state == 0:
		rng.seed = 1
	else:
		rng.state = rng_state
	return rng


func _allocate_instance_id() -> String:
	_advance_sequence_past_existing_ids()
	var candidate := _next_instance_id()
	next_plant_sequence += 1
	return candidate


func _get_safest_recovery_position() -> Vector2:
	if plants.is_empty():
		return RECOVERY_PLANT_CENTERS[0]
	var safest_position := RECOVERY_PLANT_CENTERS[0]
	var safest_distance_squared := -1.0
	for candidate in RECOVERY_PLANT_CENTERS:
		var nearest_distance_squared := INF
		for plant in plants:
			nearest_distance_squared = minf(
				nearest_distance_squared,
				candidate.distance_squared_to(plant.position_normalized),
			)
		if nearest_distance_squared > safest_distance_squared:
			safest_distance_squared = nearest_distance_squared
			safest_position = candidate
	return safest_position


static func _get_initial_submersion(
	water_level: float,
	plant_center_y: float,
	plant_footprint_height: float,
) -> float:
	var footprint_height := maxf(plant_footprint_height, 0.001)
	var water_surface_y := 1.0 - clampf(water_level, 0.0, 1.0)
	var plant_top := plant_center_y - footprint_height * 0.5
	var plant_bottom := plant_center_y + footprint_height * 0.5
	if water_surface_y >= plant_bottom:
		return 0.0
	if water_surface_y <= plant_top:
		return 1.0
	return clampf(
		(plant_bottom - water_surface_y) / footprint_height,
		0.0,
		1.0,
	)


func _next_instance_id() -> String:
	return ("plant_%06d" if garden_number == 1 else "second_%06d") % next_plant_sequence


func _advance_sequence_past_existing_ids() -> void:
	while find_relative(_next_instance_id()) != null:
		next_plant_sequence += 1


func _remove_pair_progress_for(instance_id: String) -> void:
	for pair_key in reproduction_pair_progress.keys():
		var ids := String(pair_key).split("|", false, 1)
		if instance_id in ids:
			reproduction_pair_progress.erase(pair_key)
