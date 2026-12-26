extends SceneTree

## Exercise the shipped tuning as a player would. Keep synthetic probability
## fixtures in mvp_simulation_tests.gd, separate from these playthroughs.
const TUNING: MvpTuning = preload("res://resources/prototype_mvp_tuning.tres")
const CATALOG: ContentCatalog = preload("res://resources/prototype_content_catalog.tres")
const DAY := 20000 * 86400
const NOON := DAY + 12 * 3600

var _failures := 0


func _initialize() -> void:
	_test_first_visit_and_return()
	_test_all_recipes_in_both_jars()
	_test_care_and_hints()
	_test_offline_equivalence()
	_test_favorites_and_lineage()
	_test_two_gardens_and_migration()
	_test_reject_invalid_data()
	if _failures == 0:
		print("Living garden tests passed.")
	quit(1 if _failures else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _advance(state: GameState, until: int) -> void:
	GardenSimulator.advance_to(
		state, until, TUNING, CATALOG, CATALOG.get_jar(state.active_jar_id),
		CATALOG.get_environment(state.active_environment_id),
	)


func _reload(state: GameState) -> GameState:
	var serialized := JSON.stringify(state.to_dict(), "", true, true)
	var result := GameState.from_dict(JSON.parse_string(serialized), NOON, TUNING, 0)
	_expect(result != null, "A valid garden must reload from JSON.")
	return result


func _test_first_visit_and_return() -> void:
	var finds := 0
	for offset in 32:
		var start := NOON + offset
		var state := GameState.create_new(start, TUNING, 0)
		var due := state.next_spawn_unix_seconds
		_expect(due - start in range(60, 91), "First arrival falls inside the opening minute and a half.")
		GardenSimulator.apply_watering(state, TUNING)
		_advance(state, due - 1)
		_expect(state.plants.size() == 5 and state.first_arrival_pending, "Opening cannot fire early.")
		state = _reload(state)
		_advance(state, due)
		_expect(state.plants.size() == 6 and not state.first_arrival_pending, "First arrival survives a restart.")
		_expect(state.grew_up == 5 and state.arrival_ids.size() == 1, "Five adults and one new face.")
		if state.discovered_variant_ids.has(&"leaf_cap"):
			finds += 1
			_expect(state.discovery_ids == [&"leaf_cap"], "New varieties appear in the return summary.")
		state.acknowledge_news()
		_expect(not state.has_news(), "Reading a summary clears only unread events.")
		_advance(state, start + 3600)
		_expect(state.plants.size() == 6 and state.grew_up == 1, "An hour leaves room for a pair.")
		_advance(state, start + 8 * 3600)
		_expect(state.plants.size() < 12 and state.grew_old == 0, "An ordinary night leaves room and adults.")
	_expect(finds > 0 and finds < 32, "Opening discoveries are possible and still a surprise.")


func _test_all_recipes_in_both_jars() -> void:
	for jar in CATALOG.jars:
		for recipe in TUNING.mutation_recipes:
			var discovered := false
			for seed_offset in 64:
				if _try_recipe(jar, recipe, seed_offset):
					discovered = true
					break
			_expect(discovered, "%s should be reachable in %s with normal chances." % [recipe.id, jar.id])


func _try_recipe(jar: JarDefinition, recipe: PlantMutationRecipe, offset: int) -> bool:
	var hour := 9
	if recipe.required_light_state == &"night":
		hour = 21
	elif recipe.required_light_state == &"balanced":
		hour = 17
	var start := DAY + hour * 3600 + offset
	var state := GameState.create_new(start, TUNING, 0)
	state.active_jar_id = jar.id
	GardenSimulator.settle_environment_change(state, recipe.required_environment_id, start)
	if not recipe.allows_environmental:
		state.plants[0].position_normalized = Vector2(0.43, 0.32)
		state.plants[1].position_normalized = Vector2(0.56, 0.32)
		for i in recipe.required_parent_variant_ids.size():
			state.plants[i].variant_id = recipe.required_parent_variant_ids[i]
			state.discover_variant(state.plants[i].variant_id)
	var doses := {&"dry": 0, &"moist": 1, &"wet": 2, &"submerged": 3}
	# The forest needs time to reach a mix of day and night as the pool dries.
	var pours: int = 3 if recipe.target_variant_id == &"moss_cushion" else doses[recipe.required_water_state]
	for i in pours:
		GardenSimulator.apply_watering(state, TUNING)
	_advance(state, start + (3 if hour == 17 else 4) * 3600)
	for plant in state.plants:
		if plant.birth_recipe_id == recipe.id:
			return (plant.variant_id == recipe.target_variant_id
				and plant.variant_id in state.discovery_ids
				and recipe.supports_source(plant.birth_source))
	return false


func _gap(state: GameState, variant: StringName) -> StringName:
	return GardenSimulator.clue_for(state, TUNING, CATALOG, variant).reason


func _test_care_and_hints() -> void:
	var state := GameState.create_new(NOON, TUNING, 0)
	_expect(_gap(state, &"blush_color") == &"place", "Clue points to the right habitat.")
	_expect(_gap(state, &"leaf_cap") == &"settling", "A new place needs exposure.")
	_advance(state, NOON + 60)
	_expect(_gap(state, &"leaf_cap") == &"water", "A settled but dry forest needs a pour.")
	_expect(_gap(state, &"moonbell") == &"pair", "Moonbell needs a pair.")
	GardenSimulator.apply_watering(state, TUNING)
	_expect(_gap(state, &"leaf_cap") == &"", "A timely pour makes a real recipe available.")
	_advance(state, NOON + 10 * 3600)
	var profile := GardenSimulator.get_jar_cultivation_profile(state, TUNING)
	_expect(profile.light_state == &"night", "A morning start can still make a night recipe.")
	var exposure := state.cultivation_water_level_seconds
	GardenSimulator.apply_watering(state, TUNING)
	profile = GardenSimulator.get_jar_cultivation_profile(state, TUNING)
	_expect(profile.water_state == &"moist", "Fresh water matters after hours of dryness.")
	_expect(state.cultivation_water_level_seconds == exposure, "Pouring preserves place history.")
	var moment := state.last_simulated_unix_seconds
	GardenSimulator.settle_environment_change(state, &"rainforest", moment)
	GardenSimulator.apply_watering(state, TUNING)
	_advance(state, moment + 60)
	_expect(_gap(state, &"glow_pod") == &"", "Wet nights can yield Glow Pod.")
	GardenSimulator.apply_watering(state, TUNING)
	_expect(_gap(state, &"glow_pod") == &"water", "Wet and submerged are distinct clues.")
	_expect(_gap(state, &"rainbell") == &"", "A submerged jar matches Rainbell.")
	GardenSimulator.settle_environment_change(state, &"indoor_window", moment + 60)
	_expect(_gap(state, &"tiny_gardener") == &"parents", "Specific parent types are required.")
	while state.plants.size() < CATALOG.get_jar(state.active_jar_id).capacity:
		state.add_plant(&"base_common", Vector2.ONE * 0.5, moment + 60, TUNING)
	_expect(_gap(state, &"blush_color") == &"full", "A full jar should explain the blocked birth.")


func _test_offline_equivalence() -> void:
	var offline := GameState.create_new(NOON, TUNING, 330)
	offline.plants[0].position_normalized = Vector2(0.43, 0.32)
	offline.plants[1].position_normalized = Vector2(0.56, 0.32)
	for i in 2:
		GardenSimulator.apply_watering(offline, TUNING)
	var foreground := _reload(offline)
	var end := NOON + 14 * 3600
	_advance(offline, end)
	for moment in range(NOON + 173, end, 173):
		_advance(foreground, moment)
	_advance(foreground, end)
	_expect(offline.rng_state == foreground.rng_state, "Frame rate cannot change future rolls.")
	_expect(offline.arrival_ids == foreground.arrival_ids, "Return summaries count the same arrivals.")
	_expect(offline.discovery_ids == foreground.discovery_ids, "Discovery order must be stable.")
	_expect(offline.grew_up == foreground.grew_up and offline.grew_old == foreground.grew_old,
		"Jumps through multiple stages count both transitions exactly once.")
	_expect(offline.discovered_trait_ids == foreground.discovered_trait_ids, "Markings are deterministic.")
	_expect(offline.next_spawn_unix_seconds == foreground.next_spawn_unix_seconds, "Same spawn clock.")
	for plant in offline.plants:
		var resident := foreground.find_plant(plant.instance_id)
		_expect(resident != null, "An arrival must exist in both simulations.")
		if resident == null:
			continue
		_expect(plant.variant_id == resident.variant_id and plant.trait_id == resident.trait_id
			and plant.birth_recipe_id == resident.birth_recipe_id
			and plant.parent_instance_ids == resident.parent_instance_ids
			and plant.position_normalized.is_equal_approx(resident.position_normalized),
			"Offspring, placement and markings agree after offline play.")
		_expect(is_equal_approx(plant.water_memory.moisture_seconds, resident.water_memory.moisture_seconds)
			and is_equal_approx(plant.water_memory.submerged_seconds, resident.water_memory.submerged_seconds),
			"Exact recent water exposure agrees across different update frequencies.")


func _test_favorites_and_lineage() -> void:
	var state := GameState.create_new(NOON, TUNING, 0)
	var left := state.plants[0]
	var right := state.plants[1]
	left.set_nickname("   A very long name\nfor a really tiny blob  ")
	_expect(left.nickname.length() == PlantState.NAME_LIMIT and not left.nickname.contains("\n"),
		"Names stay on one line within the limit.")
	left.favorite = true
	_expect(not state.remove_plant(left.instance_id, TUNING), "Even direct sale requests respect favorites.")
	_expect(not state.retire_plant(left.instance_id, TUNING), "Only elders can retire.")
	left.lifecycle_elapsed_seconds = TUNING.young_duration_seconds + TUNING.adult_duration_seconds
	var certain: MvpTuning = TUNING.duplicate()
	certain.rare_trait_chance = 1.0
	var child := state.spawn_plant_with_context(
		&"moonbell", Vector2(0.3, 0.3), NOON, certain, PlantState.SOURCE_REPRODUCTION,
		[left.instance_id, right.instance_id], [left.variant_id, right.variant_id], &"moonbell_moonlit",
	)
	left.reproduction_count = 1
	right.reproduction_count = 1
	_expect(child.trait_id in PlantState.TRAITS and child.trait_id in state.discovered_trait_ids,
		"A birth can record a collectible marking.")
	_expect(state.add_plant(&"moonbell", Vector2.ONE * 0.2, NOON, certain).trait_id == &"",
		"Buying a plant cannot roll a marking.")
	var coins := state.coins
	_expect(state.retire_plant(left.instance_id, TUNING) and state.coins == coins,
		"Retiring a favorite frees a space without payment.")
	_expect(state.remove_plant(right.instance_id, TUNING), "An ordinary parent can be sold.")
	state = _reload(state)
	_expect(state.find_plant(left.instance_id) == null and state.sanctuary[0].favorite,
		"A retired favorite stays in the sanctuary.")
	_expect(state.find_relative(left.instance_id).nickname == left.nickname, "Keep names in the family.")
	_expect(state.find_relative(right.instance_id) in state.ancestors, "A sold parent is still a relative.")
	_expect(state.find_plant(child.instance_id).trait_id == child.trait_id, "Markings survive JSON.")
	state.remove_plant(child.instance_id, TUNING)
	_expect(state.ancestors.is_empty(), "Unused sold snapshots are pruned.")
	_expect(child.instance_id not in state.arrival_ids, "The journal cannot link to a departed arrival.")


func _test_two_gardens_and_migration() -> void:
	var state := GameState.create_new(NOON, TUNING, 0)
	GardenSimulator.apply_watering(state, TUNING)
	_advance(state, NOON + 30)
	var legacy := state.to_dict()
	legacy.schema_version = 4
	for key in ["garden_number", "first_arrival_pending", "water_memory", "sanctuary", "ancestors",
			"arrival_ids", "discovery_ids", "grew_up", "grew_old", "decoration", "pinned_variant_id",
			"discovered_trait_ids", "sound_enabled"]:
		legacy.erase(key)
	for row in legacy.plants:
		for key in ["nickname", "favorite", "trait_id", "water_memory"]:
			row.erase(key)
	var migrated := GameState.from_dict(legacy, NOON, TUNING, 0)
	_expect(migrated != null and not migrated.first_arrival_pending and not migrated.has_news(),
		"A version 4 save cannot replay onboarding or invent news.")
	_expect(migrated.rng_state == state.rng_state and migrated.next_spawn_unix_seconds == state.next_spawn_unix_seconds
		and migrated.cultivation_water_level_seconds == state.cultivation_water_level_seconds,
		"Migration keeps RNG, exposure and next spawn.")
	_expect(not state.unlock_garden(TUNING), "New gardens are a collection goal.")
	state.discover_variant(&"leaf_cap")
	state.discover_variant(&"moonbell")
	state.decoration = 1
	state.pinned_variant_id = &"moss_cushion"
	state.sound_enabled = false
	_expect(state.unlock_garden(TUNING), "The third discovery unlocks a second garden.")
	var second := state.visit_other_garden()
	_expect(second.water_level == 0 and second.decoration == 0 and second.pinned_variant_id == &"",
		"Care, decorations and hints belong to each garden.")
	_expect(second.plants[0].instance_id != state.plants[0].instance_id and state.rng_state != second.rng_state,
		"Each garden has unique identities and RNG.")
	second.coins = 7
	second.discover_variant(&"sunpatch")
	second.owned_environment_ids.append(&"indoor_window")
	GardenSimulator.settle_environment_change(second, &"indoor_window", second.last_simulated_unix_seconds)
	_advance(second, NOON + 1800)
	_advance(state, NOON + 1800)
	var saved := _reload(second)
	_expect(saved.garden_number == 2 and saved.other_garden.garden_number == 1, "Keep the selected garden.")
	_expect(saved.rng_state == second.rng_state and saved.other_garden.rng_state == state.rng_state,
		"Each saved RNG resumes at its own checkpoint.")
	var first := saved.visit_other_garden()
	_expect(first.coins == 7 and first.owns_environment(&"indoor_window") and not first.sound_enabled
		and &"sunpatch" in first.discovered_variant_ids, "Wallet, purchases, settings and collection travel.")
	_expect(first.decoration == 1 and first.pinned_variant_id == &"moss_cushion" and first.water_level > 0,
		"Return to the original garden as it was left.")
	first.acknowledge_news()
	_expect(saved.has_news() and not first.has_news(), "Each garden keeps its own unread news.")


func _test_reject_invalid_data() -> void:
	var state := GameState.create_new(NOON, TUNING, 0)
	for entry in [
		{"first_arrival_pending": 1}, {"water_memory": {"seconds": 10, "moisture": 15}},
		{"sanctuary": [state.plants[0].to_dict()]}, {"discovered_trait_ids": ["unknown"]},
		{"garden_number": 2}, {"other_garden": {"plants": []}}, {"last_simulated_unix_seconds": []},
		{"other_garden": state.to_dict()}, {"decoration": 4}, {"arrival_ids": [123]},
	]:
		var invalid := state.to_dict()
		invalid.merge(entry, true)
		_expect(GameState.from_dict(invalid, NOON, TUNING) == null,
			"Reject malformed %s so the local backup can be tried." % entry.keys()[0])
