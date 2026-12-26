class_name GardenJournal
extends Control


signal nickname_requested(instance_id: String, value: String)
signal favorite_requested(instance_id: String)
signal retire_requested(instance_id: String)
signal switch_requested
signal decoration_requested(index: int)
signal news_read
signal sound_requested
signal unpin_requested
signal collection_requested
signal camera_requested
signal dismissed

enum Page { NOTES, GARDENS, SANCTUARY, PHOTOS, BLOB }
const TAB_KEYS := ["J_NOTES", "J_GARDENS", "J_SANCTUARY", "J_PHOTOS"]
const TRIM_KEYS := ["TRIM_PLAIN", "TRIM_DAISIES", "TRIM_LANTERNS", "TRIM_STARS"]
const PLANT := preload("res://scenes/plant.tscn")
const CAMERA := preload("res://assets/icons/camera.svg")

var state: GameState
var tuning: MvpTuning
var catalog: ContentCatalog
var album: GardenAlbum
var page := Page.NOTES
var selected_id := ""
var _photo_index := 0
var _status: Label
var _name_edit: LineEdit
var _track: Label
var _schedule: Label
var _welcome := false
var _away_seconds := 0
var _last_notes := ""
var _trail: Array[String] = []
var _return_page := Page.NOTES
var _last_stage := -1
var _sanctuary_offset := 0

@onready var title: Label = %Title
@onready var kicker: Label = %Kicker
@onready var tabs: GridContainer = %Tabs
@onready var rows: VBoxContainer = %Rows
@onready var scroll: ScrollContainer = %Scroll
@onready var close_button: Button = %Close


func _ready() -> void:
	close_button.pressed.connect(close)
	for i in TAB_KEYS.size():
		var tab := _button(tabs, tr(TAB_KEYS[i]), open_page.bind(i), TAB_KEYS[i])
		tab.toggle_mode = true
		tab.theme_type_variation = &"PrimarySegmentButton"
	tabs.resized.connect(_layout_tabs)
	_layout_tabs()


func _layout_tabs() -> void:
	var needed := 0.0
	for child in tabs.get_children():
		needed += child.get_combined_minimum_size().x + 10
	tabs.columns = 4 if tabs.size.x > needed else 2


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		back()
		get_viewport().set_input_as_handled()


func bind(garden: GameState, content: ContentCatalog, balance: MvpTuning, photos: GardenAlbum) -> void:
	state = garden
	catalog = content
	tuning = balance
	album = photos


func close() -> void:
	if not visible:
		return
	hide()
	_welcome = false
	dismissed.emit()


func back() -> void:
	if page == Page.BLOB and not _trail.is_empty():
		selected_id = _trail.pop_back()
		_rebuild()
	elif page == Page.BLOB and _return_page != Page.BLOB:
		open_page(_return_page)
	else:
		close()


func welcome(away_seconds: int = 0) -> void:
	_away_seconds = away_seconds
	open_page(Page.NOTES, true)


func open_page(target: Page = Page.NOTES, returning: bool = false) -> void:
	_welcome = returning
	page = target
	_trail.clear()
	if page == Page.PHOTOS:
		_photo_index = 0
	if page == Page.SANCTUARY:
		_sanctuary_offset = 0
	show()
	_rebuild()


func inspect(instance_id: String) -> void:
	if state.find_relative(instance_id) == null:
		return
	if visible and page == Page.BLOB:
		_trail.append(selected_id)
	else:
		_trail.clear()
		_return_page = page if visible else Page.BLOB
	selected_id = instance_id
	page = Page.BLOB
	show()
	_rebuild()


func refresh() -> void:
	if visible:
		_rebuild.call_deferred(true)


func _rebuild(preserve_scroll: bool = false) -> void:
	if not visible or state == null:
		return
	var previous := scroll.scroll_vertical if preserve_scroll else 0
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_status = null
	_name_edit = null
	_track = null
	_schedule = null
	for i in tabs.get_child_count():
		var tab := tabs.get_child(i) as Button
		tab.set_pressed_no_signal(page == i)
	kicker.text = tr("J_KICKER") % [state.garden_number, _name(catalog.get_environment(state.active_environment_id))]
	title.text = tr("J_BOOK")
	_last_notes = _notes_key()
	match page:
		Page.NOTES:
			_notes()
		Page.GARDENS:
			_gardens()
		Page.SANCTUARY:
			_sanctuary()
		Page.PHOTOS:
			_photos()
		Page.BLOB:
			_details()
	scroll.set_deferred("scroll_vertical", previous)
	if not preserve_scroll:
		close_button.grab_focus.call_deferred()


func _notes_key() -> String:
	var other := state.other_garden
	return str([state.arrival_ids, state.discovery_ids, state.grew_up, state.grew_old,
		state.discovered_variant_ids.size(), state.discovered_trait_ids.size(), state.pinned_variant_id,
		other.plants.size() if other != null else 0, other != null and other.has_news()])


func update_live() -> void:
	if not visible:
		return
	if page == Page.BLOB:
		var plant := state.find_relative(selected_id)
		# Finishing a growth stage must not discard an in-progress nickname.
		var typing := is_instance_valid(_name_edit) and _name_edit.has_focus()
		if plant != null and not typing and int(plant.get_lifecycle_stage(tuning)) != _last_stage:
			refresh()
		elif is_instance_valid(_status) and plant != null:
			_status.text = _status_text(plant)
	elif page in [Page.NOTES, Page.GARDENS, Page.SANCTUARY]:
		if _notes_key() != _last_notes:
			refresh()
		else:
			if is_instance_valid(_track):
				_track.text = clue_text()
			if is_instance_valid(_schedule):
				_schedule.text = _arrival_time()


func _news() -> void:
	var box := _card()
	if _welcome:
		title.text = tr("J_WELCOME")
		if _away_seconds > 0:
			kicker.text += "    ·    " + tr("J_AWAY") % duration(_away_seconds)
	_text(box, tr("J_NEWS"), true)
	var counts: Array[String] = []
	if state.arrival_ids.size() > 0:
		counts.append(tr("J_ARRIVED") % state.arrival_ids.size())
	if state.grew_up > 0:
		counts.append(tr("J_GREW") % state.grew_up)
	if state.grew_old > 0:
		counts.append(tr("J_AGED") % state.grew_old)
	if not counts.is_empty():
		_text(box, "    ·    ".join(counts))
	var featured := _featured_arrival()
	if featured != null:
		var row := _row(box)
		_portrait(row, featured, true)
		var introduction := VBoxContainer.new()
		introduction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		introduction.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(introduction)
		var definition := catalog.get_variant(featured.variant_id)
		if featured.variant_id in state.discovery_ids:
			_text(introduction, tr("J_FOUND") % _variant(featured.variant_id), true)
		else:
			_text(introduction, tr("J_NEW_FRIEND"), true)
		if featured.trait_id != &"":
			_text(introduction, tr("J_RARE") % tr("TRAIT_" + String(featured.trait_id).to_upper()))
		elif definition != null:
			_text(introduction, tr(definition.description_key))
		_button(introduction, _display(featured), inspect.bind(featured.instance_id), "View_" + featured.instance_id)
	for id in state.discovery_ids:
		if featured == null or featured.variant_id != id:
			_text(box, tr("J_FOUND") % _variant(id), true)
	_new_rewards(box)
	_button(box, tr("J_SHOW" if featured != null else "J_READ"), news_read.emit, "ReadNews")
	for id in state.arrival_ids:
		var member := state.find_plant(id)
		if member != null and member != featured:
			_relative_row(box, member)


func _earned_here(threshold: int) -> bool:
	# Both gardens share the ordered collection, but each has its own unread finds.
	return (threshold > 0 and threshold <= state.discovered_variant_ids.size()
		and state.discovered_variant_ids[threshold - 1] in state.discovery_ids)


func _new_rewards(box: Control) -> void:
	if state.other_garden == null and _earned_here(tuning.second_garden_discoveries):
		_button(box, tr("J_OPEN_READY"), open_page.bind(Page.GARDENS), "SeeGarden")
	for i in range(1, mini(TRIM_KEYS.size(), tuning.decoration_unlocks.size())):
		if _earned_here(tuning.decoration_unlocks[i]):
			var reward := tr("J_NEW_TRIM") % tr(TRIM_KEYS[i])
			_button(box, reward, open_page.bind(Page.GARDENS), "SeeTrim%d" % i)


func _featured_arrival() -> PlantState:
	var first: PlantState
	for id in state.arrival_ids:
		var member := state.find_plant(id)
		if member == null:
			continue
		if member.variant_id in state.discovery_ids:
			return member
		if first == null or (first.trait_id == &"" and member.trait_id != &""):
			first = member
	return first


func _notes() -> void:
	if state.has_news():
		_news()
	var guide := _card()
	var jar := catalog.get_jar(state.active_jar_id)
	if state.pinned_variant_id != &"":
		_text(guide, tr("CLUE_TITLE"), true)
		var target := catalog.get_variant(state.pinned_variant_id)
		if target != null:
			_text(guide, tr(target.undiscovered_hint_key))
		_track = _text(guide, clue_text())
		_text(guide, tr("CLUE_CARE") % ceili(tuning.light_memory_seconds / 3600.0))
		_button(guide, tr("CLUE_DROP"), unpin_requested.emit, "Unpin")
	elif jar != null and state.plants.size() >= jar.capacity:
		_text(guide, tr("CLUE_FULL"), true)
		_text(guide, tr("J_FULL"))
		_button(guide, tr("J_SANCTUARY"), open_page.bind(Page.SANCTUARY), "ViewSanctuary")
	else:
		_text(guide, tr("J_FIND"), true)
		_text(guide, tr("J_START"))
		_schedule = _text(guide, _arrival_time())
		_button(guide, tr("J_CLUES"), collection_requested.emit, "OpenCollection")
	var progress := _card()
	_text(progress, tr("J_PROGRESS") % [state.discovered_variant_ids.size(), catalog.plant_variants.size()], true)
	_next_goal(progress)
	_text(progress, tr("J_TRAITS") % [state.discovered_trait_ids.size(), PlantState.TRAITS.size()])
	for trait_id in state.discovered_trait_ids:
		_text(progress, tr("TRAIT_" + String(trait_id).to_upper()))
	_button(progress, tr("J_REWARDS"), open_page.bind(Page.GARDENS), "ViewRewards")
	if state.plants.size() > state.arrival_ids.size():
		var residents := _card()
		_text(residents, tr("J_RESIDENTS"), true)
		for plant in state.plants:
			if plant.instance_id not in state.arrival_ids:
				_relative_row(residents, plant)


func _arrival_time() -> String:
	var key := "J_FIRST" if state.first_arrival_pending else "J_NEXT_VISITOR"
	return tr(key) % duration(state.next_spawn_unix_seconds - state.last_simulated_unix_seconds)


func _next_goal(parent: Control) -> void:
	var count := state.discovered_variant_ids.size()
	if state.other_garden == null and count >= tuning.second_garden_discoveries:
		_text(parent, tr("J_OPEN_READY"), true)
		return
	var target := tuning.second_garden_discoveries if state.other_garden == null else 0
	var reward := tr("J_SECOND")
	for i in mini(TRIM_KEYS.size(), tuning.decoration_unlocks.size()):
		var needed := tuning.decoration_unlocks[i]
		if needed > count and (target == 0 or needed < target):
			target = needed
			reward = tr(TRIM_KEYS[i])
	if target > count:
		_text(parent, tr("J_NEXT") % [reward, count, target])
	elif count >= catalog.plant_variants.size():
		_text(parent, tr("J_COMPLETE"), true)


func clue_text() -> String:
	var clue := GardenSimulator.clue_for(state, tuning, catalog, state.pinned_variant_id)
	if clue.is_empty():
		return tr("J_START")
	var recipe: PlantMutationRecipe = clue.recipe
	var paired: bool = not recipe.allows_environmental
	match String(clue.reason):
		"place":
			return tr("CLUE_PLACE") % _name(catalog.get_environment(recipe.required_environment_id))
		"full":
			return tr("CLUE_FULL")
		"parents":
			var names: Array[String] = []
			for id in recipe.required_parent_variant_ids:
				names.append(_variant(id))
			return tr("CLUE_PARENTS") % " + ".join(names)
		"pair":
			return tr("CLUE_PAIR")
		"settling":
			return tr("CLUE_WAIT")
		"light":
			return tr("CLUE_LIGHT_" + String(recipe.required_light_state).to_upper())
		"water":
			var key := "CLUE_PAIR_WATER" if paired else "CLUE_WATER"
			return tr(key) % [_water(clue.profile.water_state), _water(recipe.required_water_state)]
	return tr("CLUE_MATCH_PAIR") if paired else tr("CLUE_MATCH")


func _gardens() -> void:
	var home := _card()
	var here := catalog.get_environment(state.active_environment_id)
	_text(home, tr("J_CURRENT") % [state.garden_number, _name(here)], true)
	_text(home, tr("J_SEPARATE"))
	var count := state.discovered_variant_ids.size()
	if state.other_garden != null:
		var other := state.other_garden
		var there := catalog.get_environment(other.active_environment_id)
		_text(home, tr("J_OTHER") % [other.garden_number, _name(there), other.plants.size()])
		if other.has_news():
			_text(home, tr("J_OTHER_NEWS"))
		_button(home, tr("J_VISIT") % other.garden_number, switch_requested.emit, "VisitGarden")
	elif count >= tuning.second_garden_discoveries:
		_button(home, tr("J_OPEN"), switch_requested.emit, "OpenGarden")
	else:
		_text(home, tr("J_LOCK") % [count, tuning.second_garden_discoveries])
	var box := _card()
	_text(box, tr("J_TRIMS") % [count, catalog.plant_variants.size()], true)
	for i in mini(TRIM_KEYS.size(), tuning.decoration_unlocks.size()):
		var name_text := tr(TRIM_KEYS[i])
		var needed := tuning.decoration_unlocks[i]
		if i == state.decoration:
			name_text = tr("TRIM_ACTIVE") % name_text
		elif count < needed:
			name_text = tr("TRIM_LOCK") % [name_text, needed]
		var choose := _button(box, name_text, decoration_requested.emit.bind(i), "Trim%d" % i)
		choose.disabled = i == state.decoration or count < needed
	var sounds := _card()
	_text(sounds, tr("J_AMBIENCE"), true)
	_button(sounds, tr("J_MUTE" if state.sound_enabled else "J_UNMUTE"), sound_requested.emit, "Sound")


func _sanctuary() -> void:
	var box := _card()
	_text(box, tr("J_SANCTUARY_COUNT") % state.sanctuary.size(), true)
	_text(box, tr("J_REST"))
	for plant in state.plants:
		if plant.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.OLD and not state.is_ecology_anchor(plant):
			_relative_row(box, plant)
	if state.sanctuary.is_empty():
		return
	var retired := _card()
	_text(retired, tr("J_RETIRED"), true)
	var total := state.sanctuary.size()
	for i in range(_sanctuary_offset, mini(total, _sanctuary_offset + 8)):
		_relative_row(retired, state.sanctuary[total - i - 1])
	if total > 8:
		_pager(retired, _sanctuary_offset, total, 8)


func _photos() -> void:
	var box := _card()
	var button := _button(box, tr("PHOTO_MODE"), camera_requested.emit, "Camera")
	button.icon = CAMERA
	_text(box, tr("PHOTO_LOCAL"))
	var photos := album.photos()
	if photos.is_empty():
		return
	_photo_index = clampi(_photo_index, 0, photos.size() - 1)
	var pic := Image.load_from_file(photos[_photo_index])
	if pic != null and not pic.is_empty():
		var preview := TextureRect.new()
		preview.custom_minimum_size.y = clampf(size.y * 0.48, 280, 720)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture = ImageTexture.create_from_image(pic)
		box.add_child(preview)
	else:
		_text(box, tr("PHOTO_ERROR"))
	_text(box, tr("PHOTO_NUMBER") % [_photo_index + 1, photos.size()])
	_pager(box, _photo_index, photos.size(), 1)


func _pager(box: VBoxContainer, offset: int, count: int, step: int) -> void:
	var bar := _row(box)
	_button(bar, tr("J_NEWER"), _paginate.bind(offset - step), "Newer").disabled = offset == 0
	_button(bar, tr("J_OLDER"), _paginate.bind(offset + step), "Older").disabled = offset + step >= count


func _paginate(offset: int) -> void:
	if page == Page.PHOTOS:
		_photo_index = offset
	else:
		_sanctuary_offset = offset
	_rebuild()


func _details() -> void:
	var plant := state.find_relative(selected_id)
	if plant == null:
		close()
		return
	_last_stage = int(plant.get_lifecycle_stage(tuning))
	var active := plant in state.plants
	var retired := plant in state.sanctuary
	if not _trail.is_empty() or _return_page != Page.BLOB:
		_button(rows, tr("J_BACK"), back, "Return")
	var box := _card()
	var hero := _row(box)
	_portrait(hero, plant)
	var intro := VBoxContainer.new()
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(intro)
	_text(intro, _display(plant), true)
	var stage := tr("STAGE_" + plant.get_lifecycle_stage_name(tuning).to_upper())
	if not active:
		stage = tr("J_RETIRED" if retired else "J_ANCESTOR")
	_text(intro, "%s  ·  %s" % [stage, _variant(plant.variant_id)])
	if plant.trait_id != &"":
		_text(box, tr("J_RARE") % tr("TRAIT_" + String(plant.trait_id).to_upper()), true)
	if active:
		_status = _text(box, _status_text(plant))
	if active or retired:
		var name_row := _row(box)
		var edit := LineEdit.new()
		_name_edit = edit
		edit.name = "Nickname"
		edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.custom_minimum_size.y = 56
		edit.placeholder_text = tr("J_NAME")
		edit.text = plant.nickname
		edit.max_length = PlantState.NAME_LIMIT
		edit.clear_button_enabled = true
		name_row.add_child(edit)
		edit.text_submitted.connect(_submit_name.bind(plant.instance_id))
		var save_name := func() -> void:
			nickname_requested.emit(plant.instance_id, edit.text)
		var save := _button(name_row, tr("J_SAVE_NAME"), save_name, "SaveName")
		save.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		save.custom_minimum_size.x = 116
		_button(box, tr("J_UNFAVORITE" if plant.favorite else "J_FAVORITE"),
			favorite_requested.emit.bind(plant.instance_id), "Favorite")
	var family := _card()
	_text(family, tr("J_FAMILY"), true)
	var place := _name(catalog.get_environment(plant.birth_environment_id))
	var light := tr("LIGHT_" + String(plant.birth_light_state).to_upper())
	var source := tr("BIRTH_" + String(plant.birth_source).to_upper())
	_text(family, tr("J_BIRTH") % [source, place, light, roundi(plant.birth_water_level * 100)])
	if plant.birth_recipe_id != &"":
		var variant := catalog.get_variant(plant.variant_id)
		if variant != null:
			_text(family, tr(variant.discovered_recipe_key))
	if not plant.parent_instance_ids.is_empty():
		_text(family, tr("J_PARENTS"), true)
		for i in plant.parent_instance_ids.size():
			var relative := state.find_relative(plant.parent_instance_ids[i])
			if relative != null:
				_relative_row(family, relative)
			elif i < plant.parent_variant_ids.size():
				_text(family, _variant(plant.parent_variant_ids[i]))
	var children: Array[PlantState] = []
	for group in [state.plants, state.sanctuary, state.ancestors]:
		for child in group:
			if selected_id in child.parent_instance_ids:
				children.append(child)
	if not children.is_empty():
		_text(family, tr("J_CHILDREN"), true)
		for child in children:
			_relative_row(family, child)
	if active and _last_stage == PlantState.LifecycleStage.OLD and not state.is_ecology_anchor(plant):
		var rest := _card()
		_text(rest, tr("J_RETIRE_INFO"))
		var move := _button(rest, tr("J_RETIRE"), Callable(), "Retire")
		move.pressed.connect(func() -> void:
			move.text = tr("J_CONFIRM")
			move.theme_type_variation = &"CoralButton"
			move.pressed.connect(retire_requested.emit.bind(plant.instance_id), CONNECT_ONE_SHOT)
		, CONNECT_ONE_SHOT)


func _submit_name(value: String, id: String) -> void:
	nickname_requested.emit(id, value)


func _status_text(plant: PlantState) -> String:
	var age := plant.lifecycle_elapsed_seconds
	var text := tr("J_STATUS") % [duration(age), roundi(plant.wetness * 100)]
	if plant.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.YOUNG:
		return text + "\n" + tr("J_GROW_TIME") % duration(tuning.young_duration_seconds - age)
	if plant.get_lifecycle_stage(tuning) == PlantState.LifecycleStage.OLD:
		return text + "\n" + tr("J_ELDER")
	if not GardenSimulator.can_reproduce(plant, tuning):
		return text + "\n" + tr("J_RESTING")
	var jar := catalog.get_jar(state.active_jar_id)
	if jar == null or state.plants.size() >= jar.capacity:
		return text + "\n" + tr("CLUE_FULL")
	var partners: Array[String] = []
	for pair in GardenSimulator.get_eligible_pairs(state, tuning, jar.capacity, catalog):
		if plant != pair.first and plant != pair.second:
			continue
		var progress := float(state.reproduction_pair_progress.get(pair.key, 0.0))
		var other: PlantState = pair.second if plant == pair.first else pair.first
		partners.append(tr("J_PAIRING") % [_display(other), duration(tuning.reproduction_attempt_seconds - progress)])
	if partners.is_empty():
		partners.append(tr("CLUE_PAIR"))
	return text + "\n" + tr("J_LIMIT") % (plant.reproduction_limit - plant.reproduction_count) + "\n" + "\n".join(partners)


func duration(seconds: float) -> String:
	if seconds >= 3600:
		return tr("J_HOURS") % [int(seconds / 3600), int(fmod(seconds, 3600.0) / 60)]
	if seconds >= 120:
		return tr("J_MINUTES") % ceili(seconds / 60)
	return tr("J_SECONDS") % maxi(0, ceili(seconds))


func _relative_row(parent: Control, plant: PlantState) -> void:
	var line := _row(parent)
	_portrait(line, plant)
	_button(line, _display(plant), inspect.bind(plant.instance_id), "View_" + plant.instance_id)


func _portrait(parent: Control, plant: PlantState, featured: bool = false) -> void:
	var center := Control.new()
	center.custom_minimum_size = Vector2(162, 155) if featured else Vector2(112, 98)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var preview := PLANT.instantiate() as PlantView
	center.add_child(preview)
	preview.pivot_offset = PlantView.VIEW_CENTER
	if featured:
		preview.scale = Vector2.ONE * 1.42
	preview.apply_variant_definition(catalog.get_variant(plant.variant_id))
	preview.set_interaction_enabled(false)
	preview.show_details(plant, plant.instance_id in state.arrival_ids)


func _display(plant: PlantState) -> String:
	if not plant.nickname.is_empty():
		return plant.nickname
	return "%s  ·  %d" % [_variant(plant.variant_id), plant.instance_id.get_slice("_", 1).to_int()]


func _variant(id: StringName) -> String:
	return _name(catalog.get_variant(id))


func _name(definition: Resource) -> String:
	return tr(definition.display_name_key) if definition != null else tr("UI_UNKNOWN_VARIANT")


func _water(id: StringName) -> String:
	return tr("WATER_" + String(id).to_upper())


func _card() -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"StallCard"
	rows.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	return box


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	return row


func _text(parent: Control, copy: String, heading: bool = false) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = &"JournalTitle" if heading else &"JournalBody"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = copy
	parent.add_child(label)
	return label


func _button(parent: Control, copy: String, action: Callable, key: String) -> Button:
	var button := Button.new()
	button.name = key
	button.custom_minimum_size.y = 56
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.theme_type_variation = &"StallActionButton"
	if key.begins_with("View_"):
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.text = copy
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button
