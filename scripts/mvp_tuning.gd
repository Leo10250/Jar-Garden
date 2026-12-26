class_name MvpTuning
extends Resource


## Fast defaults for custom fixtures. The main scene uses the playable
## prototype timings in resources/prototype_mvp_tuning.tres.
@export_range(1.0, 86400.0, 1.0, "or_greater") var young_duration_seconds: float = 60.0
@export_range(1.0, 86400.0, 1.0, "or_greater") var adult_duration_seconds: float = 120.0
@export_range(0.1, 60.0, 0.1, "or_greater") var foreground_tick_seconds: float = 1.0
@export_range(1.0, 3600.0, 1.0, "or_greater") var autosave_interval_seconds: float = 30.0

@export_group("Water — Prototype")
@export_range(0.01, 1.0, 0.01) var water_level_per_press: float = 0.22
@export_range(0.01, 1.0, 0.01) var top_wetness_per_press: float = 0.42
@export_range(0.0, 1.0, 0.01) var bottom_watering_multiplier: float = 0.25
@export_range(0.0, 1.0, 0.01) var side_watering_multiplier: float = 0.2
@export_range(0.0, 1.0, 0.01) var watering_stream_x_normalized: float = 0.5
@export_range(0.01, 1.0, 0.01) var watering_horizontal_reach: float = 0.5
@export_range(0.00001, 0.1, 0.00001) var water_evaporation_per_second: float = 0.0025
@export_range(0.00001, 0.1, 0.00001) var wetness_decay_per_second: float = 0.0018
@export_range(0.00001, 0.2, 0.00001) var submerged_wetting_per_second: float = 0.015
@export_range(0.01, 1.0, 0.01) var plant_water_footprint_height: float = 0.16
@export_range(0.0, 1.0, 0.01) var extreme_wetness_threshold: float = 0.85

@export_group("Device Light — Prototype")
@export_range(0, 23, 1) var day_start_hour: int = 6
@export_range(0, 23, 1) var day_end_hour: int = 18
@export_range(0.0, 3.0, 0.05) var day_spawn_multiplier: float = 1.05
@export_range(0.0, 3.0, 0.05) var night_spawn_multiplier: float = 0.95
@export_range(0.0, 3.0, 0.05) var day_reproduction_multiplier: float = 1.0
@export_range(0.0, 3.0, 0.05) var night_reproduction_multiplier: float = 1.1
@export_range(0.0, 3.0, 0.05) var day_mutation_multiplier: float = 0.9
@export_range(0.0, 3.0, 0.05) var night_mutation_multiplier: float = 1.15

@export_group("Environment Mutation Recipes — Prototype")
@export var mutation_fallback_variant_id: StringName = PlantState.BASE_VARIANT_ID
@export var mutation_recipes: Array[PlantMutationRecipe] = []
## Cultivation profiles use settled simulation exposure, not wall-clock guesses.
@export_range(1.0, 86400.0, 1.0, "or_greater") var mutation_minimum_cultivation_seconds: float = 60.0
@export_range(0.5, 1.0, 0.01) var mutation_light_dominance_share: float = 0.65
@export_range(0.0, 1.0, 0.01) var mutation_dry_to_moist_threshold: float = 0.2
@export_range(0.0, 1.0, 0.01) var mutation_moist_to_wet_threshold: float = 0.5
@export_range(0.0, 1.0, 0.01) var mutation_submerged_average_threshold: float = 0.5

## Restrict light classification to a recent stretch of the current place.
@export_range(60, 86400, 60) var light_memory_seconds: int = 21600
## Recent care counts more than early moisture in the same watering cycle.
@export_range(0.0, 1.0, 0.05) var current_moisture_share: float = 0.65
@export_range(0.0, 1.0, 0.01) var rare_trait_chance: float = 0.08

@export_group("First garden")
## Disabled by default for custom and legacy simulations.
@export var welcome_variant: StringName = &""
@export_range(0, 3600) var welcome_pair_seconds: int = 0
@export_range(0, 3600) var second_arrival_min_seconds: int = 0
@export_range(0, 3600) var second_arrival_max_seconds: int = 0
@export_range(0.05, 1.0) var small_pour_fraction: float = 0.25

@export_group("Reproduction — Prototype")
@export_range(0.01, 1.0, 0.01) var reproduction_contact_distance: float = 0.17
@export_range(1.0, 86400.0, 1.0) var reproduction_attempt_seconds: float = 20.0
@export_range(0.0, 1.0, 0.01) var reproduction_base_success_chance: float = 0.55
@export_range(1.0, 5.0, 0.05) var same_variant_success_multiplier: float = 1.35
@export_range(0.0, 1.0, 0.01) var reproduction_mutation_chance: float = 0.16
@export_range(0.0, 0.25, 0.01) var offspring_position_jitter: float = 0.05
@export_range(1, 5, 1) var reproduction_limit_min: int = 1
@export_range(1, 5, 1) var reproduction_limit_max: int = 5
## Canonical logical size of Main/.../PlantBounds used by offline hitbox SAT.
## This portrait reference is a prototype/TBD and can be rebalanced with layout.
@export var reproduction_canonical_plant_bounds_size: Vector2 = Vector2(540.0, 780.0)

## Tiny separation at the edge of a resolved drag is still a touch.
@export_range(0.0, 8.0, 0.25) var contact_tolerance_pixels: float = 2.0

@export_group("Automatic Spawning — Prototype")
## Zero disables the opening guarantee for custom simulation fixtures.
@export_range(0, 3600) var first_arrival_min_seconds: int = 0
@export_range(0, 3600) var first_arrival_max_seconds: int = 0
@export_range(1, 32) var spawn_placement_samples: int = 12
@export_range(1.0, 86400.0, 1.0) var spawn_interval_min_seconds: float = 45.0
@export_range(1.0, 86400.0, 1.0) var spawn_interval_max_seconds: float = 75.0
@export_range(0.0, 1.0, 0.01) var spawn_base_success_chance: float = 0.65
@export_range(0, 12) var crowded_free_spaces: int = 0
@export_range(0.0, 1.0, 0.05) var crowded_arrival_multiplier: float = 1.0
@export_range(0.0, 1.0, 0.01) var spawn_mutation_chance: float = 0.18
@export_range(1, 4096, 1) var maximum_events_per_advance: int = 512

@export_group("Economy — Prototype")
@export_range(0, 100000, 1) var initial_coins: int = 20
@export_range(0, 100) var discovery_coins: int = 0
@export_range(0, 10) var dew_coins: int = 1
@export_range(0, 10) var photo_variant_coins: int = 0
## Shared, one-time rewards. Keys are also used by the journal's journey list.
@export var journey_coins: Dictionary[StringName, int] = {}
@export_range(1, 1000) var second_garden_discoveries: int = 3
## Collection milestones for plain glass, daisies, lanterns and stars.
@export var decoration_unlocks: PackedInt32Array = PackedInt32Array([0, 2, 5, 10])
