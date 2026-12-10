extends GameTest
## On-screen touch controls (`TouchControls` autoload): they appear on touch, press the game's own actions,
## follow several fingers at once, switch their buttons between playing and menus, and get out of the way
## when a keyboard or gamepad is used.
##
## Touches are sent as real input events (`Input.parse_input_event`), the way the browser delivers them.


## Viewport point → window point: input events arrive in window pixels and the stretched root scales them down.
func _window(at: Vector2) -> Vector2:
	return tree.root.get_final_transform() * at


func touch(finger: int, at: Vector2, down := true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = _window(at)
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func drag(finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = _window(at)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Put a thumb on the stick and push it by this offset.
func push_stick(offset: Vector2, finger := 0) -> void:
	touch(finger, TouchControls.STICK_HOME)
	drag(finger, TouchControls.STICK_HOME + offset)


## What every slot shows right now (a word, an icon name, or "" when hidden).
func names() -> Array:
	var found: Array = []
	for i in TouchControls.SLOTS.size():
		found.append(TouchControls.slot_name(i))
	return found


func slot_at(index: int) -> Vector2:
	return TouchControls.SLOTS[index]["at"]


## Every case starts and ends with the controls off and nothing held, so no press leaks into other suites.
func controls_off() -> void:
	TouchControls.forced = null
	TouchControls.set_shown(false)
	release_all_input()


func start(scene_needed := true) -> void:
	controls_off()
	if scene_needed:
		await reset_scene()
	TouchControls.set_shown(true)
	await frames(2)


# ---------------------------------------------------------------- Showing and hiding

func test_nothing_shows_on_a_desktop_without_a_touch_screen() -> void:
	controls_off()
	check("without a touch screen they do not want to show", not TouchControls.wants_to_show())
	check("and they are hidden", not TouchControls.is_shown())
	await reset_scene()
	await frames(5)
	check("playing a stage does not bring them up", not TouchControls.is_shown())


func test_a_touch_brings_them_up() -> void:
	controls_off()
	await reset_scene()
	touch(0, Vector2(320, 200))
	touch(0, Vector2(320, 200), false)
	await frames(1)
	check("the first touch shows the controls", TouchControls.is_shown())
	controls_off()


func test_a_key_press_hides_them_and_lets_go() -> void:
	await start()
	push_stick(Vector2(40, 0))
	await frames(2)
	check("the stick holds move_right", Input.is_action_pressed(&"move_right"))
	var key := InputEventKey.new()
	key.keycode = KEY_J
	key.physical_keycode = KEY_J
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await frames(1)
	check("a key press hides the controls", not TouchControls.is_shown())
	check("and nothing they pressed stays held", not Input.is_action_pressed(&"move_right"))
	controls_off()


# ---------------------------------------------------------------- The stick

func test_the_stick_walks_the_player() -> void:
	await start()
	var before := player.global_position.x
	push_stick(Vector2(40, 0))
	await frames(30)
	check("pushing the stick right walks right", player.global_position.x > before + 40,
		"moved %.1f" % (player.global_position.x - before))
	touch(0, Vector2.ZERO, false)
	await frames(2)
	check("letting go stops pressing", not Input.is_action_pressed(&"move_right"))
	controls_off()


func test_the_stick_has_eight_directions() -> void:
	await start()
	var cases := {
		Vector2(40, 0): [&"move_right"],
		Vector2(28, -28): [&"move_right", &"aim_up"],
		Vector2(0, -40): [&"aim_up"],
		Vector2(-28, -28): [&"move_left", &"aim_up"],
		Vector2(-40, 0): [&"move_left"],
		Vector2(-28, 28): [&"move_left", &"aim_down"],
		Vector2(0, 40): [&"aim_down"],
		Vector2(28, 28): [&"move_right", &"aim_down"],
		Vector2(6, 4): [],
	}
	for offset: Vector2 in cases:
		push_stick(offset)
		await frames(2)
		var held: Array = []
		for action: StringName in [&"move_left", &"move_right", &"aim_up", &"aim_down"]:
			if Input.is_action_pressed(action):
				held.append(action)
		var wanted: Array = cases[offset]
		held.sort()
		wanted = wanted.duplicate()
		wanted.sort()
		check("stick %s presses %s" % [offset, wanted], held == wanted, str(held))
		touch(0, Vector2.ZERO, false)
		await frames(2)
	controls_off()


func test_the_stick_only_grabs_in_its_zone() -> void:
	await start()
	push_stick(Vector2.ZERO)
	touch(0, Vector2.ZERO, false)
	touch(1, Vector2(330, 60))
	drag(1, Vector2(380, 60))
	await frames(2)
	check("a touch in the middle of the screen does not move", not Input.is_action_pressed(&"move_right"))
	touch(1, Vector2.ZERO, false)
	controls_off()


# ---------------------------------------------------------------- Buttons

func test_stick_and_button_work_together() -> void:
	await start()
	var start_y := player.global_position.y
	push_stick(Vector2(40, 0), 0)
	touch(1, slot_at(0))
	await frames(8)
	check("two fingers: walking and jumping at once",
		Input.is_action_pressed(&"move_right") and Input.is_action_pressed(&"jump"))
	check("the player leaves the ground", player.global_position.y < start_y - 10,
		"rose %.1f" % (start_y - player.global_position.y))
	touch(1, Vector2.ZERO, false)
	touch(0, Vector2.ZERO, false)
	controls_off()


func test_a_quick_tap_still_counts() -> void:
	await start()
	var start_y := player.global_position.y
	# Down and up before a single physics frame passes: still one jump.
	touch(1, slot_at(0))
	touch(1, Vector2.ZERO, false)
	await frames(10)
	check("a tap shorter than a frame still jumps", player.global_position.y < start_y - 10,
		"rose %.1f" % (start_y - player.global_position.y))
	controls_off()


func test_fire_shoots() -> void:
	await start()
	touch(1, slot_at(1))
	await frames(10)
	check("holding FIRE shoots", bullets(4).size() > 0, "%d bullets" % bullets(4).size())
	touch(1, Vector2.ZERO, false)
	controls_off()


func test_the_pause_button_pauses() -> void:
	await start()
	touch(2, TouchControls.PAUSE_AT)
	await frames(3)
	touch(2, Vector2.ZERO, false)
	await frames(2)
	check("the pause button stops the stage", tree.paused)
	check("and the buttons turn into the menu set", TouchControls.mode == TouchControls.Mode.MENU)
	check("the first button is OK", TouchControls.slot_name(0) == "OK")
	tree.paused = false
	controls_off()


func test_the_fullscreen_button_asks_on_release() -> void:
	# Browsers only grant full screen right after a tap ends, so the switch happens when the finger lifts
	await start()
	var before := TouchControls.fullscreen_requests
	touch(3, TouchControls.FULLSCREEN_AT)
	await frames(2)
	check("nothing happens while the finger is down", TouchControls.fullscreen_requests == before)
	check("and no game action is pressed for it", not Input.is_action_pressed(&"pause")
		and not Input.is_action_pressed(&"jump"))
	touch(3, Vector2.ZERO, false)
	await frames(2)
	check("lifting the finger asks for full screen once", TouchControls.fullscreen_requests == before + 1,
		str(TouchControls.fullscreen_requests - before))
	check("the stage is not paused by it", not tree.paused)
	controls_off()


func test_the_fullscreen_button_is_there_in_menus_too() -> void:
	await start(false)
	check("menus use the menu set", TouchControls.mode == TouchControls.Mode.MENU)
	var before := TouchControls.fullscreen_requests
	touch(3, TouchControls.FULLSCREEN_AT)
	await frames(1)
	touch(3, Vector2.ZERO, false)
	await frames(1)
	check("the full-screen button works on a menu", TouchControls.fullscreen_requests == before + 1)
	check("the full-screen and pause buttons do not overlap",
		TouchControls.FULLSCREEN_AT.distance_to(TouchControls.PAUSE_AT)
			> TouchControls.FULLSCREEN_RADIUS + TouchControls.PAUSE_RADIUS + 2.0 * TouchControls.TOUCH_SLACK)
	controls_off()


# ---------------------------------------------------------------- Modes

func test_play_and_menu_sets() -> void:
	await start()
	check("in a stage the buttons are for playing", TouchControls.mode == TouchControls.Mode.PLAY)
	var labels := names()
	check("JUMP / FIRE / swap / ultimate / run / prone", labels == ["JUMP", "FIRE", "swap", "ultimate", "run", "prone"],
		str(labels))
	tree.paused = true
	await frames(2)
	check("a paused stage is a menu", TouchControls.mode == TouchControls.Mode.MENU)
	tree.paused = false
	await frames(2)
	check("and back to playing", TouchControls.mode == TouchControls.Mode.PLAY)
	controls_off()


func test_the_ultimate_freeze_is_still_playing() -> void:
	await start()
	touch(1, slot_at(3))
	await frames(3)
	touch(1, Vector2.ZERO, false)
	await frames(2)
	check("the freeze stops the tree", tree.paused)
	check("but the buttons stay in the playing set", TouchControls.mode == TouchControls.Mode.PLAY)
	await frames(150)
	controls_off()


func test_the_menu_set_drives_the_title_screen() -> void:
	controls_off()
	free_scene()
	Progress.persist = false
	Progress.new_game()
	Session.set_player_count(1)
	Session.reset_pads()
	var menu: MainMenu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	main = menu
	tree.root.add_child(menu)
	TouchControls.set_shown(true)
	await frames(3)
	check("on the title the buttons are the menu set", TouchControls.mode == TouchControls.Mode.MENU)
	var labels := names()
	check("only OK and BACK: nothing else does anything on the title", labels == ["OK", "BACK", "", "", "", ""],
		str(labels))
	# Stick down, then A: picks 2 PLAYERS.
	push_stick(Vector2(0, 40))
	await frames(3)
	touch(0, Vector2.ZERO, false)
	await frames(3)
	touch(1, slot_at(0))
	await frames(3)
	touch(1, Vector2.ZERO, false)
	await frames(3)
	check("the stick and A choose on the title", menu.page() == MainMenu.Page.SOURCE and Session.player_count == 2,
		"%d players" % Session.player_count)
	controls_off()
	menu.free()
	main = null


func open_menu() -> MainMenu:
	free_scene()
	Progress.persist = false
	Progress.new_game()
	Session.set_player_count(1)
	Session.reset_pads()
	var menu: MainMenu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	main = menu
	tree.root.add_child(menu)
	TouchControls.set_shown(true)
	await frames(3)
	return menu


func tap_slot(index: int) -> void:
	touch(1, slot_at(index))
	await frames(3)
	touch(1, Vector2.ZERO, false)
	await frames(3)


# ---------------------------------------------------------------- Labels

func test_every_word_fits_inside_its_button() -> void:
	var font := UiKit.font(UiKit.TEXT_SIZE)
	for buttons: Array in [TouchControls.PLAY_SET, TouchControls.MENU_SET, TouchControls.SAVES_SET,
			TouchControls.SHOP_SET]:
		for i in buttons.size():
			var binding: Dictionary = buttons[i]
			if not binding.has("text"):
				continue
			var inside := 2.0 * float(TouchControls.SLOTS[i]["r"]) - 6.0
			var wide := font.get_string_size(binding["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TEXT_SIZE).x
			check("%s fits in its circle" % binding["text"], wide <= inside, "%.0f > %.0f" % [wide, inside])


func test_the_save_list_offers_delete() -> void:
	controls_off()
	Progress.persist = false
	Progress.new_game()
	var menu := await open_menu()
	var doomed := Progress.create("DOOMED")
	await tap_slot(0)        # 1 PLAYER
	push_stick(Vector2(0, 40))
	await frames(3)
	touch(0, Vector2.ZERO, false)
	await frames(3)
	await tap_slot(0)        # LOAD CHARACTER
	check("the save list is up", menu.page() == MainMenu.Page.LOAD_LIST)
	check("with a delete button", TouchControls.slot_name(3) == "delete", str(names()))
	await tap_slot(3)
	check("tapping it asks to confirm deleting", menu.page() == MainMenu.Page.CONFIRM and Progress.roster.has(doomed))
	controls_off()
	menu.free()
	main = null


func test_the_shop_offers_sell_and_tabs() -> void:
	controls_off()
	free_scene()
	Progress.persist = false
	Progress.new_game()
	Session.set_player_count(1)
	var shop := ShopScreen.new()
	main = shop
	tree.root.add_child(shop)
	var stand_in := Player.new()
	stand_in.player_index = 0
	stand_in.progress = Progress.of(0)
	shop.build([stand_in])
	TouchControls.set_shown(true)
	await frames(3)
	check("in the shop: OK, BACK, next tab, sell, previous tab", names() == ["OK", "BACK", "next", "sell", "previous", ""],
		str(names()))
	var column: ShopColumn = shop._columns[0]
	var first := column.tab
	await tap_slot(2)
	check("next goes one tab right", column.tab == wrapi(first + 1, 0, ShopColumn.TABS.size()), "tab %d" % column.tab)
	await tap_slot(4)
	check("previous comes back", column.tab == first, "tab %d" % column.tab)
	controls_off()
	shop.free()
	stand_in.free()
	main = null
