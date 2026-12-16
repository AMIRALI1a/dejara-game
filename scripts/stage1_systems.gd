extends Node3D

const RaidController = preload("res://scripts/raid_controller.gd")
const SAVE_PATH := "user://dejara_save.cfg"

var main_ref: Variant
var raid: Variant
var hud: CanvasLayer
var resources_label: Label
var selected_label: Label
var message_label: Label
var tutorial_panel: PanelContainer
var tutorial_label: Label
var tutorial_button: Button
var action_panel: HBoxContainer
var main_actions_panel: PanelContainer
var collect_button: Button
var train_button: Button
var campaign_panel: PanelContainer
var battle_panel: PanelContainer
var battle_label: Label
var deploy_button: Button
var finish_button: Button

var gold: int = 500
var elixir: int = 500
var ember_ink: int = 0
var gems: int = 50
var gold_pending: int = 50
var elixir_pending: int = 50
var troop_count: int = 0
var army_capacity: int = 10
var tutorial_step: int = 0
var selected_building_type: String = ""
var current_level: int = 1
var campaign_stars: Array[int] = [0, 0, 0]
var rewarded_levels: Array[bool] = [false, false, false]
var economy_clock: float = 0.0
var battle_active: bool = false

func initialize(main_node: Node3D) -> void:
	main_ref = main_node
	_load_game()
	raid = RaidController.new()
	raid.name = "DīvCampaignBattle"
	add_child(raid)
	raid.progress_changed.connect(_on_battle_progress)
	raid.battle_finished.connect(_on_battle_finished)
	_build_hud()
	_refresh_hud()
	_update_tutorial()

func _process(delta: float) -> void:
	if battle_active:
		return
	economy_clock += delta
	if economy_clock >= 2.0:
		economy_clock = 0.0
		gold_pending = mini(gold_pending + 1, 1000)
		elixir_pending = mini(elixir_pending + 1, 1000)
		_refresh_hud()

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "Stage1HUD"
	add_child(hud)

	var top := PanelContainer.new()
	top.name = "ResourceBar"
	top.anchor_left = 0.02
	top.anchor_right = 0.98
	top.anchor_top = 0.015
	top.anchor_bottom = 0.13
	top.offset_left = 0.0
	top.offset_right = 0.0
	top.offset_top = 0.0
	top.offset_bottom = 0.0
	hud.add_child(top)
	var top_box := VBoxContainer.new()
	top.add_child(top_box)
	var title := Label.new()
	title.text = "دژآرا  |  سرزمین اَروان  |  ارگ سطح ۱"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	top_box.add_child(title)
	resources_label = Label.new()
	resources_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resources_label.add_theme_font_size_override("font_size", 15)
	top_box.add_child(resources_label)

	var bottom := PanelContainer.new()
	main_actions_panel = bottom
	bottom.name = "MainActions"
	bottom.anchor_left = 0.02
	bottom.anchor_right = 0.98
	bottom.anchor_top = 0.84
	bottom.anchor_bottom = 0.985
	hud.add_child(bottom)
	var bottom_box := VBoxContainer.new()
	bottom.add_child(bottom_box)
	selected_label = Label.new()
	selected_label.text = "برای دیدن اطلاعات، یک ساختمان یا مانع را لمس کن."
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.add_theme_font_size_override("font_size", 13)
	bottom_box.add_child(selected_label)
	action_panel = HBoxContainer.new()
	action_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_box.add_child(action_panel)
	collect_button = _make_button("جمع‌آوری منابع", Callable(self, "_on_collect_pressed"))
	train_button = _make_button("آموزش رزم‌آور", Callable(self, "_on_train_pressed"))
	collect_button.visible = false
	train_button.visible = false
	action_panel.add_child(collect_button)
	action_panel.add_child(train_button)
	var menu := HBoxContainer.new()
	menu.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_box.add_child(menu)
	menu.add_child(_make_button("راهنما", Callable(self, "_show_tutorial")))
	menu.add_child(_make_button("لشکرگاه دیوان", Callable(self, "_open_campaign")))
	menu.add_child(_make_button("ارتش", Callable(self, "_show_army")))
	message_label = Label.new()
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.add_theme_font_size_override("font_size", 12)
	bottom_box.add_child(message_label)

	tutorial_panel = PanelContainer.new()
	tutorial_panel.anchor_left = 0.12
	tutorial_panel.anchor_right = 0.88
	tutorial_panel.anchor_top = 0.22
	tutorial_panel.anchor_bottom = 0.52
	hud.add_child(tutorial_panel)
	var tutorial_box := VBoxContainer.new()
	tutorial_panel.add_child(tutorial_box)
	tutorial_label = Label.new()
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_box.add_child(tutorial_label)
	tutorial_button = _make_button("شروع آموزش", Callable(self, "_on_tutorial_button"))
	tutorial_box.add_child(tutorial_button)

	campaign_panel = PanelContainer.new()
	campaign_panel.anchor_left = 0.18
	campaign_panel.anchor_right = 0.82
	campaign_panel.anchor_top = 0.12
	campaign_panel.anchor_bottom = 0.82
	hud.add_child(campaign_panel)
	var campaign_box := VBoxContainer.new()
	campaign_panel.add_child(campaign_box)
	var campaign_title := Label.new()
	campaign_title.text = "لشکرگاه دیوان"
	campaign_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	campaign_box.add_child(campaign_title)
	for level in range(1, 4):
		var button := _make_button("مرحله %d  |  %d ستاره" % [level, campaign_stars[level - 1]], Callable(self, "_on_level_pressed").bind(level))
		button.name = "CampaignLevel%d" % level
		campaign_box.add_child(button)
	campaign_box.add_child(_make_button("بازگشت", Callable(self, "_close_campaign")))

	battle_panel = PanelContainer.new()
	battle_panel.anchor_left = 0.12
	battle_panel.anchor_right = 0.88
	battle_panel.anchor_top = 0.63
	battle_panel.anchor_bottom = 0.98
	hud.add_child(battle_panel)
	var battle_box := VBoxContainer.new()
	battle_panel.add_child(battle_box)
	battle_label = Label.new()
	battle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	battle_box.add_child(battle_label)
	deploy_button = _make_button("استقرار رزم‌آور", Callable(self, "_on_deploy_pressed"))
	finish_button = _make_button("پایان نبرد و محاسبه ستاره‌ها", Callable(self, "_on_finish_pressed"))
	battle_box.add_child(deploy_button)
	battle_box.add_child(finish_button)

	campaign_panel.visible = false
	battle_panel.visible = false
	tutorial_panel.visible = tutorial_step < 5

func _make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 38.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	return button

func _refresh_hud() -> void:
	if resources_label == null:
		return
	resources_label.text = "زر %d (+%d)   |   اکسیر %d (+%d)   |   جوهر آذر %d   |   گوهر %d   |   نیرو %d/%d" % [gold, gold_pending, elixir, elixir_pending, ember_ink, gems, troop_count, army_capacity]
	if campaign_panel != null:
		for level in range(1, 4):
			var button := campaign_panel.find_child("CampaignLevel%d" % level, true, false) as Button
			if button != null:
				button.text = "مرحله %d  |  %d ستاره" % [level, campaign_stars[level - 1]]
				button.disabled = level > 1 and campaign_stars[level - 2] < 1

func on_building_selected(building_type: String, display_name: String, footprint: Vector2i) -> void:
	selected_building_type = building_type
	selected_label.text = "%s  |  %d×%d خانه" % [display_name, footprint.x, footprint.y]
	collect_button.visible = building_type == "GoldMine" or building_type == "ElixirCollector"
	train_button.visible = building_type == "Barracks"
	if building_type == "GoldMine":
		collect_button.text = "برداشت زر"
	elif building_type == "ElixirCollector":
		collect_button.text = "برداشت اکسیر"
	if building_type == "Barracks":
		train_button.text = "آموزش رزم‌آور (۵۰ اکسیر)"
	if building_type == "Citadel":
		message_label.text = "ارگ قلب دهکده است؛ با ارتقای آن سازه‌های تازه باز می‌شوند."
	elif building_type == "ArmyCamp":
		message_label.text = "ظرفیت اردوگاه: %d نیرو." % army_capacity

func on_obstacle_selected(display_text: String) -> void:
	selected_building_type = ""
	selected_label.text = display_text
	collect_button.visible = false
	train_button.visible = false

func _on_collect_pressed() -> void:
	if selected_building_type == "GoldMine":
		var amount: int = mini(gold_pending, 1000 - gold)
		gold += amount
		gold_pending -= amount
		message_label.text = "%d زر به خزانه منتقل شد." % amount
		if tutorial_step == 1:
			tutorial_step = 2
	elif selected_building_type == "ElixirCollector":
		var amount: int = mini(elixir_pending, 1000 - elixir)
		elixir += amount
		elixir_pending -= amount
		message_label.text = "%d اکسیر به انبار منتقل شد." % amount
		if tutorial_step == 2:
			tutorial_step = 3
	_refresh_hud()
	_update_tutorial()
	_save_game()

func _on_train_pressed() -> void:
	if selected_building_type != "Barracks":
		return
	if troop_count >= army_capacity:
		message_label.text = "اردوگاه ظرفیت خالی ندارد."
		return
	if elixir < 50:
		message_label.text = "برای آموزش رزم‌آور به ۵۰ اکسیر نیاز داری."
		return
	elixir -= 50
	troop_count += 1
	message_label.text = "یک رزم‌آور آموزش دید و به اردوگاه پیوست."
	if tutorial_step == 3:
		tutorial_step = 4
	_refresh_hud()
	_update_tutorial()
	_save_game()

func _show_army() -> void:
	message_label.text = "ارتش آماده: %d رزم‌آور از ظرفیت %d." % [troop_count, army_capacity]

func _show_tutorial() -> void:
	tutorial_panel.visible = true
	_update_tutorial()

func _update_tutorial() -> void:
	if tutorial_label == null:
		return
	var copy := [
		"به سرزمین اَروان خوش آمدی. در این آموزش، دهکده‌ات را آماده می‌کنی و نخستین نبرد را انجام می‌دهی.",
		"گام ۱ از ۴: معدن زر را لمس کن و دکمه «برداشت زر» را بزن.",
		"گام ۲ از ۴: چشمه اکسیر را لمس کن و اکسیر تولیدشده را برداشت کن.",
		"گام ۳ از ۴: پادگان را لمس کن و یک رزم‌آور آموزش بده.",
		"گام ۴ از ۴: لشکرگاه دیوان را باز کن و نخستین پایگاه دیوان را شکست بده.",
		"آموزش اولیه تمام شد. حالا می‌توانی دهکده را گسترش بدهی و مراحل بعدی دیوان را فتح کنی."
	]
	tutorial_label.text = copy[clampi(tutorial_step, 0, copy.size() - 1)]
	tutorial_button.text = "شروع آموزش" if tutorial_step == 0 else ("بستن راهنما" if tutorial_step >= 5 else "راهنما فعال است")
	tutorial_button.disabled = tutorial_step > 0 and tutorial_step < 5
	tutorial_panel.visible = tutorial_step < 5 or tutorial_panel.visible

func _on_tutorial_button() -> void:
	if tutorial_step == 0:
		tutorial_step = 1
		_update_tutorial()
	elif tutorial_step >= 5:
		tutorial_panel.visible = false
	_save_game()

func _open_campaign() -> void:
	if battle_active:
		return
	tutorial_panel.visible = false
	campaign_panel.visible = true
	_refresh_hud()

func _close_campaign() -> void:
	campaign_panel.visible = false
	tutorial_panel.visible = tutorial_step < 5

func _on_level_pressed(level: int) -> void:
	if level > 1 and campaign_stars[level - 2] < 1:
		message_label.text = "برای باز کردن این مرحله، مرحله قبلی را با حداقل یک ستاره تمام کن."
		return
	if troop_count <= 0:
		message_label.text = "ابتدا در پادگان حداقل یک رزم‌آور آموزش بده."
		return
	_start_raid(level)

func _start_raid(level: int) -> void:
	current_level = level
	campaign_panel.visible = false
	battle_active = true
	main_actions_panel.visible = false
	for child in main_ref.get_children():
		if child is Node3D and child != self:
			child.visible = false
	if main_ref.camera_rig != null:
		main_ref.camera_rig.camera.current = false
	raid.setup_level(level)
	battle_panel.visible = true
	deploy_button.visible = true
	finish_button.visible = true
	battle_label.text = "لشکرگاه دیوان - مرحله %d\nتخریب: ۰٪  |  هسته دیوان سالم" % level
	message_label.text = "با دکمه استقرار، رزم‌آورها را وارد میدان کن. محدودیت زمانی وجود ندارد."
	_refresh_hud()

func _on_deploy_pressed() -> void:
	if not battle_active or troop_count <= 0:
		message_label.text = "نیروی آماده‌ای برای استقرار نداری."
		return
	if raid.deploy_troop():
		troop_count -= 1
		message_label.text = "رزم‌آور وارد میدان شد."
		_refresh_hud()
		_save_game()

func _on_finish_pressed() -> void:
	if battle_active:
		raid.finish_battle()

func _on_battle_progress(percent: int, core_is_destroyed: bool, destroyed: int, total: int) -> void:
	if battle_label != null:
		var core_text := "هسته نابود شد" if core_is_destroyed else "هسته سالم"
		battle_label.text = "لشکرگاه دیوان - مرحله %d\nتخریب: %d٪  |  %s  |  %d/%d سازه" % [current_level, percent, core_text, destroyed, total]

func _on_battle_finished(stars: int, percent: int, core_is_destroyed: bool) -> void:
	if not battle_active:
		return
	var reward_gold: int = 250 * current_level
	var reward_elixir: int = 200 * current_level
	if stars > 0 and not rewarded_levels[current_level - 1]:
		gold += reward_gold
		elixir += reward_elixir
		rewarded_levels[current_level - 1] = true
	campaign_stars[current_level - 1] = maxi(campaign_stars[current_level - 1], stars)
	var star_text := "★".repeat(stars) + "☆".repeat(3 - stars)
	battle_label.text = "نبرد پایان یافت\n%s  |  تخریب %d٪\nپاداش نخستین پیروزی: %d زر و %d اکسیر" % [star_text, percent, reward_gold if stars > 0 else 0, reward_elixir if stars > 0 else 0]
	deploy_button.visible = false
	finish_button.text = "بازگشت به دهکده"
	if finish_button.pressed.is_connected(_on_finish_pressed):
		finish_button.pressed.disconnect(_on_finish_pressed)
	if not finish_button.pressed.is_connected(_return_to_village):
		finish_button.pressed.connect(_return_to_village)
	message_label.text = "برای ادامه، به دهکده برگرد."
	if tutorial_step == 4 and stars > 0:
		tutorial_step = 5
		_update_tutorial()
	_refresh_hud()
	_save_game()

func _return_to_village() -> void:
	battle_active = false
	raid.visible = false
	for child in main_ref.get_children():
		if child is Node3D and child != self:
			child.visible = true
	if main_ref.camera_rig != null:
		main_ref.camera_rig.camera.current = true
	battle_panel.visible = false
	main_actions_panel.visible = true
	tutorial_panel.visible = tutorial_step < 5
	finish_button.text = "پایان نبرد و محاسبه ستاره‌ها"
	if finish_button.pressed.is_connected(_return_to_village):
		finish_button.pressed.disconnect(_return_to_village)
	if not finish_button.pressed.is_connected(_on_finish_pressed):
		finish_button.pressed.connect(_on_finish_pressed)
	_refresh_hud()
	_save_game()

func _save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("village", "gold", gold)
	config.set_value("village", "elixir", elixir)
	config.set_value("village", "ember_ink", ember_ink)
	config.set_value("village", "gems", gems)
	config.set_value("village", "gold_pending", gold_pending)
	config.set_value("village", "elixir_pending", elixir_pending)
	config.set_value("army", "troop_count", troop_count)
	config.set_value("tutorial", "step", tutorial_step)
	config.set_value("campaign", "stars", campaign_stars)
	config.set_value("campaign", "rewarded", rewarded_levels)
	config.save(SAVE_PATH)

func _load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	gold = int(config.get_value("village", "gold", gold))
	elixir = int(config.get_value("village", "elixir", elixir))
	ember_ink = int(config.get_value("village", "ember_ink", ember_ink))
	gems = int(config.get_value("village", "gems", gems))
	gold_pending = int(config.get_value("village", "gold_pending", gold_pending))
	elixir_pending = int(config.get_value("village", "elixir_pending", elixir_pending))
	troop_count = int(config.get_value("army", "troop_count", troop_count))
	tutorial_step = int(config.get_value("tutorial", "step", tutorial_step))
	var saved_stars: Array = config.get_value("campaign", "stars", campaign_stars)
	var saved_rewards: Array = config.get_value("campaign", "rewarded", rewarded_levels)
	for i in range(mini(3, saved_stars.size())):
		campaign_stars[i] = int(saved_stars[i])
	for i in range(mini(3, saved_rewards.size())):
		rewarded_levels[i] = bool(saved_rewards[i])
