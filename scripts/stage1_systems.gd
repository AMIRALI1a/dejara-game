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
var tutorial_arrow: Label
var action_panel: HBoxContainer
var main_actions_panel: PanelContainer
var collect_button: Button
var train_button: Button
var campaign_button: Button
var army_button: Button
var army_panel: PanelContainer
var army_label: Label
var campaign_panel: PanelContainer
var battle_panel: PanelContainer
var battle_label: Label
var deploy_button: Button
var finish_button: Button
var contextual_info: Label
var guide_target: String = ""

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
	_update_tutorial_arrow()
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

	# Compact, fixed HUD zones leave the village visible in the middle.
	var profile := _panel(hud, "PlayerProfile", Vector2(0.015, 0.02), Vector2(0.25, 0.145))
	var profile_box := VBoxContainer.new()
	profile.add_child(profile_box)
	var profile_title := Label.new()
	profile_title.text = "دژآرا  |  بازیکن تازه‌وارد"
	profile_title.add_theme_font_size_override("font_size", 14)
	profile_box.add_child(profile_title)
	var level_label := Label.new()
	level_label.text = "ارگ مرکزی  •  سطح ۱"
	level_label.add_theme_font_size_override("font_size", 11)
	profile_box.add_child(level_label)

	var resources := _panel(hud, "ResourceStack", Vector2(0.72, 0.02), Vector2(0.985, 0.255))
	var resource_box := VBoxContainer.new()
	resources.add_child(resource_box)
	resources_label = Label.new()
	resources_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	resources_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resources_label.add_theme_font_size_override("font_size", 12)
	resource_box.add_child(resources_label)

	var left_menu := _panel(hud, "SocialMenu", Vector2(0.015, 0.30), Vector2(0.15, 0.68))
	var left_box := VBoxContainer.new()
	left_menu.add_child(left_box)
	left_box.add_child(_make_button("پیام‌ها", Callable(self, "_show_messages")))
	left_box.add_child(_make_button("راهنما", Callable(self, "_show_tutorial")))
	left_box.add_child(_make_button("ارتش", Callable(self, "_show_army")))

	var right_menu := _panel(hud, "UtilityMenu", Vector2(0.86, 0.37), Vector2(0.985, 0.51))
	var right_box := VBoxContainer.new()
	right_menu.add_child(right_box)
	right_box.add_child(_make_button("فروشگاه", Callable(self, "_show_store")))

	var battle_menu := _panel(hud, "BattleEntry", Vector2(0.015, 0.80), Vector2(0.15, 0.985))
	var battle_box := VBoxContainer.new()
	battle_menu.add_child(battle_box)
	campaign_button = _make_button("نبرد", Callable(self, "_open_campaign"))
	battle_box.add_child(campaign_button)

	var build_menu := _panel(hud, "BuildEntry", Vector2(0.86, 0.80), Vector2(0.985, 0.985))
	var build_box := VBoxContainer.new()
	build_menu.add_child(build_box)
	build_box.add_child(_make_button("ساخت", Callable(self, "_show_build_menu")))

	main_actions_panel = _panel(hud, "ContextActions", Vector2(0.25, 0.79), Vector2(0.75, 0.985))
	var bottom_box := VBoxContainer.new()
	main_actions_panel.add_child(bottom_box)
	selected_label = Label.new()
	selected_label.text = "برای انتخاب، یک ساختمان را لمس کن."
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selected_label.add_theme_font_size_override("font_size", 12)
	bottom_box.add_child(selected_label)
	contextual_info = Label.new()
	contextual_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contextual_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contextual_info.add_theme_font_size_override("font_size", 10)
	bottom_box.add_child(contextual_info)
	message_label = Label.new()
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.add_theme_font_size_override("font_size", 10)
	bottom_box.add_child(message_label)
	action_panel = HBoxContainer.new()
	action_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_box.add_child(action_panel)
	collect_button = _make_button("برداشت", Callable(self, "_on_collect_pressed"))
	train_button = _make_button("آموزش", Callable(self, "_on_train_pressed"))
	collect_button.visible = false
	train_button.visible = false
	action_panel.add_child(collect_button)
	action_panel.add_child(train_button)
	main_actions_panel.visible = false

	tutorial_panel = _panel(hud, "TutorialGuide", Vector2(0.24, 0.025), Vector2(0.76, 0.18))
	var tutorial_box := VBoxContainer.new()
	tutorial_panel.add_child(tutorial_box)
	tutorial_label = Label.new()
	tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_box.add_child(tutorial_label)
	tutorial_button = _make_button("شروع آموزش", Callable(self, "_on_tutorial_button"))
	tutorial_box.add_child(tutorial_button)
	tutorial_arrow = Label.new()
	tutorial_arrow.text = "⬇"
	tutorial_arrow.add_theme_font_size_override("font_size", 38)
	tutorial_arrow.add_theme_color_override("font_color", Color(1.0, 0.82, 0.18))
	tutorial_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_arrow.z_index = 100
	hud.add_child(tutorial_arrow)
	tutorial_arrow.visible = false

	campaign_panel = _panel(hud, "CampaignWindow", Vector2(0.28, 0.20), Vector2(0.72, 0.78))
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

	army_panel = _panel(hud, "ArmyWindow", Vector2(0.12, 0.23), Vector2(0.88, 0.78))
	var army_box := VBoxContainer.new()
	army_panel.add_child(army_box)
	var army_title := Label.new()
	army_title.text = "سپاه اَروان"
	army_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	army_box.add_child(army_title)
	army_label = Label.new()
	army_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	army_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	army_box.add_child(army_label)
	army_box.add_child(_make_button("بازگشت", Callable(self, "_close_army")))

	battle_panel = _panel(hud, "BattleControls", Vector2(0.25, 0.77), Vector2(0.75, 0.985))
	var battle_box := VBoxContainer.new()
	battle_panel.add_child(battle_box)
	battle_label = Label.new()
	battle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	battle_box.add_child(battle_label)
	deploy_button = _make_button("استقرار رزم‌آور", Callable(self, "_on_deploy_pressed"))
	finish_button = _make_button("پایان نبرد", Callable(self, "_on_finish_pressed"))
	battle_box.add_child(deploy_button)
	battle_box.add_child(finish_button)

	campaign_panel.visible = false
	army_panel.visible = false
	battle_panel.visible = false
	tutorial_panel.visible = true
	_update_tutorial()

func _panel(parent: Node, panel_name: String, top_left: Vector2, bottom_right: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.anchor_left = top_left.x
	panel.anchor_top = top_left.y
	panel.anchor_right = bottom_right.x
	panel.anchor_bottom = bottom_right.y
	panel.offset_left = 0.0
	panel.offset_top = 0.0
	panel.offset_right = 0.0
	panel.offset_bottom = 0.0
	parent.add_child(panel)
	return panel

func _show_messages() -> void:
	message_label.text = "بخش پیام‌ها در نسخه فعلی هنوز فعال نشده است."

func _show_store() -> void:
	message_label.text = "فروشگاه در این مرحله از توسعه هنوز فعال نیست."

func _show_build_menu() -> void:
	message_label.text = "ساخت‌وساز آزاد در مرحله بعدی توسعه فعال می‌شود."

func _close_army() -> void:
	army_panel.visible = false


func _make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 34.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	return button

func _refresh_hud() -> void:
	if resources_label == null:
		return
	resources_label.text = "زر: %d (+%d)\nاکسیر: %d (+%d)\nجوهر آذر: %d\nگوهر: %d\nرزم‌آور: %d/%d" % [gold, gold_pending, elixir, elixir_pending, ember_ink, gems, troop_count, army_capacity]
	if army_label != null and army_panel.visible:
		army_label.text = "ترکیب فعلی\nرزم‌آور: %d\nظرفیت اردوگاه: %d" % [troop_count, army_capacity]
	if campaign_panel != null:
		for level in range(1, 4):
			var button := campaign_panel.find_child("CampaignLevel%d" % level, true, false) as Button
			if button != null:
				button.text = "مرحله %d  |  %d ستاره" % [level, campaign_stars[level - 1]]
				button.disabled = level > 1 and campaign_stars[level - 2] < 1

func on_building_selected(building_type: String, display_name: String, footprint: Vector2i) -> void:
	selected_building_type = building_type
	main_actions_panel.visible = true
	selected_label.text = "%s  |  %d×%d خانه" % [display_name, footprint.x, footprint.y]
	collect_button.visible = building_type == "GoldMine" or building_type == "ElixirCollector"
	train_button.visible = building_type == "Barracks"
	contextual_info.text = ""
	if building_type == "GoldMine":
		collect_button.text = "برداشت زر  •  %d آماده" % gold_pending
		contextual_info.text = "تولید معدن به‌صورت خودکار ذخیره می‌شود؛ با برداشت به خزانه منتقلش کن."
	elif building_type == "ElixirCollector":
		collect_button.text = "برداشت اکسیر  •  %d آماده" % elixir_pending
		contextual_info.text = "اکسیر تولیدشده را به خمره منتقل کن."
	if building_type == "Barracks":
		train_button.text = "آموزش رزم‌آور  •  ۵۰ اکسیر"
		contextual_info.text = "در ارگ سطح ۱ فقط آموزش رزم‌آور در دسترس است؛ ارتقای پادگان هنوز در این نسخه تعریف نشده."
	elif building_type == "ArmyCamp":
		contextual_info.text = "ظرفیت اردوگاه: %d نیرو." % army_capacity
	elif building_type == "Citadel":
		contextual_info.text = "ارگ مرکزی سطح ۱؛ گزینه ارتقا تا زمان پیاده‌سازی شرایط واقعی نمایش داده نمی‌شود."
	elif building_type == "Cannon":
		contextual_info.text = "توپ سنگ‌انداز؛ اطلاعات و ارتقای دفاعی در مرحله بعدی توسعه اضافه می‌شود."
	elif building_type == "GoldStorage" or building_type == "ElixirStorage":
		contextual_info.text = "انبار منابع؛ ظرفیت فعلی هر منبع ۱٬۰۰۰ واحد است."
	if tutorial_step == 1 and building_type == "GoldMine":
		tutorial_step = 2
	elif tutorial_step == 3 and building_type == "ElixirCollector":
		tutorial_step = 4
	elif tutorial_step == 5 and building_type == "Barracks":
		tutorial_step = 6
	_update_tutorial()
	_refresh_hud()

func on_obstacle_selected(display_text: String) -> void:
	selected_building_type = ""
	main_actions_panel.visible = true
	selected_label.text = display_text
	contextual_info.text = "پاک‌سازی مانع هنوز فعال نشده است؛ در این نسخه فقط اطلاعات آن نمایش داده می‌شود."
	collect_button.visible = false
	train_button.visible = false

func on_selection_cleared() -> void:
	selected_building_type = ""
	main_actions_panel.visible = false
	collect_button.visible = false
	train_button.visible = false

func _on_collect_pressed() -> void:
	if selected_building_type == "GoldMine":
		var amount: int = mini(gold_pending, 1000 - gold)
		gold += amount
		gold_pending -= amount
		message_label.text = "%d زر به خزانه منتقل شد." % amount
		if tutorial_step == 2:
			tutorial_step = 3
	elif selected_building_type == "ElixirCollector":
		var amount: int = mini(elixir_pending, 1000 - elixir)
		elixir += amount
		elixir_pending -= amount
		message_label.text = "%d اکسیر به انبار منتقل شد." % amount
		if tutorial_step == 4:
			tutorial_step = 5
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
	if tutorial_step == 6:
		tutorial_step = 7
	_refresh_hud()
	_update_tutorial()
	_save_game()

func _show_army() -> void:
	army_label.text = "ترکیب فعلی\nرزم‌آور: %d\nظرفیت اردوگاه: %d\n\nصف آموزش و کارت‌های نیرو در مرحله بعدی کامل‌تر می‌شوند." % [troop_count, army_capacity]
	army_panel.visible = true

func _show_tutorial() -> void:
	tutorial_panel.visible = true
	_update_tutorial()

func _update_tutorial() -> void:
	if tutorial_label == null:
		return
	var copy := [
		"به سرزمین اَروان خوش آمدی. در چند گام، نخستین دهکده و نبردت را آماده می‌کنی.",
		"گام ۱: معدن زر را در دهکده پیدا کن و لمسش کن.",
		"گام ۱: حالا دکمه «برداشت زر» را در پنل پایین بزن.",
		"گام ۲: چشمه اکسیر را پیدا کن و لمسش کن.",
		"گام ۲: حالا دکمه «برداشت اکسیر» را بزن.",
		"گام ۳: پادگان را لمس کن تا پنل آموزش نیرو باز شود.",
		"گام ۳: دکمه «آموزش رزم‌آور» را بزن؛ هزینه آن ۵۰ اکسیر است.",
		"گام ۴: دکمه «نبرد» را در گوشه پایین سمت چپ باز کن.",
		"گام ۴: مرحله نخست لشکرگاه دیوان را انتخاب کن.",
		"گام ۵: در میدان نبرد، رزم‌آور را مستقر کن.",
		"گام ۵: پس از پایان حمله، «پایان نبرد» را بزن تا ستاره‌ها محاسبه شوند.",
		"آموزش اولیه تمام شد. حالا می‌توانی دهکده را گسترش بدهی و مراحل بعدی دیوان را فتح کنی."
	]
	tutorial_label.text = copy[clampi(tutorial_step, 0, copy.size() - 1)]
	tutorial_button.text = "شروع آموزش" if tutorial_step == 0 else ("بستن راهنما" if tutorial_step >= 11 else "آموزش در حال اجرا")
	tutorial_button.disabled = tutorial_step > 0 and tutorial_step < 11
	tutorial_panel.visible = tutorial_step < 11 or tutorial_panel.visible

func _update_tutorial_arrow() -> void:
	if tutorial_arrow == null:
		return
	tutorial_arrow.visible = tutorial_step > 0 and tutorial_step < 11
	if not tutorial_arrow.visible:
		return
	var screen_pos := Vector2.ZERO
	if tutorial_step == 1 or tutorial_step == 3 or tutorial_step == 5:
		var wanted := "GoldMine" if tutorial_step == 1 else ("ElixirCollector" if tutorial_step == 3 else "Barracks")
		for data in main_ref.placed_buildings:
			if String(data["type"]) == wanted:
				var cam: Camera3D = main_ref.camera_rig.camera
				screen_pos = cam.unproject_position(data["node"].global_position + Vector3(0.0, 3.0, 0.0))
				break
	elif tutorial_step == 2 or tutorial_step == 4 or tutorial_step == 6:
		screen_pos = collect_button.global_position + Vector2(collect_button.size.x * 0.5, -24.0) if tutorial_step == 2 or tutorial_step == 4 else train_button.global_position + Vector2(train_button.size.x * 0.5, -24.0)
	elif tutorial_step == 7:
		screen_pos = campaign_button.global_position + Vector2(campaign_button.size.x * 0.5, -24.0)
	elif tutorial_step == 8:
		var level_button := campaign_panel.find_child("CampaignLevel1", true, false) as Button
		if level_button != null:
			screen_pos = level_button.global_position + Vector2(level_button.size.x * 0.5, -24.0)
	elif tutorial_step == 9:
		screen_pos = deploy_button.global_position + Vector2(deploy_button.size.x * 0.5, -24.0)
	elif tutorial_step == 10:
		screen_pos = finish_button.global_position + Vector2(finish_button.size.x * 0.5, -24.0)
	if screen_pos != Vector2.ZERO:
		tutorial_arrow.position = screen_pos - Vector2(24.0, 45.0)
		tutorial_arrow.size = Vector2(48.0, 48.0)

func _on_tutorial_button() -> void:
	if tutorial_step == 0:
		tutorial_step = 1
		_update_tutorial()
	elif tutorial_step >= 11:
		tutorial_panel.visible = false
	_save_game()


func _open_campaign() -> void:
	if battle_active:
		return
	if tutorial_step == 7:
		tutorial_step = 8
	tutorial_panel.visible = true
	campaign_panel.visible = true
	_update_tutorial()
	_refresh_hud()

func _close_campaign() -> void:
	campaign_panel.visible = false
	tutorial_panel.visible = tutorial_step < 11

func _on_level_pressed(level: int) -> void:
	if tutorial_step == 8 and level == 1:
		tutorial_step = 9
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
		if tutorial_step == 9:
			tutorial_step = 10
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
	if tutorial_step == 10:
		tutorial_step = 11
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
	config.set_value("tutorial", "version", 2)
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
	var tutorial_version: int = int(config.get_value("tutorial", "version", 0))
	tutorial_step = int(config.get_value("tutorial", "step", tutorial_step))
	if tutorial_version < 2:
		tutorial_step = 0
	var saved_stars: Array = config.get_value("campaign", "stars", campaign_stars)
	var saved_rewards: Array = config.get_value("campaign", "rewarded", rewarded_levels)
	for i in range(mini(3, saved_stars.size())):
		campaign_stars[i] = int(saved_stars[i])
	for i in range(mini(3, saved_rewards.size())):
		rewarded_levels[i] = bool(saved_rewards[i])
