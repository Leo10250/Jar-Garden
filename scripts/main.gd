extends Control


const MAX_SIMULATION_BATCHES_PER_UPDATE: int = 8
const BACK_REPEAT_MS := 120

@export var plant_scene: PackedScene
@export var tuning: MvpTuning
@export var content_catalog: ContentCatalog
@export var save_path: String = LocalSave.DEFAULT_SAVE_PATH

@onready var safe_area: SafeAreaContainer = $SafeArea
@onready var plant_bounds: Control = $SafeArea/GameArea/JarSlot/Jar/PlantBounds
@onready var simulation_timer: Timer = $SimulationTimer
@onready var autosave_timer: Timer = $AutosaveTimer
@onready var water_button: Button = $SafeArea/GameArea/BottomBar/WaterButton
@onready var stall_button: Button = $SafeArea/GameArea/BottomBar/StallButton
@onready var stall_panel: StallPanel = $StallPanel
@onready var journal: GardenJournal = $Journal
@onready var journal_button: Button = %JournalButton
@onready var guide: Button = %Guide
@onready var details: JarDetails = %Details
@onready var camera: GardenAlbum = $Camera
@onready var sounds: GardenAudio = $GardenAudio
@onready var water_level_visual: ColorRect = $SafeArea/GameArea/JarSlot/Jar/PlantBounds/WaterLevel
@onready var water_foreground_visual: ColorRect = $SafeArea/GameArea/JarSlot/Jar/PlantBounds/WaterForeground
@onready var water_effects: WaterEffects = $SafeArea/GameArea/JarSlot/Jar/PlantBounds/WaterEffects
@onready var tracking: HBoxContainer = %Tracking
@onready var pinned: Button = %Pinned
@onready var paired: Button = %Paired
@onready var meter: ProgressBar = %WaterMeter
@onready var sip_button: Button = %Sip
@onready var dew_button: Button = %Dew
@onready var coins_label: Button = %CoinsLabel
@onready var water_label: Button = %WaterLabel
@onready var light_label: Button = %LightLabel
@onready var capacity_label: Button = %CapacityLabel
@onready var sky: ColorRect = $ForestBackdrop/Sky
@onready var mist: ColorRect = $ForestBackdrop/Mist
@onready var background_far: TextureRect = $ForestBackdrop/FarLayer
@onready var background_mid: TextureRect = $ForestBackdrop/MidLayer
@onready var background_front: TextureRect = $ForestBackdrop/FrontLayer
@onready var night_tint: GardenLight = $ForestBackdrop/NightTint
@onready var indoor_window: Control = $ForestBackdrop/IndoorWindow
@onready var rainforest_vines: Control = $ForestBackdrop/RainforestVines
@onready var glass_back: Panel = $SafeArea/GameArea/JarSlot/Jar/GlassBack
@onready var jar_outline: Panel = $SafeArea/GameArea/JarSlot/Jar/JarOutline
@onready var toast_panel: PanelContainer = $ToastSafeArea/ToastLayer/ToastPanel
@onready var toast_label: Label = $ToastSafeArea/ToastLayer/ToastPanel/ToastLabel
@onready var save_error_overlay: Control = $SaveErrorOverlay
@onready var save_error_message: Label = %SaveErrorMessage
@onready var save_error_close_button: Button = %SaveErrorCloseButton

var game_state: GameState
var _plant_views: Dictionary = {}
var _is_initialized: bool = false
var _saving_enabled: bool = true
var _simulation_caught_up: bool = true
var _stall_state_changed_during_last_advance: bool = false
var _stall_presented_signature: String = ""
var _toast_tween: Tween
var _background_actions_suspended: bool = false
var _return_pending := false
var _away_seconds := 0
var _guide_shows_other_garden := false
var _paused_at: int = 0
var _tab_listener: JavaScriptObject
var _browser_book: JavaScriptObject
var _last_back_ms := -BACK_REPEAT_MS
var _pair_keys: Array[String] = []
var _pair_member := ""
var _next_play_ms := 0
var _spotlight: Array[String] = []
var _spotlight_until := 0
var _water_button_was_disabled: bool = false
var _stall_button_was_disabled: bool = false
var _water_button_focus_mode_before_stall: int = Control.FOCUS_ALL
var _stall_button_focus_mode_before_stall: int = Control.FOCUS_ALL


func _ready() -> void:
	simulation_timer.timeout.connect(_on_simulation_timer_timeout)
	autosave_timer.timeout.connect(_on_autosave_timer_timeout)
	water_button.pressed.connect(_on_water_button_pressed)
	sip_button.pressed.connect(_on_water_button_pressed.bind(true))
	dew_button.pressed.connect(_collect_dew)
	coins_label.pressed.connect(_open_journey)
	water_label.pressed.connect(_open_journal)
	water_label.resized.connect(_fit_care_labels)
	pinned.resized.connect(_fit_care_labels)
	light_label.pressed.connect(_open_gardens)
	capacity_label.pressed.connect(_open_journal)
	pinned.pressed.connect(_open_journal)
	paired.pressed.connect(_inspect_pair)
	stall_button.pressed.connect(_on_stall_button_pressed)
	stall_panel.buy_plant_requested.connect(_on_buy_plant_requested)
	stall_panel.sell_plant_requested.connect(_on_sell_plant_requested)
	stall_panel.jar_action_requested.connect(_on_jar_action_requested)
	stall_panel.environment_action_requested.connect(_on_environment_action_requested)
	stall_panel.close_requested.connect(_on_stall_panel_close_requested)
	stall_panel.visibility_changed.connect(_on_stall_panel_visibility_changed)
	stall_panel.refresh_applied.connect(_on_stall_refresh_applied)
	stall_panel.clue_requested.connect(_on_clue_requested)
	journal_button.pressed.connect(_open_journal)
	guide.pressed.connect(_open_guide)
	journal.visibility_changed.connect(_on_stall_panel_visibility_changed)
	journal.dismissed.connect(_on_journal_closed)
	journal.collection_requested.connect(_open_stall_from_journal)
	journal.market_requested.connect(_open_stall_from_journal.bind(true))
	journal.news_read.connect(_on_news_read)
	journal.nickname_requested.connect(_on_nickname_requested)
	journal.favorite_requested.connect(_on_favorite_requested)
	journal.retire_requested.connect(_on_retire_requested)
	journal.switch_requested.connect(_on_switch_requested)
	journal.decoration_requested.connect(_on_decoration_requested)
	journal.sound_requested.connect(_on_sound_requested)
	journal.clue_requested.connect(_on_clue_requested)
	journal.camera_requested.connect(_set_photo_mode.bind(true))
	camera.visibility_changed.connect(_on_stall_panel_visibility_changed)
	camera.exit_requested.connect(_set_photo_mode.bind(false))
	camera.shutter_requested.connect(_take_photo)
	camera.saved.connect(_on_photo_saved)
	save_error_close_button.pressed.connect(_on_save_error_close_pressed)
	if tuning == null or plant_scene == null or content_catalog == null:
		push_error("Main requires its Plant scene, MVP tuning, and content catalog.")
		return

	water_effects.fit_glass(glass_back)
	simulation_timer.wait_time = tuning.foreground_tick_seconds
	autosave_timer.wait_time = tuning.autosave_interval_seconds
	_initialize_game()
	if OS.has_feature("web"):
		_browser_book = JavaScriptBridge.get_interface("gardenBook")
		_update_browser_book()
		# A hidden tab can stop receiving frames without a native pause notification.
		_tab_listener = JavaScriptBridge.create_callback(_on_tab_visibility_changed)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _tab_listener)
		if not OS.is_userfs_persistent():
			_show_toast(tr("WEB_TEMPORARY_SAVE"))


func _on_tab_visibility_changed(_args: Array) -> void:
	_set_away(JavaScriptBridge.get_interface("document").hidden)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android can send the same system gesture twice, a few milliseconds apart.
		var now := Time.get_ticks_msec()
		if now - _last_back_ms < BACK_REPEAT_MS:
			return
		_last_back_ms = now
		if is_instance_valid(save_error_overlay) and save_error_overlay.visible:
			get_tree().quit()
			return
		if is_instance_valid(camera) and camera.visible:
			_set_photo_mode(false)
		elif is_instance_valid(journal) and journal.visible:
			journal.back()
		elif is_instance_valid(stall_panel) and stall_panel.visible:
			stall_panel.close_panel()
		else:
			get_tree().quit()
		return
	if not _is_initialized:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_set_away(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_set_away(false)


func _set_away(away: bool) -> void:
	if away:
		_checkpoint_and_save(true)
		_paused_at = game_state.last_simulated_unix_seconds
		sounds.pause_ambience(true)
	else:
		sounds.pause_ambience(false)
		_away_seconds = int(Time.get_unix_time_from_system()) - _paused_at if _paused_at > 0 else 0
		_return_pending = _away_seconds >= 30
		_paused_at = 0
		_advance_to_now()
		_save_game()


func _exit_tree() -> void:
	if _tab_listener != null:
		JavaScriptBridge.get_interface("document").removeEventListener("visibilitychange", _tab_listener)
		_tab_listener = null
	if _is_initialized and _saving_enabled:
		_checkpoint_and_save(true)


func _initialize_game() -> void:
	# A headless launch of the actual scene must never migrate a player's save.
	if DisplayServer.get_name() == "headless" and save_path == LocalSave.DEFAULT_SAVE_PATH:
		var temporary_root := OS.get_environment("TEMP")
		if temporary_root.is_empty():
			temporary_root = OS.get_cache_dir()
		save_path = temporary_root.path_join("jar_smoke_%d_%d.json" % [
			OS.get_process_id(), Time.get_ticks_usec(),
		])
	var now := int(Time.get_unix_time_from_system())
	camera.directory = save_path.get_basename() + "_photos"
	var load_result := LocalSave.load_state_result(now, save_path, tuning)
	var save_load_error_message: String = ""
	if load_result.status == LocalSave.LoadStatus.OK:
		game_state = load_result.state
		_reconcile_content_state()
		_away_seconds = now - game_state.last_simulated_unix_seconds
		_return_pending = _away_seconds >= 30
		_simulation_caught_up = _advance_simulation_to(now)
		if load_result.recovered_from_backup:
			push_warning(load_result.message)
	elif load_result.status == LocalSave.LoadStatus.NOT_FOUND:
		game_state = GameState.create_new(now, tuning)
		_reconcile_content_state()
		_simulation_caught_up = true
	else:
		game_state = GameState.create_new(now, tuning)
		_reconcile_content_state()
		_simulation_caught_up = true
		_saving_enabled = false
		save_load_error_message = tr("SAVE_LOAD_FAILED") + "\n\n" + load_result.message
		push_warning("Local save was preserved but could not be loaded: %s" % load_result.message)

	journal.bind(game_state, content_catalog, tuning, camera)
	_sync_plant_views()
	_apply_content_presentation()
	_update_hud()
	_is_initialized = true
	_maybe_welcome()
	if save_load_error_message.is_empty():
		_save_game()
	else:
		_show_save_error(save_load_error_message)


func _sync_plant_views() -> void:
	var state_by_id: Dictionary = {}
	for plant_state in game_state.plants:
		state_by_id[plant_state.instance_id] = plant_state

	for instance_id in _plant_views.keys():
		if state_by_id.has(instance_id):
			continue
		var removed_view: PlantView = _plant_views[instance_id]
		if is_instance_valid(removed_view):
			removed_view.queue_free()
		_plant_views.erase(instance_id)

	for plant_state in game_state.plants:
		var plant_view: PlantView
		if _plant_views.has(plant_state.instance_id):
			plant_view = _plant_views[plant_state.instance_id]
		else:
			plant_view = plant_scene.instantiate() as PlantView
			if plant_view == null:
				push_error("The configured Plant scene must use PlantView as its root script.")
				continue
			plant_bounds.add_child(plant_view)
			plant_view.name = plant_state.instance_id
			plant_view.fit_garden(tuning.reproduction_canonical_plant_bounds_size)
			plant_view.inspected.connect(_on_inspected)
			plant_view.petted.connect(_on_petted)
			plant_view.friend_touch.connect(_on_friend_touch)
			plant_view.drag_finished.connect(_on_plant_drag_finished)
			plant_view.position_canonicalized.connect(_on_plant_position_canonicalized)
			plant_view.bind_plant(plant_state.instance_id, plant_state.position_normalized)
			_plant_views[plant_state.instance_id] = plant_view
		var definition := content_catalog.get_variant(plant_state.variant_id)
		plant_view.apply_presentation(
			definition,
			plant_state.get_lifecycle_stage(tuning),
			plant_state.wetness,
		)
		plant_view.show_details(plant_state, _has_sparkles(plant_state.instance_id))
		plant_view.set_interaction_enabled(_can_touch_jar())


func _on_plant_drag_finished(instance_id: String, normalized_center: Vector2) -> void:
	if not _saving_enabled or not _simulation_caught_up:
		return
	var plant_state := game_state.find_plant(instance_id)
	if plant_state == null:
		return
	if not _advance_to_now([instance_id]):
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	plant_state.position_normalized = normalized_center.clamp(Vector2.ZERO, Vector2.ONE)
	game_state.moved_friend = true
	_update_hud()
	_save_game()


func _on_plant_position_canonicalized(
	instance_id: String,
	normalized_center: Vector2,
) -> void:
	if not _saving_enabled or not _simulation_caught_up:
		return
	var plant_state := game_state.find_plant(instance_id)
	if plant_state == null:
		return
	if not _advance_to_now([instance_id]):
		return
	plant_state.position_normalized = normalized_center
	_update_hud()
	_save_game()


func _on_simulation_timer_timeout() -> void:
	_advance_to_now()


func _on_water_button_pressed(small: bool = false) -> void:
	if not _saving_enabled or _background_actions_suspended:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	GardenSimulator.apply_watering(game_state, tuning, small)
	_sync_plant_views()
	_update_hud()
	for view: PlantView in _plant_views.values():
		view.react_to_water()
	water_effects.play_pour()
	sounds.cue(GardenAudio.POUR)
	_show_toast(tr("CARE_SMALL" if small else "TOAST_WATERED"))
	_save_game()


func _on_stall_button_pressed() -> void:
	if not _saving_enabled or _background_actions_suspended:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	_refresh_stall()
	stall_panel.open_panel()


func _on_buy_plant_requested(variant_id: StringName) -> void:
	if not _saving_enabled:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	if _stall_state_changed_during_last_advance:
		_show_toast(tr("TOAST_STALL_UPDATED"))
		return
	var definition := content_catalog.get_variant(variant_id)
	if definition == null or variant_id not in game_state.discovered_variant_ids:
		_show_toast(tr("TOAST_DISCOVER_FIRST"))
		return
	if game_state.plants.size() >= _get_active_capacity():
		_show_toast(tr("TOAST_JAR_FULL"))
		return
	if game_state.coins < definition.young_buy_price:
		_show_toast(tr("TOAST_NOT_ENOUGH_COINS"))
		return

	game_state.coins -= definition.young_buy_price
	game_state.spawn_plant_with_context(
		variant_id,
		GardenSimulator.open_position(game_state, tuning),
		game_state.last_simulated_unix_seconds,
		tuning,
		PlantState.SOURCE_PURCHASE,
	)
	_sync_plant_views()
	_update_hud()
	_show_toast(tr("TOAST_PLANT_JOINED") % _localized_content_name(definition))
	_save_game()
	_refresh_stall()


func _on_sell_plant_requested(instance_id: String) -> void:
	if not _saving_enabled:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	if _stall_state_changed_during_last_advance:
		_show_toast(tr("TOAST_STALL_UPDATED"))
		return
	var plant_state := game_state.find_plant(instance_id)
	if plant_state == null:
		return
	if not game_state.can_sell_plant(plant_state):
		_show_toast(tr("BLOB_FAVORITED" if plant_state.favorite else "TOAST_ANCHOR_PROTECTED"))
		_refresh_stall()
		return
	var definition := content_catalog.get_variant(plant_state.variant_id)
	var sell_value: int = 1
	if (
		plant_state.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.ADULT
		and definition != null
	):
		sell_value = definition.adult_sell_value
	if plant_state.birth_source == PlantState.SOURCE_RECOVERY:
		sell_value = 0
	if not game_state.remove_plant(instance_id, tuning):
		return
	game_state.coins += sell_value
	_sync_plant_views()
	_update_hud()
	_show_toast(tr("TOAST_SOLD") % sell_value)
	_save_game()
	_refresh_stall()


func _on_jar_action_requested(jar_id: StringName) -> void:
	if not _saving_enabled:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	if _stall_state_changed_during_last_advance:
		_show_toast(tr("TOAST_STALL_UPDATED"))
		return
	var definition := content_catalog.get_jar(jar_id)
	if definition == null:
		return
	if game_state.plants.size() > definition.capacity:
		_show_toast(tr("TOAST_JAR_CAPACITY_BLOCKED"))
		return
	if not game_state.owns_jar(jar_id):
		if game_state.coins < definition.price:
			_show_toast(tr("TOAST_NOT_ENOUGH_COINS"))
			return
		game_state.coins -= definition.price
		game_state.owned_jar_ids.append(jar_id)
	game_state.active_jar_id = jar_id
	_show_toast(tr("TOAST_USING_JAR") % _localized_content_name(definition))
	_apply_content_presentation()
	_update_hud()
	_save_game()
	_refresh_stall()


func _on_environment_action_requested(environment_id: StringName) -> void:
	if not _saving_enabled:
		return
	if not _advance_to_now():
		_show_toast(tr("TOAST_CATCHING_UP"))
		return
	if _stall_state_changed_during_last_advance:
		_show_toast(tr("TOAST_STALL_UPDATED"))
		return
	var definition := content_catalog.get_environment(environment_id)
	if definition == null:
		return
	if not game_state.owns_environment(environment_id):
		if game_state.coins < definition.price:
			_show_toast(tr("TOAST_NOT_ENOUGH_COINS"))
			return
		game_state.coins -= definition.price
		game_state.owned_environment_ids.append(environment_id)
	GardenSimulator.settle_environment_change(
		game_state,
		environment_id,
		game_state.last_simulated_unix_seconds,
	)
	_apply_content_presentation()
	_update_hud()
	_show_toast(tr("TOAST_MOVED_ENVIRONMENT") % _localized_content_name(definition))
	_save_game()
	_refresh_stall()


func _on_autosave_timer_timeout() -> void:
	_checkpoint_and_save()


func _checkpoint_and_save(cancel_active_drags: bool = false) -> void:
	var pending_drag_positions: Dictionary = {}
	var excluded_instance_ids: Array[String] = []
	if cancel_active_drags:
		for instance_id in _plant_views:
			var plant_view: PlantView = _plant_views[instance_id]
			if not is_instance_valid(plant_view) or not plant_view.is_dragging():
				continue
			pending_drag_positions[instance_id] = plant_view.get_normalized_center()
			excluded_instance_ids.append(instance_id)
			plant_view.cancel_active_drag()
	var caught_up := _advance_to_now(excluded_instance_ids)
	if caught_up:
		for instance_id in pending_drag_positions:
			var plant_state := game_state.find_plant(instance_id)
			if plant_state != null:
				plant_state.position_normalized = pending_drag_positions[instance_id]
	_save_game()


func _advance_to_now(excluded_position_instance_ids: Array[String] = []) -> bool:
	if game_state == null:
		return false
	_stall_state_changed_during_last_advance = false
	_sync_positions_from_views(excluded_position_instance_ids)
	var previous_count := game_state.plants.size()
	var previous_coins := game_state.coins
	var previous_grown := game_state.grew_up
	var previous_discoveries := game_state.discovery_ids.duplicate()
	var was_caught_up := _simulation_caught_up
	_simulation_caught_up = _advance_simulation_to(int(Time.get_unix_time_from_system()))
	_sync_plant_views()
	if _simulation_caught_up and not was_caught_up:
		_canonicalize_views_after_catch_up()
	_update_hud()
	_maybe_welcome()
	if game_state.plants.size() > previous_count:
		var newcomer: PlantState = game_state.plants.back()
		for plant in game_state.plants:
			var view: PlantView = _plant_views.get(plant.instance_id)
			if view != null:
				view.notice_arrival(newcomer.position_normalized.x - plant.position_normalized.x)
	if not camera.visible and not journal.visible and not stall_panel.visible:
		var earned := game_state.coins - previous_coins
		var discovery_name := _get_new_discovery_name(previous_discoveries)
		if not discovery_name.is_empty():
			var arrival := game_state.find_plant(game_state.arrival_ids.back()) if not game_state.arrival_ids.is_empty() else null
			if arrival != null:
				details.celebrate(arrival.position_normalized)
			_show_toast(_with_coins(tr("TOAST_NEW_DISCOVERY") % discovery_name, earned))
			sounds.cue(GardenAudio.BELL)
		elif game_state.plants.size() > previous_count:
			var family: bool = game_state.plants.back().birth_source == PlantState.SOURCE_REPRODUCTION
			_show_toast(_with_coins(tr("BIRTH_CELEBRATE" if family else "TOAST_NEW_PLANT"), earned))
		elif game_state.grew_up > previous_grown:
			_show_toast(_with_coins(tr("GROW_CELEBRATE") % (game_state.grew_up - previous_grown), earned))
		elif earned > 0:
			_show_toast(tr("COIN_GAIN") % earned)
	if stall_panel.visible and _get_stall_state_signature() != _stall_presented_signature:
		_stall_state_changed_during_last_advance = true
		_refresh_stall()
	return _simulation_caught_up


func _advance_simulation_to(target_unix_seconds: int) -> bool:
	var known_varieties := game_state.discovered_variant_ids.size()
	var known_traits := game_state.discovered_trait_ids.size()
	var caught_up := _advance_slot_to(game_state, target_unix_seconds)
	var other := game_state.other_garden
	if other != null:
		caught_up = _advance_slot_to(other, target_unix_seconds) and caught_up
		game_state.order_new_discoveries(known_varieties, known_traits)
	return caught_up


func _advance_slot_to(slot: GameState, target: int) -> bool:
	var jar := content_catalog.get_jar(slot.active_jar_id)
	var place := content_catalog.get_environment(slot.active_environment_id)
	for batch in MAX_SIMULATION_BATCHES_PER_UPDATE:
		var checkpoint := slot.last_simulated_unix_seconds
		if checkpoint >= target:
			break
		GardenSimulator.advance_to(slot, target, tuning, content_catalog, jar, place)
		if slot.last_simulated_unix_seconds <= checkpoint:
			break
	return slot.last_simulated_unix_seconds >= target


func _on_stall_panel_visibility_changed() -> void:
	_set_background_actions_suspended(stall_panel.visible or journal.visible or camera.visible)


func _on_stall_panel_close_requested() -> void:
	call_deferred("_restore_stall_button_focus")


func _on_stall_refresh_applied() -> void:
	if game_state != null:
		_stall_presented_signature = _get_stall_state_signature()


func _set_background_actions_suspended(suspended: bool) -> void:
	if suspended == _background_actions_suspended:
		return
	_background_actions_suspended = suspended
	journal_button.disabled = suspended or not _saving_enabled
	guide.disabled = journal_button.disabled
	_set_care_disabled(guide.disabled)
	for view: PlantView in _plant_views.values():
		if is_instance_valid(view):
			view.set_interaction_enabled(_can_touch_jar())
	if suspended:
		_water_button_was_disabled = water_button.disabled
		_stall_button_was_disabled = stall_button.disabled
		_water_button_focus_mode_before_stall = water_button.focus_mode
		_stall_button_focus_mode_before_stall = stall_button.focus_mode
		water_button.disabled = true
		stall_button.disabled = true
		water_button.focus_mode = Control.FOCUS_NONE
		stall_button.focus_mode = Control.FOCUS_NONE
	else:
		water_button.disabled = _water_button_was_disabled
		stall_button.disabled = _stall_button_was_disabled
		water_button.focus_mode = _water_button_focus_mode_before_stall
		stall_button.focus_mode = _stall_button_focus_mode_before_stall


func _restore_stall_button_focus() -> void:
	if (
		not _background_actions_suspended
		and is_instance_valid(stall_button)
		and not stall_button.disabled
		and stall_button.focus_mode != Control.FOCUS_NONE
	):
		stall_button.grab_focus()


func _save_game() -> void:
	if not _saving_enabled:
		return
	_sync_positions_from_views()
	var error := LocalSave.save_state(game_state, save_path, tuning)
	if error != OK:
		_saving_enabled = false
		var message := tr("SAVE_WRITE_FAILED") % error
		push_error(message)
		_show_save_error(message)


func _sync_positions_from_views(excluded_instance_ids: Array[String] = []) -> void:
	for instance_id in _plant_views:
		var plant_view: PlantView = _plant_views[instance_id]
		if not is_instance_valid(plant_view):
			continue
		if (
			not _simulation_caught_up
			or instance_id in excluded_instance_ids
			or plant_view.is_dragging()
		):
			continue
		var plant_state := game_state.find_plant(instance_id)
		if plant_state != null:
			plant_state.position_normalized = plant_view.get_normalized_center()


func _canonicalize_views_after_catch_up() -> void:
	for plant_state in game_state.plants:
		var plant_view: PlantView = _plant_views.get(plant_state.instance_id)
		if is_instance_valid(plant_view):
			plant_view.set_normalized_center(plant_state.position_normalized)


func _get_active_jar_definition() -> JarDefinition:
	return content_catalog.get_jar(game_state.active_jar_id) if game_state != null else null


func _get_active_environment_definition() -> EnvironmentDefinition:
	return content_catalog.get_environment(game_state.active_environment_id) if game_state != null else null


func _get_active_capacity() -> int:
	var jar_definition := _get_active_jar_definition()
	return jar_definition.capacity if jar_definition != null else 12


func _reconcile_content_state() -> void:
	_reconcile_slot(game_state)
	if game_state.other_garden != null:
		_reconcile_slot(game_state.other_garden)


func _reconcile_slot(slot: GameState) -> void:
	if content_catalog.get_variant(slot.pinned_variant_id) == null:
		slot.pinned_variant_id = &""
	var active_jar := content_catalog.get_jar(slot.active_jar_id)
	if active_jar == null:
		active_jar = content_catalog.get_jar(GameState.DEFAULT_JAR_ID)
		if active_jar == null:
			active_jar = _get_first_jar_definition()
		if active_jar != null:
			slot.active_jar_id = active_jar.id
	if active_jar != null and not slot.owns_jar(active_jar.id):
		slot.owned_jar_ids.append(active_jar.id)

	var active_environment := content_catalog.get_environment(slot.active_environment_id)
	if active_environment == null:
		active_environment = content_catalog.get_environment(GameState.DEFAULT_ENVIRONMENT_ID)
		if active_environment == null:
			active_environment = _get_first_environment_definition()
		if active_environment != null:
			slot.active_environment_id = active_environment.id
	if (
		active_environment != null
		and not slot.owns_environment(active_environment.id)
	):
		slot.owned_environment_ids.append(active_environment.id)
	slot.ensure_minimum_recovery(tuning, slot.last_simulated_unix_seconds)


func _get_first_jar_definition() -> JarDefinition:
	for definition in content_catalog.jars:
		if definition != null:
			return definition
	return null


func _get_first_environment_definition() -> EnvironmentDefinition:
	for definition in content_catalog.environments:
		if definition != null:
			return definition
	return null


func _get_new_discovery_name(previous_discoveries: Array) -> String:
	for variant_id in game_state.discovery_ids:
		if variant_id in previous_discoveries:
			continue
		var definition := content_catalog.get_variant(variant_id)
		return _localized_content_name(definition) if definition != null else String(variant_id)
	return ""


func _refresh_stall() -> void:
	if not is_instance_valid(stall_panel) or game_state == null:
		return
	stall_panel.refresh(game_state, content_catalog, tuning, _get_active_capacity())


func _get_stall_state_signature() -> String:
	var plant_parts: Array[String] = []
	for plant in game_state.plants:
		plant_parts.append("%s:%s:%d" % [
			plant.instance_id,
			String(plant.variant_id),
			int(plant.get_lifecycle_stage(tuning)),
		])
	return "%d|%s|%s|%s|%s|%s|%s" % [
		game_state.coins,
		String(game_state.active_jar_id),
		String(game_state.active_environment_id),
		str(game_state.discovered_variant_ids),
		str(game_state.owned_jar_ids),
		str(game_state.owned_environment_ids),
		",".join(plant_parts),
	]


func _update_hud() -> void:
	if game_state == null:
		return
	var jar_definition := _get_active_jar_definition()
	var environment_definition := _get_active_environment_definition()
	var capacity := jar_definition.capacity if jar_definition != null else 12
	coins_label.text = tr("UI_HUD_COINS") % game_state.coins
	var water_state_key := "WATER_%s" % GardenSimulator.get_water_state_label(
		game_state,
		tuning,
	).to_upper().replace(" ", "_")
	meter.value = game_state.water_level
	var forecast := GardenSimulator.moisture_forecast(game_state, tuning, content_catalog)
	water_label.tooltip_text = tr(water_state_key)
	if forecast > 0:
		water_label.tooltip_text += "  ·  " + journal.duration(forecast)
	dew_button.visible = game_state.dew_available
	dew_button.tooltip_text = tr("DEW_HINT")
	capacity_label.text = tr("UI_HUD_CAPACITY") % [game_state.plants.size(), capacity]
	water_effects.set_level(game_state.water_level)

	var weather_label := (
		_localized_resource_key(
			environment_definition,
			&"weather_label_key",
			environment_definition.local_weather_label,
		)
		if environment_definition != null
		else tr("ENV_FOREST_WEATHER")
	)
	var environment_snapshot := EnvironmentProvider.get_environment_with_timezone_bias(
		int(Time.get_unix_time_from_system()),
		weather_label,
		tuning.day_start_hour,
		tuning.day_end_hour,
		game_state.simulation_timezone_bias_minutes,
	)
	var light_key := (
		"LIGHT_DAY"
		if environment_snapshot.light_state == EnvironmentProvider.DAY
		else "LIGHT_NIGHT"
	)
	light_label.text = "%s • %s" % [tr(light_key), weather_label]
	var night: bool = environment_snapshot.light_state == EnvironmentProvider.NIGHT
	night_tint.set_night(night)
	_update_interactions(night, capacity)
	_fit_care_labels()
	journal.update_live()
	_update_browser_book()


func _fit_care_labels() -> void:
	if not is_node_ready() or game_state == null:
		return
	for button: Button in [water_label, pinned]:
		var full := button.tooltip_text
		var font := button.get_theme_font("font")
		var width := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font")).x
		var padding := button.get_theme_stylebox("normal").get_minimum_size().x
		var available := button.size.x - padding - button.icon.get_width() - button.get_theme_constant("h_separation")
		if width <= available or button.size.x <= 0:
			button.text = full
		elif button == water_label:
			button.text = full.get_slice("  ·  ", 0)
		else:
			button.text = tr("PINNED_SHORT")


## The desktop shell only mirrors public, localized garden details. Keep
## nicknames, the save and all decisions about timers and clues in the game.
func _update_browser_book() -> void:
	if _browser_book == null or not _browser_book.visible or game_state == null:
		return
	var entries: Array[Dictionary] = []
	for variant in content_catalog.plant_variants:
		if variant != null:
			var found := game_state.discovered_variant_ids.find(variant.id)
			entries.append({
				"id": variant.id, "order": found,
				"name": _localized_content_name(variant) if found >= 0 else tr("UI_UNKNOWN_VARIANT"),
			})
	var clue := tr("INTRO_RECIPE" if game_state.welcome_pending else "J_CLUES")
	var target := content_catalog.get_variant(game_state.pinned_variant_id)
	if target != null:
		clue = tr(target.undiscovered_hint_key)
		if game_state.welcome_pending and target.id == tuning.welcome_variant:
			clue = tr("INTRO_RECIPE")
	_browser_book.update(JSON.stringify({
		"garden": tr("J_KICKER") % [game_state.garden_number, _localized_content_name(_get_active_environment_definition())],
		"arrival": tr("CLUE_FULL") if game_state.plants.size() >= _get_active_capacity() else journal.arrival_time(),
		"pair": paired.text if paired.visible else "",
		"pinned": target.id if target != null else "",
		"clue": clue,
		"condition": pinned.tooltip_text if target != null else "",
		"entries": entries,
	}))


func _apply_content_presentation() -> void:
	var environment_definition := _get_active_environment_definition()
	sounds.configure(environment_definition, game_state.sound_enabled and _saving_enabled)
	if environment_definition != null:
		night_tint.habitat = environment_definition.visual_style
		sky.color = environment_definition.sky_color
		mist.color = Color(environment_definition.accent_color, 0.08)
		background_far.texture = environment_definition.get("far_texture") as Texture2D
		background_mid.texture = environment_definition.get("mid_texture") as Texture2D
		background_front.texture = environment_definition.get("front_texture") as Texture2D
		indoor_window.visible = environment_definition.visual_style == &"indoor"
		rainforest_vines.visible = environment_definition.visual_style == &"rainforest"

	var jar_definition := _get_active_jar_definition()
	if jar_definition != null:
		details.moss_glass = jar_definition.moss_trim
		var back_style := glass_back.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		back_style.bg_color = jar_definition.glass_fill_color
		glass_back.add_theme_stylebox_override("panel", back_style)
		var outline_style := jar_outline.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		outline_style.border_color = jar_definition.glass_border_color
		jar_outline.add_theme_stylebox_override("panel", outline_style)


func _show_toast(message: String) -> void:
	if not is_node_ready():
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_label.text = message
	toast_panel.modulate.a = 1.0
	toast_panel.show()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(toast_panel.hide)


func _show_save_error(message: String) -> void:
	journal.hide()
	camera.hide()
	guide.disabled = true
	_set_care_disabled(true)
	journal_button.disabled = true
	sounds.configure(null, false)
	simulation_timer.stop()
	autosave_timer.stop()
	if stall_panel.visible:
		stall_panel.close_panel()
	water_button.disabled = true
	stall_button.disabled = true
	water_button.focus_mode = Control.FOCUS_NONE
	stall_button.focus_mode = Control.FOCUS_NONE
	for plant_view in _plant_views.values():
		if is_instance_valid(plant_view):
			(plant_view as PlantView).set_interaction_enabled(false)
	save_error_message.text = message
	save_error_overlay.show()
	call_deferred("_focus_save_error_close_button")


func _focus_save_error_close_button() -> void:
	if save_error_overlay.visible:
		save_error_close_button.grab_focus()


func _on_save_error_close_pressed() -> void:
	get_tree().quit()


func _can_touch_jar() -> bool:
	return _saving_enabled and _simulation_caught_up and not _background_actions_suspended


func _has_sparkles(instance_id: String) -> bool:
	return instance_id in game_state.arrival_ids or (
		instance_id in _spotlight and Time.get_ticks_msec() < _spotlight_until
	)


func _cheer_pair(pair: Dictionary) -> void:
	for plant in [pair.first, pair.second]:
		var view: PlantView = _plant_views.get(plant.instance_id)
		if view != null and not view.is_dragging():
			view.react_to_pet()


func _update_interactions(night: bool, capacity: int) -> void:
	if game_state.pinned_variant_id in game_state.discovered_variant_ids:
		game_state.pinned_variant_id = &""
	var pairs := GardenSimulator.refresh_pairs(game_state, tuning, capacity, content_catalog)
	var keys: Array[String] = []
	var next_chance := INF
	var first_chance := false
	_pair_member = ""
	for pair in pairs:
		keys.append(pair.key)
		pair.fraction = clampf(pair.progress / pair.seconds, 0.0, 1.0) if pair.can_finish else 0.0
		if pair.can_finish and pair.remaining < next_chance:
			next_chance = pair.remaining
			first_chance = pair.introductory
			_pair_member = pair.first.instance_id
		if pair.key not in _pair_keys and pair.progress < 2.0:
			_cheer_pair(pair)
	# A quiet, synchronized hop while waiting. Purely visual and never part
	# of the saved pair timer or the simulation's random stream.
	var now := Time.get_ticks_msec()
	if keys != _pair_keys or _next_play_ms == 0:
		_next_play_ms = now + 18000
	elif not night and not pairs.is_empty() and _can_touch_jar() and now >= _next_play_ms:
		_cheer_pair(pairs[floori(now / 23000.0) % pairs.size()])
		_next_play_ms = now + 23000
	_pair_keys = keys
	details.pairs = pairs
	details.decoration = game_state.decoration
	details.expect_visitor = game_state.plants.size() < capacity and GardenSimulator.welcome_ready(game_state, tuning) and (
		game_state.next_spawn_unix_seconds - game_state.last_simulated_unix_seconds <= 12
	)
	details.queue_redraw()

	var adults := 0
	for member in game_state.plants:
		var view: PlantView = _plant_views.get(member.instance_id)
		if view == null:
			continue
		view.pairing_available = game_state.plants.size() < capacity and GardenSimulator.can_reproduce(member, tuning)
		if view.pairing_available:
			adults += 1
		var closest := INF
		var direction := 0.0
		var toward_parent := false
		for neighbor in game_state.plants:
			if neighbor == member:
				continue
			var offset := neighbor.position_normalized - member.position_normalized
			var parent := (
				neighbor.instance_id in member.parent_instance_ids
				and member.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.YOUNG
			)
			var distance := offset.length_squared() - (2.0 if parent else 0.0)
			if distance < closest:
				closest = distance
				direction = offset.x
				toward_parent = parent
		view.set_garden_pose(night, direction, toward_parent,
			game_state.plants.size() <= 7 and closest > 0.038, closest < 0.048)

	var other := game_state.other_garden
	_guide_shows_other_garden = false
	# A clue and a pair have independent controls. The rim stays free for
	# time-sensitive news and the next step in the opening lesson.
	pinned.visible = game_state.pinned_variant_id != &""
	paired.visible = not pairs.is_empty()
	# Reserve the same space with or without a pin. Changing the jar bounds
	# can clamp a friend against the glass and change their saved position.
	tracking.custom_minimum_size.y = maxf(pinned.get_combined_minimum_size().y, paired.get_combined_minimum_size().y)
	if pinned.visible:
		pinned.tooltip_text = journal.clue_text()
	if paired.visible:
		if next_chance == INF:
			paired.text = tr("PAIR_TOO_LATE")
			_pair_member = pairs[0].first.instance_id
		else:
			paired.text = tr("PAIR_FIRST" if first_chance else "PAIR_NEXT") % journal.duration(next_chance)
	if not game_state.discovery_ids.is_empty():
		guide.text = tr("GUIDE_NEW")
	elif not game_state.arrival_ids.is_empty() or game_state.grew_old > 0:
		guide.text = tr("GUIDE_NEWS")
	elif other != null and other.has_news():
		_guide_shows_other_garden = true
		guide.text = tr("GUIDE_OTHER") % other.garden_number
	elif game_state.plants.size() >= capacity:
		guide.text = tr("CLUE_FULL")
	elif game_state.first_arrival_pending or GardenSimulator.welcome_ready(game_state, tuning):
		var key := "GUIDE_FIRST_WATER"
		if GardenSimulator.welcome_ready(game_state, tuning) or not game_state.welcome_pending and game_state.water_level > 0:
			if not pairs.is_empty():
				key = "GUIDE_VISITOR"
			elif adults >= 2:
				key = "GUIDE_FIRST_PAIR"
			else:
				key = "GUIDE_FIRST_PET" if game_state.met_friend else "GUIDE_FIRST_MEET"
				if &"pet" in game_state.journey:
					key = "GUIDE_FIRST_READY" if game_state.moved_friend else "GUIDE_FIRST_DRAG"
		var remaining := game_state.next_spawn_unix_seconds - game_state.last_simulated_unix_seconds
		guide.text = tr(key) % journal.duration(remaining)
	elif game_state.welcome_pending and game_state.active_environment_id == GameState.DEFAULT_ENVIRONMENT_ID:
		guide.text = tr("GUIDE_LATE")
	elif not pairs.is_empty():
		guide.text = tr("GUIDE_VISITOR") % journal.duration(game_state.next_spawn_unix_seconds - game_state.last_simulated_unix_seconds)
	elif adults >= 2:
		guide.text = tr("GUIDE_GROWN")
	elif other != null:
		guide.text = tr("GUIDE_PAGE") % [game_state.garden_number, _localized_content_name(_get_active_environment_definition())]
	else:
		guide.text = tr("GUIDE_TAP")


func _maybe_welcome() -> void:
	if not _return_pending or not _simulation_caught_up or not _saving_enabled:
		return
	# A player resuming inside Notes has already reached their news. Do not
	# reopen it as soon as they dismiss the journal.
	if journal.visible and journal.page == GardenJournal.Page.NOTES:
		_return_pending = false
		if game_state.has_news():
			journal.welcome(_away_seconds)
		return
	if not _can_touch_jar():
		return
	_return_pending = false
	if game_state.has_news():
		journal.welcome(_away_seconds)
		sounds.cue(GardenAudio.BELL)
	elif game_state.other_garden != null and game_state.other_garden.has_news():
		journal.open_page(GardenJournal.Page.GARDENS)


func _set_care_disabled(disabled: bool) -> void:
	for action in [coins_label, water_label, light_label, capacity_label, sip_button, dew_button, pinned, paired]:
		action.disabled = disabled


func _open_gardens() -> void:
	if _can_touch_jar() and _advance_to_now():
		journal.open_page(GardenJournal.Page.GARDENS)


func _open_journey() -> void:
	if _can_touch_jar() and _advance_to_now():
		journal.open_page(GardenJournal.Page.JOURNEY)


func _inspect_pair() -> void:
	if _pair_member != "":
		_on_inspected(_pair_member)


func _collect_dew() -> void:
	if not _can_touch_jar() or not game_state.dew_available or not _advance_to_now():
		return
	game_state.dew_available = false
	game_state.coins += tuning.dew_coins
	sounds.cue(GardenAudio.BELL)
	_show_toast(_with_coins(tr("DEW_FOUND"), tuning.dew_coins))
	_update_hud()
	_save_game()


func _with_coins(message: String, amount: int) -> String:
	if amount <= 0:
		return message
	return message + "   ·   " + tr("COIN_GAIN_ONE" if amount == 1 else "COIN_GAIN") % amount


func _on_petted(instance_id: String) -> void:
	var plant := game_state.find_plant(instance_id)
	if not _can_touch_jar() or plant == null:
		return
	game_state.met_friend = true
	var amount := game_state.earn(&"pet", tuning)
	_show_toast(_with_coins(tr("PET_" + String(plant.personality()).to_upper()), amount))
	_update_hud()
	_save_game()


func _on_friend_touch(first: String, second: String) -> void:
	if not _can_touch_jar():
		return
	var remaining := 0.0
	for id in [first, second]:
		var resident := game_state.find_plant(id)
		if resident == null:
			return
		if resident.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.OLD:
			_show_toast(tr("J_ELDER"))
			return
		remaining = maxf(remaining, tuning.young_duration_seconds - resident.lifecycle_elapsed_seconds)
		if resident.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.ADULT and not GardenSimulator.can_reproduce(resident, tuning):
			_show_toast(tr("J_RESTING"))
			return
	if game_state.plants.size() >= _get_active_capacity():
		_show_toast(tr("CLUE_FULL"))
	elif remaining > 0.0:
		_show_toast(tr("PAIR_YOUNG") % journal.duration(remaining))


func _open_guide() -> void:
	if not _can_touch_jar():
		return
	if _guide_shows_other_garden:
		journal.open_page(GardenJournal.Page.GARDENS)
	else:
		_open_journal()


func _open_journal() -> void:
	if _can_touch_jar() and _advance_to_now():
		journal.open_page()


func _on_inspected(instance_id: String) -> void:
	if _can_touch_jar() and _advance_to_now():
		if not game_state.met_friend:
			game_state.met_friend = true
			_update_hud()
			_save_game()
		journal.inspect(instance_id)


func _on_journal_closed() -> void:
	_restore_journal_focus.call_deferred()


func _restore_journal_focus() -> void:
	if _can_touch_jar():
		journal_button.grab_focus()


func _open_stall_from_journal(sales: bool = false) -> void:
	if not _saving_enabled:
		return
	journal.close()
	_refresh_stall()
	if sales:
		stall_panel.open_sales()
	else:
		stall_panel.open_collection()


func _on_clue_requested(variant_id: StringName) -> void:
	if not _saving_enabled or not _advance_to_now():
		return
	if variant_id == game_state.pinned_variant_id or variant_id == &"":
		game_state.pinned_variant_id = &""
	elif variant_id not in game_state.discovered_variant_ids and content_catalog.get_variant(variant_id) != null:
		game_state.pinned_variant_id = variant_id
	if stall_panel.visible:
		stall_panel.close_panel()
	_update_hud()
	_save_game()


func _on_news_read() -> void:
	if not _saving_enabled:
		return
	_spotlight.assign(game_state.arrival_ids)
	_spotlight_until = Time.get_ticks_msec() + 7500
	game_state.acknowledge_news()
	journal.close()
	_update_hud()
	_save_game()


func _on_nickname_requested(instance_id: String, value: String) -> void:
	var plant := game_state.find_relative(instance_id)
	if not _saving_enabled or plant == null or plant in game_state.ancestors:
		return
	plant.set_nickname(value)
	journal.refresh()
	_save_game()


func _on_favorite_requested(instance_id: String) -> void:
	var plant := game_state.find_relative(instance_id)
	if not _saving_enabled or plant == null or plant in game_state.ancestors:
		return
	plant.favorite = not plant.favorite
	_sync_plant_views()
	journal.refresh()
	_save_game()


func _on_retire_requested(instance_id: String) -> void:
	if not _saving_enabled or not _advance_to_now():
		return
	if game_state.retire_plant(instance_id, tuning):
		_sync_plant_views()
		_update_hud()
		journal.open_page(GardenJournal.Page.SANCTUARY)
		_save_game()


func _on_switch_requested() -> void:
	if not _saving_enabled or not _advance_to_now():
		return
	if game_state.other_garden == null and not game_state.unlock_garden(tuning):
		return
	_sync_positions_from_views()
	game_state = game_state.visit_other_garden()
	_spotlight.clear()
	journal.close()
	journal.bind(game_state, content_catalog, tuning, camera)
	_sync_plant_views()
	_apply_content_presentation()
	water_effects.set_level(game_state.water_level, false)
	_update_hud()
	_away_seconds = 0
	_return_pending = game_state.has_news()
	_maybe_welcome()
	_save_game()


func _on_decoration_requested(index: int) -> void:
	if not _saving_enabled or index < 0 or index >= tuning.decoration_unlocks.size():
		return
	if index >= GardenJournal.TRIM_KEYS.size() or game_state.discovered_variant_ids.size() < tuning.decoration_unlocks[index]:
		return
	game_state.decoration = index
	journal.close()
	_update_hud()
	_save_game()


func _on_sound_requested() -> void:
	if _saving_enabled:
		game_state.sound_enabled = not game_state.sound_enabled
		sounds.configure(_get_active_environment_definition(), game_state.sound_enabled)
		journal.refresh()
		_save_game()


func _set_photo_mode(enabled: bool) -> void:
	if enabled and (not _saving_enabled or stall_panel.visible or not _advance_to_now()):
		return
	if enabled:
		journal.close()
		toast_panel.hide()
	# Keep layout space so the jar never jumps between framing and capture.
	var alpha := 0.0 if enabled else 1.0
	$SafeArea/GameArea/BottomBar.modulate.a = alpha
	$SafeArea/GameArea/StatusBar.modulate.a = alpha
	guide.visible = not enabled
	details.show_hearts = not enabled
	details.queue_redraw()
	camera.visible = enabled
	if not enabled and _saving_enabled:
		journal.open_page(GardenJournal.Page.PHOTOS)


func _take_photo() -> void:
	toast_panel.hide()
	camera.capture()


func _on_photo_saved(success: bool) -> void:
	var amount := game_state.reward_photo(tuning) if success and _saving_enabled else 0
	_show_toast(_with_coins(tr("PHOTO_SAVED" if success else "PHOTO_ERROR"), amount))
	if amount > 0:
		_update_hud()
		_save_game()


func _localized_content_name(definition: Resource) -> String:
	if definition == null:
		return ""
	return _localized_resource_key(
		definition,
		&"display_name_key",
		str(definition.get("display_name")),
	)


func _localized_resource_key(
	definition: Resource,
	property_name: StringName,
	fallback: String,
) -> String:
	if definition == null:
		return fallback
	var raw_key: Variant = definition.get(property_name)
	if raw_key != null and not str(raw_key).is_empty():
		return tr(str(raw_key))
	return fallback
