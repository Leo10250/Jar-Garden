extends SceneTree


const MAIN: PackedScene = preload("res://scenes/main.tscn")
const Main = preload("res://scripts/main.gd")
const SIZES := [Vector2i(640, 1136), Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(853, 1280)]
const TUNING: MvpTuning = preload("res://resources/prototype_mvp_tuning.tres")
var _failures := 0
var _paths: Array[String] = []
var _main: Main
var _viewport: SubViewport


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	_viewport = SubViewport.new()
	root.add_child(_viewport)
	_viewport.size = SIZES[0]
	await _pin_preserves_placement()
	await _first_bloom()
	await _touch_and_pairing()
	await _welcome_and_progression()
	await _return_to_full_jar()
	await _shared_discoveries()
	TranslationServer.set_locale("zh_CN")
	await _localized_ui()
	TranslationServer.set_locale(locale)
	_viewport.queue_free()
	await _settle()
	for path in _paths:
		for suffix in ["", LocalSave.BACKUP_SUFFIX, LocalSave.TEMP_SUFFIX]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	if _failures == 0:
		print("Journal, pairing, camera and two-garden integration tests passed.")
	quit(1 if _failures else 0)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _settle() -> void:
	for frame in 3:
		await process_frame


func _start(path: String, tuning: MvpTuning = TUNING) -> void:
	_paths.append(path)
	_main = MAIN.instantiate()
	_main.save_path = path
	_main.tuning = tuning
	_viewport.add_child(_main)
	_main.simulation_timer.stop()
	_main.autosave_timer.stop()


func _stop() -> void:
	_main.queue_free()
	await _settle()


func _press(key: String) -> void:
	var button := _main.journal.find_child(key, true, false) as Button
	_expect(button != null and button.is_visible_in_tree() and not button.disabled,
		"Expected an enabled journal button named %s." % key)
	if button != null:
		button.pressed.emit()
	await _settle()


func _touch(view: PlantView, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.pressed = pressed
	view._gui_input(touch)


func _move(view: PlantView, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.relative = relative
	view._gui_input(drag)


func _pin_preserves_placement() -> void:
	var path := TestTempPaths.make_path("jar_rim")
	_start(path)
	await _settle()
	var state := _main.game_state
	var view: PlantView = _main._plant_views[state.plants[0].instance_id]
	_touch(view, true)
	_move(view, Vector2(-900, 0))
	_touch(view, false)
	var baseline := state.plants[0].position_normalized
	var bounds := _main.plant_bounds.get_global_rect()
	for id in [&"leaf_cap", &""]:
		_main._on_clue_requested(id)
		await _settle()
		var saved := LocalSave.load_state_result(state.last_simulated_unix_seconds, path, TUNING)
		_expect(_main.plant_bounds.get_global_rect().is_equal_approx(bounds)
			and state.plants[0].position_normalized.is_equal_approx(baseline)
			and saved.state.plants[0].position_normalized.is_equal_approx(baseline),
			"Pinning or unpinning a clue must preserve a friend's position against the glass.")
	await _stop()


func _first_bloom() -> void:
	var path := TestTempPaths.make_path("first_bloom")
	_start(path)
	await _settle()
	var state := _main.game_state
	var book := _main.journal
	var a: PlantView = _main._plant_views[state.plants[0].instance_id]
	var b: PlantView = _main._plant_views[state.plants[1].instance_id]
	var personalities := {}
	for plant in state.plants:
		personalities[plant.personality()] = true
	_expect(personalities.size() == 5, "Each starting friend has a different personality.")
	_main.sip_button.pressed.emit()
	_expect(is_equal_approx(state.water_level, TUNING.water_level_per_press * TUNING.small_pour_fraction),
		"Small pours use the same care path with a smaller amount.")
	_main.water_button.pressed.emit()
	var meet := _main.guide.text
	_touch(a, true)
	_touch(a, false)
	await _settle()
	_expect(state.met_friend and meet != _main.guide.text and book.visible,
		"Meeting a friend advances the onboarding message.")
	_expect(book._growth != null and book._drops.size() == 5, "Young residents have a growth meter and five drops.")
	var caption := book._drops[0].get_parent().get_child(0) as Label
	_expect(caption.get_line_count() == 1, "The wetness label must not wrap vertically.")
	book.close()
	await _settle()
	var before := state.coins
	var point := a.position
	for attempt in 2:
		_touch(a, true)
		a._process(0.65)
		_touch(a, false)
	_expect(a._joy > 0 and not book.visible and a.position.is_equal_approx(point),
		"Holding to pet cannot inspect or move the friend on release.")
	_expect(state.coins == before + TUNING.journey_coins[&"pet"], "Repeat pets pay once.")
	_main.coins_label.pressed.emit()
	await _settle()
	_expect(book.page == GardenJournal.Page.JOURNEY and book.rows.size.x <= book.scroll.size.x + 1,
		"Coins lead to a readable journey on the smallest screen.")
	for card in book.rows.get_children():
		_expect(card.mouse_filter == Control.MOUSE_FILTER_PASS, "Touch swipes must reach the journal scroll area.")
	var collection := book.find_child("CollectionStamps", true, false)
	_expect(collection != null and collection.get_child_count() == _main.content_catalog.plant_variants.size(),
		"Journey illustrates every discovered and undiscovered shape.")
	book.close()
	_main._on_clue_requested(&"leaf_cap")
	await _settle()
	_expect(_main.pinned.text == tr("WELCOME_CLUE") and _main.guide.text.contains(
		book.duration(state.next_spawn_unix_seconds - state.last_simulated_unix_seconds)),
		"The pin leaves room for the first visitor countdown.")
	a.set_normalized_center(Vector2(0.22, 0.32))
	b.set_normalized_center(Vector2(0.54, 0.32))
	_touch(a, true)
	for i in 32:
		_move(a, Vector2(7, 0))
	_expect(a._social_time > 0 and b._social_time > 0 and not a._partner_glow,
		"Young friends show a brief reaction without an adult glow.")
	_touch(a, false)
	_expect(_main.details.pairs.is_empty() and _main.toast_label.text.begins_with(tr("PAIR_YOUNG") % ""),
		"Young contact explains when the friends will grow.")
	var due := state.next_spawn_unix_seconds
	_main._advance_simulation_to(due - 8)
	_main._sync_plant_views()
	_main._update_hud()
	await _settle()
	_expect(_main.details.expect_visitor and _main.paired.visible and _main.pinned.visible,
		"Countdown sparkles, a pin and the first pair coexist.")
	_expect(_main.paired.text == tr("PAIR_FIRST") % book.duration(
		TUNING.welcome_pair_seconds - float(state.reproduction_pair_progress.get(_main.details.pairs[0].key, 0.0))),
		"The first pair label uses actual simulation progress.")
	var original_age := state.plants[0].lifecycle_elapsed_seconds
	state.plants[0].lifecycle_elapsed_seconds = TUNING.young_duration_seconds + TUNING.adult_duration_seconds - 100
	_main._update_hud()
	_expect(_main.paired.text == tr("PAIR_TOO_LATE") and book._status_text(state.plants[0]).contains(
		tr("J_TOO_LATE") % book._display(state.plants[1])), "The jar and profile flag contacts that will age out.")
	state.plants[0].lifecycle_elapsed_seconds = original_age
	_main._advance_simulation_to(due)
	_main._sync_plant_views()
	_main._update_hud()
	await _settle()
	_expect(not _main.pinned.visible and _main.paired.visible and _main.guide.text == tr("GUIDE_NEW"),
		"Discovery clears the solved clue without hiding a pair.")
	_expect(not _main.details.expect_visitor and _main.dew_button.visible,
		"Arrival ends the anticipation and leaves a dewdrop.")
	before = state.coins
	_main.dew_button.pressed.emit()
	_main.dew_button.pressed.emit()
	_expect(state.coins == before + TUNING.dew_coins and not state.dew_available, "A dewdrop cannot be collected twice.")
	_main.guide.pressed.emit()
	await _settle()
	await _press("PinNext")
	_expect(state.pinned_variant_id != &"" and state.pinned_variant_id not in state.discovered_variant_ids,
		"Pin a new silhouette directly from the first discovery.")
	await _press("ReadNews")
	_expect(_main.pinned.visible and _main.paired.visible, "Reading news keeps both persistent controls.")
	_main.camera.saved.emit(false)
	_expect(&"photo" not in state.journey, "A failed photo never awards coins.")
	_main.camera.saved.emit(true)
	_expect(&"photo" in state.journey and &"leaf_cap" in state.photographed_variant_ids, "Successful photos record the varieties present.")
	_main.journal_button.pressed.emit()
	await _settle()
	await _press("Portrait_" + state.plants[1].instance_id)
	_expect(book.page == GardenJournal.Page.BLOB and book.selected_id == state.plants[1].instance_id,
		"Portraits themselves open the correct resident.")
	var stored := LocalSave.load_state_result(state.last_simulated_unix_seconds, path, TUNING)
	_expect(stored.state.met_friend and stored.state.journey == state.journey and not stored.state.dew_available,
		"Save the lesson, paid goals and spent dew.")
	await _stop()


func _touch_and_pairing() -> void:
	var path := TestTempPaths.make_path("journal_drag")
	_start(path)
	var state := _main.game_state
	_expect(_main.guide.text == tr("GUIDE_FIRST_WATER") % _main.journal.duration(
		state.next_spawn_unix_seconds - state.last_simulated_unix_seconds), "First visit explains the countdown.")
	# Load the file before layout settles. The original regression saved five
	# overlapping centers on launch and again when switching gardens.
	var stored := LocalSave.load_state_result(state.last_simulated_unix_seconds, path, TUNING)
	for i in 5:
		_expect(stored.state.plants[i].position_normalized.is_equal_approx(GameState.INITIAL_PLANT_CENTERS[i]),
			"First-frame save preserves each normalized center.")
	await _settle()
	var a: PlantView = _main._plant_views[state.plants[0].instance_id]
	var b: PlantView = _main._plant_views[state.plants[1].instance_id]
	var start := a.position
	_touch(a, true)
	_move(a, Vector2(5, 0))
	_move(a, Vector2(-5, 0))
	_touch(a, false)
	_expect(_main.journal.visible and _main.journal.selected_id == state.plants[0].instance_id,
		"Small hand tremors should inspect a blob.")
	_expect(start.is_equal_approx(a.position) and _main.water_button.disabled, "Tapping cannot nudge the resident.")
	await _settle()
	var editor := _main.journal.find_child("Nickname", true, false) as LineEdit
	editor.grab_focus()
	editor.text = "In progress"
	state.plants[0].lifecycle_elapsed_seconds = TUNING.young_duration_seconds
	_main._update_hud()
	await _settle()
	_expect(is_instance_valid(editor) and editor.text == "In progress", "Growth cannot erase a draft nickname.")
	_expect(_main.journal._stage_caption.text.begins_with(tr("STAGE_ADULT")) and not _main.journal._growth.visible,
		"While typing, the stage and growth meter agree with the adult status.")
	_main.journal.close()
	_touch(a, true)
	_move(a, Vector2(6, 0))
	_move(a, Vector2(6, 0))
	_touch(a, false)
	_expect(absf(a.position.x - start.x - 12) < 0.01, "Dragging keeps the whole movement after the tap threshold.")
	for plant in state.plants:
		plant.lifecycle_elapsed_seconds = TUNING.young_duration_seconds + 60
	_main._sync_plant_views()
	_main._update_hud()
	for size in SIZES:
		_viewport.size = size
		await _settle()
		a.set_normalized_center(Vector2(0.22, 0.32))
		b.set_normalized_center(Vector2(0.54, 0.32))
		_touch(a, true)
		for i in 32:
			_move(a, Vector2(7, 0))
		_expect(a._partner_glow and b._partner_glow, "Available adults glow together during contact.")
		_touch(a, false)
		_expect(not a._partner_glow and not b._partner_glow, "Only the true pair indicator remains after release.")
		_expect(_main.details.pairs.size() == 1, "Drag to contact creates a heart at %s." % size)
		_expect(not _main.journal.visible, "Dragging cannot trigger inspection.")
		_main._advance_simulation_to(state.last_simulated_unix_seconds + 20)
		_main._update_hud()
		var key := GameState.make_pair_key(state.plants[0].instance_id, state.plants[1].instance_id)
		_expect(state.reproduction_pair_progress.get(key, 0.0) >= 20.0, "Contact accrues real time.")
		_expect(not _main.details.pairs.is_empty() and _main.details.pairs[0].fraction > 0.0,
			"The heart uses the simulator's own progress.")
		_touch(a, true)
		_move(a, Vector2(-80, 0))
		_touch(a, false)
		_expect(_main.details.pairs.is_empty() and not state.reproduction_pair_progress.has(key),
			"Moving away clears the heart and progress immediately.")
		_main.journal_button.pressed.emit()
		await _settle()
		_expect(_main.journal_button.size.y >= 48 and _main.guide.size.y >= 48, "Journal controls are touch sized.")
		await _press("J_PHOTOS")
		await _press("Camera")
		_check_camera(size)
		_main.camera.exit_requested.emit()
		_main.journal.close()
		await _settle()
	_main.water_button.pressed.emit()
	_expect(a.accents.visible and a._joy > 0.0, "Watering provokes a happy reaction.")
	_main.water_effects.set_level(state.water_level, false)
	var pool := _main.water_level_visual.get_global_rect()
	var glass := _main.glass_back.get_global_rect()
	_expect(absf(pool.position.x - glass.position.x) <= 6 and absf(pool.end.y - glass.end.y) <= 6,
		"The painted water reaches the sides and bottom of the jar.")
	_expect(is_equal_approx(_main.water_level_visual.anchor_top, 1.0 - state.water_level),
		"Painting the curved base must preserve the logical surface height.")
	await _stop()


func _check_camera(size: Vector2i) -> void:
	var camera := _main.camera
	_expect(camera.visible and not _main.guide.visible and not _main.details.show_hearts,
		"Photo mode hides controls, progress and instructions.")
	_expect(camera.get_node("Safe") is SafeAreaContainer, "Camera controls respect safe insets.")
	for key in ["Shutter", "Done"]:
		var control := camera.find_child(key, true, false) as Button
		var rect := control.get_global_rect()
		_expect(rect.size.y >= 48 and rect.position.y > size.y * 0.75
			and Rect2(Vector2.ZERO, Vector2(size)).encloses(rect),
			"%s belongs fully inside the bottom of the portrait viewport %s." % [key, size])


func _welcome_and_progression() -> void:
	var path := TestTempPaths.make_path("journal_return")
	var now := int(Time.get_unix_time_from_system())
	var before := GameState.create_new(now - 240, TUNING, 0)
	var a := before.plants[0]
	var b := before.plants[1]
	a.reproduction_count = 1
	b.reproduction_count = 1
	a.lifecycle_elapsed_seconds = TUNING.young_duration_seconds + TUNING.adult_duration_seconds
	var baby := before.spawn_plant_with_context(
		&"moonbell", Vector2(0.5, 0.32), now - 240, TUNING, PlantState.SOURCE_REPRODUCTION,
		[a.instance_id, b.instance_id], [a.variant_id, b.variant_id], &"moonbell_moonlit",
	)
	_expect(LocalSave.save_state(before, path, TUNING) == OK, "Write the away fixture.")
	_start(path)
	await _settle()
	var state := _main.game_state
	var book := _main.journal
	_expect(book.visible and book.title.text == tr("J_WELCOME"), "Cold start shows a welcome after a real gap.")
	_expect(state.arrival_ids.size() == 2 and state.grew_up == 6, "One child, one visitor and six grown friends.")
	_expect(book.find_child("SeeTrim1", true, false) != null, "Discoveries announce the new decoration.")
	_main._paused_at = now - 180
	_main.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(not _main._return_pending, "Resuming inside Notes cannot queue a duplicate welcome.")
	_expect(_main.stall_button.disabled and _main.water_button.disabled, "A welcome blocks background taps.")
	await _press("View_" + baby.instance_id)
	_expect(book.selected_id == baby.instance_id, "A featured arrival is inspectable.")
	await _press("View_" + a.instance_id)
	_expect(book.selected_id == a.instance_id, "Follow the family link to a parent.")
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle()
	_expect(book.page == GardenJournal.Page.BLOB and book.selected_id == baby.instance_id,
		"Duplicate Android notifications go back exactly one family page.")
	var edit := book.find_child("Nickname", true, false) as LineEdit
	edit.text = "Dew"
	await _press("SaveName")
	_expect(book._stage_caption.text.contains(tr("PLANT_MOONBELL_NAME")),
		"A nicknamed friend still identifies their variety.")
	await _press("Favorite")
	_expect(state.find_plant(baby.instance_id).favorite and state.find_plant(baby.instance_id).nickname == "Dew",
		"Journal actions edit this resident.")
	await _press("Return")
	await _press("ReadNews")
	_expect(not book.visible and not state.has_news() and _main._has_sparkles(baby.instance_id),
		"Reading a welcome reveals highlighted arrivals in the jar.")
	_main.journal_button.pressed.emit()
	await _settle()
	await _press("OpenCollection")
	var stall := _main.stall_panel
	_expect(stall.visible and not book.visible, "Notes open the collection.")
	var item := stall.collection_rows.get_child(1) as StallItemCard
	_expect(item.clue_button.visible and item.clue_button.size.y >= 48, "Undiscovered entries have a touch target.")
	item.clue_button.pressed.emit()
	await _settle()
	_expect(state.pinned_variant_id == &"leaf_cap" and not stall.visible, "Pin a mystery from the collection.")
	_expect(_main.pinned.visible and _main.pinned.text == book.clue_text(), "Jar and journal hints agree.")
	_main.guide.pressed.emit()
	await _settle()
	await _press("Unpin")
	_expect(state.pinned_variant_id == &"", "Unpin from the journal.")
	await _press("J_GARDENS")
	_expect((book.find_child("Trim2", true, false) as Button).disabled, "Later decorations are still locked.")
	await _press("Trim1")
	_expect(state.decoration == 1 and _main.details.decoration == 1, "The first decoration is visible.")
	_main.stall_button.pressed.emit()
	await _settle()
	stall.market_button.pressed.emit()
	stall.sell_button.pressed.emit()
	await _settle()
	var favorite_card := stall.sell_rows.get_child(state.plants.find(state.find_plant(baby.instance_id))) as StallItemCard
	_expect(favorite_card.list_title.text == "Dew" and favorite_card.wide_action_button.disabled
		and favorite_card.compact_action_button.disabled, "The favorite cannot be sold in either layout.")
	stall.close_panel()
	_main._on_inspected(a.instance_id)
	await _settle()
	await _press("Retire")
	_expect(state.sanctuary.is_empty(), "Retirement requires confirmation.")
	await _press("Retire")
	_expect(book.page == GardenJournal.Page.SANCTUARY and state.sanctuary.size() == 1,
		"An elder can stay in the sanctuary.")
	await _press("View_" + a.instance_id)
	await _press("View_" + baby.instance_id)
	_expect(book.selected_id == baby.instance_id, "A retired parent still links to their child.")
	state.discover_variant(&"blush_color")
	await _press("J_GARDENS")
	await _press("Sound")
	await _press("OpenGarden")
	var second := _main.game_state
	_expect(second.garden_number == 2 and second.other_garden == state and not second.sound_enabled,
		"Opening a second garden keeps the shared preference.")
	_expect(second.decoration == 0 and not _main.details.moss_glass, "The new jar starts plain.")
	_main.water_button.pressed.emit()
	_expect(second.water_level > 0 and state.water_level == 0.0, "Water only the displayed jar.")
	_main.journal_button.pressed.emit()
	await _settle()
	await _press("J_PHOTOS")
	await _press("Camera")
	var frame := Image.create(18, 32, false, Image.FORMAT_RGBA8)
	frame.fill(Color.GOLD)
	var camera := _main.camera
	_expect(camera.save_frame(frame) and camera.save_frame(frame), "Store multiple unique local pictures.")
	var pictures := camera.photos()
	_expect(pictures.size() == 2 and Image.load_from_file(pictures[0]).get_size() == frame.get_size(),
		"Local album PNGs are readable.")
	camera.exit_requested.emit()
	await _settle()
	await _press("Older")
	await _press("Newer")
	var directory := camera.directory
	await _stop()
	_start(path)
	await _settle()
	second = _main.game_state
	_expect(second.garden_number == 2 and second.water_level > 0 and not second.sound_enabled,
		"Reload selects the correct garden and preferences.")
	_expect(_main.camera.photos() == pictures, "Reload does not lose the photo album.")
	_main.journal_button.pressed.emit()
	await _settle()
	await _press("J_GARDENS")
	await _press("VisitGarden")
	state = _main.game_state
	_expect(state.garden_number == 1 and state.decoration == 1 and state.sanctuary.size() == 1,
		"Garden, retirement and decoration are restored.")
	_expect(state.find_plant(baby.instance_id).nickname == "Dew" and state.find_plant(baby.instance_id).favorite,
		"Names and favorites survive a garden switch and restart.")
	await _stop()
	for picture in pictures:
		DirAccess.remove_absolute(picture)
	DirAccess.remove_absolute(directory)


func _return_to_full_jar() -> void:
	var path := TestTempPaths.make_path("full_return")
	var yesterday := int(Time.get_unix_time_from_system()) - 86400
	var state := GameState.create_new(yesterday, TUNING, 0)
	state.pinned_variant_id = &"moss_cushion"
	while state.plants.size() < 12:
		state.spawn_plant_with_context(&"base_common", Vector2(0.4, 0.2), yesterday,
			TUNING, PlantState.SOURCE_ENVIRONMENTAL)
	_expect(LocalSave.save_state(state, path, TUNING) == OK, "Prepare a full garden with unread visitors.")
	_start(path)
	await _settle()
	var book := _main.journal
	_expect(book.visible and book._schedule == null and not _main.paired.visible,
		"A full jar shows no visitor or breeding timer even with a pinned clue.")
	await _press("Unpin")
	_expect(is_instance_valid(book._forecast) and book._schedule == null,
		"Unpinning in a full jar preserves moisture information without advertising a visit.")
	await _press("ViewSanctuary")
	_expect(book.page == GardenJournal.Page.SANCTUARY, "The welcome offers an immediate home for elders.")
	await _press("J_NOTES")
	await _press("VisitMarket")
	_expect(not book.visible and _main.stall_panel.visible and _main.stall_panel.sell_button.button_pressed,
		"The market shortcut goes straight to the resident list.")
	_expect(_main.game_state.plants.size() == 12, "Viewing the choices cannot sell or retire anyone.")
	await _stop()


func _shared_discoveries() -> void:
	# Both jars can produce the same new variety while the app is away.
	# Simulating the visible garden first must never steal the earlier find.
	var path := TestTempPaths.make_path("journal_order")
	var settings: MvpTuning = TUNING.duplicate()
	settings.spawn_mutation_chance = 1.0
	settings.day_mutation_multiplier = 3.0
	settings.rare_trait_chance = 1.0
	var now := int(Time.get_unix_time_from_system())
	var start := now - 180
	var bias := roundi((43200.0 - start % 86400) / 60.0)
	var state := GameState.create_new(start, settings, bias)
	state.discover_variant(&"moonbell")
	state.discover_variant(&"blush_color")
	state.unlock_garden(settings)
	var other := state.other_garden
	state.next_spawn_unix_seconds = start + 86
	other.next_spawn_unix_seconds = start + 62
	GardenSimulator.apply_watering(state, settings)
	GardenSimulator.apply_watering(other, settings)
	_expect(LocalSave.save_state(state, path, settings) == OK, "Prepare a two-garden offline fixture.")
	_start(path, settings)
	await _settle()
	state = _main.game_state
	other = state.other_garden
	_expect(state.last_simulated_unix_seconds == other.last_simulated_unix_seconds
		and state.last_simulated_unix_seconds >= now, "Both gardens caught up on restart.")
	_expect(state.plants.back().variant_id == &"leaf_cap" and other.plants.back().variant_id == &"leaf_cap",
		"Both gardens grew the same new variety.")
	_expect(state.discovery_ids.is_empty() and other.discovery_ids == [&"leaf_cap"],
		"The earliest arrival receives the single discovery, even in the inactive garden.")
	_expect(state.discovered_trait_ids[0] == other.plants.back().trait_id, "Markings are chronological too.")
	# Leave the fourth discovery unread in garden two when the first earns the fifth.
	state.spawn_plant_with_context(
		&"moss_cushion", Vector2(0.2, 0.2), now, settings, PlantState.SOURCE_ENVIRONMENTAL,
	)
	_main.journal.refresh()
	await _settle()
	_expect(_main.journal.find_child("SeeTrim2", true, false) != null, "The fifth discovery announces the lanterns.")
	await _press("ReadNews")
	_main.guide.pressed.emit()
	await _settle()
	_expect(_main.journal.page == GardenJournal.Page.GARDENS, "News from the other garden leads to its visit button.")
	await _press("VisitGarden")
	_expect(_main.journal.visible and _main.journal.title.text == tr("J_WELCOME"), "Changing gardens reveals its discoveries.")
	_expect(_main.journal.find_child("SeeTrim2", true, false) == null, "Older news in the other garden cannot repeat the unlock.")
	await _stop()


func _localized_ui() -> void:
	_viewport.size = SIZES[0]
	_start(TestTempPaths.make_path("journal_zh"))
	await _settle()
	var book := _main.journal
	_main.journal_button.pressed.emit()
	await _settle()
	_expect(book.title.text == "花园手记", "The second locale reaches the journal.")
	for page in ["J_NOTES", "J_GARDENS", "J_SANCTUARY", "J_PHOTOS"]:
		await _press(page)
		_expect(book.rows.size.x <= book.scroll.size.x + 1.0, "No horizontal overflow on %s." % page)
		for tab in book.tabs.get_children():
			_expect(tab.size.y >= 48 and tab.size.x >= 48, "Journal tabs are touch sized.")
			_expect(tab.text != tab.name, "Journal tabs are translated.")
	await _stop()
