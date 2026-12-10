extends CanvasLayer
## On-screen controls for touch screens (phones and tablets, mostly in the web build).
##
## **They only press the game's own input actions** (`Input.action_press`), the same ones the keyboard and gamepads
## feed, so the player, the menus and the shop need no changes at all. They drive player 1 only: two players on
## one phone is not a real use case, and in single player every menu accepts anyone's press anyway.
##
## - Left: a floating stick. It appears where the thumb lands inside the left zone, and maps to eight directions:
##   left / right = `move_left` / `move_right`, up / down = `aim_up` / `aim_down` (so "down + jump" still drops
##   through a platform, and menus move their cursor with it).
## - Right: a cluster of buttons whose meaning depends on what is on screen. Each is labelled with what it does:
##   a word where it fits inside the circle, otherwise an icon (drawn, so the public build without art has them too).
##   While playing: JUMP, FIRE, swap weapon, ultimate, run, prone. In menus: OK and BACK, plus delete on the save
##   list, and sell and previous / next tab in the shop. Buttons that do nothing on the current screen are hidden.
## - Top right, while playing: a pause button. Next to it, on every screen: a full-screen toggle (browsers only
##   go full screen in answer to a tap, so this is the way in on a phone; hidden on iPhone, whose Safari cannot).
##
## They show up only when a touch screen is there, hide as soon as a key or a gamepad is used, and come back on the
## next touch. On a desktop without a touch screen nothing ever appears, so the original game is untouched.
##
## Touches are tracked by finger index in `_input`, so the stick and a button work at the same time
## (Godot's Control nodes only follow one touch at a time).

enum Mode { PLAY, MENU }

## Left zone where a touch grabs the stick (viewport coordinates, 640x360).
const STICK_ZONE := Rect2(0, 120, 300, 240)
## Where the stick rests when no thumb is on it.
const STICK_HOME := Vector2(84, 292)
const STICK_RADIUS := 44.0
const KNOB_RADIUS := 18.0
## Below this share of the radius the stick counts as centred.
const STICK_DEAD := 0.3

## The right-hand cluster: where each slot sits and how big it is.
const SLOTS := [
	{"at": Vector2(596, 314), "r": 24.0},
	{"at": Vector2(540, 292), "r": 24.0},
	{"at": Vector2(600, 254), "r": 18.0},
	{"at": Vector2(550, 238), "r": 18.0},
	{"at": Vector2(484, 320), "r": 17.0},
	{"at": Vector2(486, 270), "r": 17.0},
]
## What each slot does, per screen: {"text" or "icon", "action"}; an empty entry hides the slot.
## A label must fit inside its circle (`test_every_word_fits_inside_its_button`); the rest are icons.
const PLAY_SET := [
	{"text": "JUMP", "action": &"jump"},
	{"text": "FIRE", "action": &"shoot"},
	{"icon": "swap", "action": &"switch_weapon"},
	{"icon": "ultimate", "action": &"ultimate"},
	{"icon": "run", "action": &"sprint"},
	{"icon": "prone", "action": &"crouch"},
]
const MENU_SET := [
	{"text": "OK", "action": &"jump"},
	{"text": "BACK", "action": &"cancel"},
	{}, {}, {}, {},
]
## The save list: X deletes the highlighted save.
const SAVES_SET := [
	{"text": "OK", "action": &"jump"},
	{"text": "BACK", "action": &"cancel"},
	{}, {"icon": "delete", "action": &"menu_delete"}, {}, {},
]
## The shop: X sells, LB / RB page through the tabs (previous on the left, next on the right).
const SHOP_SET := [
	{"text": "OK", "action": &"jump"},
	{"text": "BACK", "action": &"cancel"},
	{"icon": "next", "action": &"switch_weapon"},
	{"icon": "sell", "action": &"menu_delete"},
	{"icon": "previous", "action": &"sprint"},
	{},
]
const PAUSE_AT := Vector2(616, 24)
const PAUSE_RADIUS := 14.0
const FULLSCREEN_AT := Vector2(572, 24)
const FULLSCREEN_RADIUS := 14.0
## What a finger on the full-screen button holds (not an input action, so nothing is pressed for it).
const FULLSCREEN := &"__fullscreen"
## A touch also counts if it lands a little outside the drawn circle: fingers are not precise.
const TOUCH_SLACK := 6.0

const FILL := Color(1, 1, 1, 0.14)
const FILL_DOWN := Color(1, 1, 1, 0.38)
const RIM := Color(1, 1, 1, 0.45)

## Tests force the controls on or off; null = decide from the device (`DisplayServer.is_touchscreen_available()`).
static var forced: Variant = null

var mode := Mode.PLAY
## How many times the full-screen button asked to switch (tests read it: headless has no window to switch).
var fullscreen_requests := 0
## The set of buttons on screen now (one of the `*_SET` constants).
var _set: Array = PLAY_SET

var _shown := false
var _pad: Node2D
var _labels: Array[Label] = []
## finger index → what it holds: "stick", or the action of a button.
var _fingers: Dictionary = {}
var _stick_origin := STICK_HOME
var _stick_offset := Vector2.ZERO
## The actions pressed here (used as a set), so nothing is released that we did not press.
## A press and a release within the same frame still read as "just pressed" in the engine, so quick taps need no delay.
var _held: Dictionary = {}


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad = Node2D.new()
	_pad.draw.connect(_draw_pad)
	add_child(_pad)
	for slot: Dictionary in SLOTS:
		var at: Vector2 = slot["at"]
		var r: float = slot["r"]
		var label := UiKit.label("", Rect2(at - Vector2(r + 8, 8), Vector2(2 * r + 16, 16)), UiKit.WHITE,
			UiKit.TEXT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
		_pad.add_child(label)
		_labels.append(label)
	_set_shown(wants_to_show())


## Whether the controls should be up when the game starts: forced by a test, or the device has a touch screen.
func wants_to_show() -> bool:
	if forced != null:
		return bool(forced)
	return DisplayServer.is_touchscreen_available()


func is_shown() -> bool:
	return _shown


## Turn the controls on or off from outside (tests, or a settings menu later).
func set_shown(on: bool) -> void:
	_set_shown(on)


## What the slot at this index does right now: {"text" or "icon", "action"}, or {} when it is hidden.
func slot_binding(index: int) -> Dictionary:
	return _set[index]


## The slot's word, or its icon's name ("" when hidden). Handy for tests and debugging.
func slot_name(index: int) -> String:
	var binding := slot_binding(index)
	return String(binding.get("text", binding.get("icon", "")))


func _action_of(index: int) -> StringName:
	return slot_binding(index).get("action", &"")


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if not _shown:
				_set_shown(true)
			_grab(touch.index, touch.position)
		else:
			_let_go(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _fingers.get(drag.index) == "stick":
			_move_stick(drag.position)
	elif _shown and _is_other_device(event) and forced == null:
		# A keyboard or gamepad took over: get out of the way until the next touch.
		_set_shown(false)


func _physics_process(_delta: float) -> void:
	var current := Mode.PLAY if _in_play() else Mode.MENU
	var buttons := _buttons_for(current)
	if current != mode or buttons != _set:
		mode = current
		_set = buttons
		_release_everything()
		_refresh()


# ---------------------------------------------------------------- Touches

func _grab(index: int, at: Vector2) -> void:
	if not _shown:
		return
	if offers_fullscreen() and at.distance_to(FULLSCREEN_AT) <= FULLSCREEN_RADIUS + TOUCH_SLACK:
		_fingers[index] = FULLSCREEN
		_pad.queue_redraw()
		return
	if mode == Mode.PLAY and at.distance_to(PAUSE_AT) <= PAUSE_RADIUS + TOUCH_SLACK:
		_fingers[index] = &"pause"
		_press(&"pause")
		_pad.queue_redraw()
		return
	for i in SLOTS.size():
		var action := _action_of(i)
		var slot: Dictionary = SLOTS[i]
		if action != &"" and at.distance_to(slot["at"]) <= float(slot["r"]) + TOUCH_SLACK:
			_fingers[index] = action
			_press(action)
			_pad.queue_redraw()
			return
	if STICK_ZONE.has_point(at) and not _fingers.values().has("stick"):
		_fingers[index] = "stick"
		_stick_origin = at
		_move_stick(at)


func _let_go(index: int) -> void:
	if not _fingers.has(index):
		return
	var held: Variant = _fingers[index]
	_fingers.erase(index)
	if held is String and held == "stick":
		_stick_offset = Vector2.ZERO
		_stick_origin = STICK_HOME
		_apply_stick()
	elif held == FULLSCREEN:
		# On the release, not the press: browsers only grant full screen right after a "user activation",
		# and a touch counts as one when the finger lifts (touchend), not when it lands.
		toggle_fullscreen()
	else:
		_release(held as StringName)
	_pad.queue_redraw()


func _move_stick(at: Vector2) -> void:
	_stick_offset = (at - _stick_origin).limit_length(STICK_RADIUS)
	_apply_stick()
	_pad.queue_redraw()


## Turn the stick into the four directional actions, eight-way: each 45-degree sector presses one or two of them.
func _apply_stick() -> void:
	var wanted := {&"move_left": false, &"move_right": false, &"aim_up": false, &"aim_down": false}
	if _stick_offset.length() >= STICK_DEAD * STICK_RADIUS:
		var sector := wrapi(roundi(_stick_offset.angle() / (PI / 4.0)), 0, 8)
		# Sectors counted clockwise from the right (screen y points down): 0 right, 2 down, 4 left, 6 up.
		wanted[&"move_right"] = sector in [7, 0, 1]
		wanted[&"aim_down"] = sector in [1, 2, 3]
		wanted[&"move_left"] = sector in [3, 4, 5]
		wanted[&"aim_up"] = sector in [5, 6, 7]
	for action: StringName in wanted:
		if wanted[action]:
			_press(action)
		else:
			_release(action)


func _press(action: StringName) -> void:
	if _held.has(action) or not InputMap.has_action(action):
		return
	_held[action] = true
	Input.action_press(action)


func _release(action: StringName) -> void:
	if _held.has(action):
		_held.erase(action)
		Input.action_release(action)


## Let go of everything at once (mode change, hiding): nothing may stay pressed behind the player's back.
func _release_everything() -> void:
	for action: StringName in _held:
		Input.action_release(action)
	_held.clear()
	_fingers.clear()
	_stick_offset = Vector2.ZERO
	_stick_origin = STICK_HOME
	_pad.queue_redraw()


# ---------------------------------------------------------------- State

## Playing = a stage with a player in it, not stopped by a menu. The ultimate's two-second freeze also stops the
## tree, but the player is still playing, so the buttons must not flip to the menu set for that moment.
func _in_play() -> bool:
	var tree := get_tree()
	if tree.get_nodes_in_group(&"player").is_empty():
		return false
	return not tree.paused or not tree.get_nodes_in_group(Ultimate.GROUP).is_empty()


## Which buttons fit the screen: the playing set, or a menu set that only offers what this screen reacts to.
func _buttons_for(current: Mode) -> Array:
	if current == Mode.PLAY:
		return PLAY_SET
	var tree := get_tree()
	if not tree.get_nodes_in_group(ShopScreen.GROUP).is_empty():
		return SHOP_SET
	for node in tree.root.get_children():
		if node is MainMenu and (node as MainMenu).page() == MainMenu.Page.LOAD_LIST:
			return SAVES_SET
	return MENU_SET


## Whether the full-screen button is offered: iPhone Safari has no full-screen mode for pages, so the button would do nothing there.
func offers_fullscreen() -> bool:
	return not MainMenu.on_iphone


static func is_fullscreen() -> bool:
	var now := DisplayServer.window_get_mode()
	return now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Switch full screen on or off. Menus call it too (desktop browsers have no touch controls, so the title and
## pause menus offer FULL SCREEN there). Browsers only allow it right after a tap, click or key press.
func toggle_fullscreen() -> void:
	fullscreen_requests += 1
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fullscreen()
		else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_pad.queue_redraw()


func _is_other_device(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventJoypadButton:
		return event.is_pressed()
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.5
	return false


func _set_shown(on: bool) -> void:
	_shown = on
	_pad.visible = on
	if not on:
		_release_everything()
	mode = Mode.PLAY if _in_play() else Mode.MENU
	_set = _buttons_for(mode)
	_refresh()


func _refresh() -> void:
	for i in SLOTS.size():
		_labels[i].text = String(slot_binding(i).get("text", ""))
	_pad.queue_redraw()


func _draw_pad() -> void:
	for i in SLOTS.size():
		var action := _action_of(i)
		if action == &"":
			continue
		var slot: Dictionary = SLOTS[i]
		_circle(slot["at"], slot["r"], _held.has(action))
		var icon := String(slot_binding(i).get("icon", ""))
		if icon != "":
			_draw_icon(icon, slot["at"], float(slot["r"]) * 0.5)
	if mode == Mode.PLAY:
		_circle(PAUSE_AT, PAUSE_RADIUS, _held.has(&"pause"))
		_draw_icon("pause", PAUSE_AT, PAUSE_RADIUS * 0.5)
	if offers_fullscreen():
		_circle(FULLSCREEN_AT, FULLSCREEN_RADIUS, _fingers.values().has(FULLSCREEN))
		_draw_icon("shrink" if is_fullscreen() else "expand", FULLSCREEN_AT, FULLSCREEN_RADIUS * 0.5)
	_pad.draw_circle(_stick_origin, STICK_RADIUS, FILL)
	_pad.draw_arc(_stick_origin, STICK_RADIUS, 0.0, TAU, 48, RIM, 1.0)
	_circle(_stick_origin + _stick_offset, KNOB_RADIUS, _fingers.values().has("stick"))


func _circle(at: Vector2, radius: float, down: bool) -> void:
	_pad.draw_circle(at, radius, FILL_DOWN if down else FILL)
	_pad.draw_arc(at, radius, 0.0, TAU, 32, RIM, 1.0)


## Icons for the buttons whose word does not fit, drawn from lines and shapes so they need no art.
## `at` is the centre and `size` about half the icon's width.
func _draw_icon(icon: String, at: Vector2, size: float) -> void:
	var ink := UiKit.WHITE
	var w := maxf(1.5, size * 0.22)
	match icon:
		"swap":  # two arrows passing each other: switch weapon
			_arrow(at + Vector2(-size, -size * 0.4), at + Vector2(size, -size * 0.4), size * 0.45, ink, w)
			_arrow(at + Vector2(size, size * 0.4), at + Vector2(-size, size * 0.4), size * 0.45, ink, w)
		"ultimate":  # an eight-pointed burst
			var points := PackedVector2Array()
			for k in 16:
				var reach := size if k % 2 == 0 else size * 0.45
				points.append(at + Vector2.from_angle(k * TAU / 16.0 - PI / 2.0) * reach)
			_pad.draw_colored_polygon(points, ink)
		"run":  # double chevron: go faster
			for shift: float in [-size * 0.45, size * 0.45]:
				var tip := at + Vector2(shift + size * 0.35, 0)
				_pad.draw_polyline(PackedVector2Array([tip + Vector2(-size * 0.55, -size * 0.7), tip,
					tip + Vector2(-size * 0.55, size * 0.7)]), ink, w)
		"prone":  # an arrow coming down onto the ground
			_arrow(at + Vector2(0, -size), at + Vector2(0, size * 0.45), size * 0.5, ink, w)
			_pad.draw_line(at + Vector2(-size, size * 0.85), at + Vector2(size, size * 0.85), ink, w)
		"pause":  # two bars
			for x: float in [-size * 0.4, size * 0.4]:
				_pad.draw_rect(Rect2(at + Vector2(x - size * 0.18, -size * 0.6), Vector2(size * 0.36, size * 1.2)), ink)
		"previous", "next":  # a triangle pointing to the tab it goes to
			var dir := -1.0 if icon == "previous" else 1.0
			_pad.draw_colored_polygon(PackedVector2Array([at + Vector2(size * 0.7 * dir, 0),
				at + Vector2(-size * 0.5 * dir, -size * 0.75), at + Vector2(-size * 0.5 * dir, size * 0.75)]), ink)
		"sell":  # a coin with a dollar-like bar
			_pad.draw_arc(at, size * 0.85, 0.0, TAU, 24, ink, w)
			_pad.draw_line(at + Vector2(0, -size * 0.55), at + Vector2(0, size * 0.55), ink, w)
			_pad.draw_arc(at + Vector2(0, -size * 0.15), size * 0.28, PI * 0.1, PI * 1.5, 10, ink, w)
			_pad.draw_arc(at + Vector2(0, size * 0.18), size * 0.28, PI * 1.1, PI * 2.5, 10, ink, w)
		"expand", "shrink":  # four corner brackets, pointing out (go full screen) or in (leave it)
			var arm := size * 0.5
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var tip := at + corner * size * (0.9 if icon == "expand" else 0.35)
				var back := -corner if icon == "expand" else corner
				_pad.draw_polyline(PackedVector2Array([tip + Vector2(back.x * arm, 0), tip,
					tip + Vector2(0, back.y * arm)]), ink, w)
		"delete":  # a bin: lid, body, two ribs
			_pad.draw_line(at + Vector2(-size * 0.8, -size * 0.6), at + Vector2(size * 0.8, -size * 0.6), ink, w)
			_pad.draw_line(at + Vector2(-size * 0.25, -size * 0.85), at + Vector2(size * 0.25, -size * 0.85), ink, w)
			_pad.draw_polyline(PackedVector2Array([at + Vector2(-size * 0.6, -size * 0.45),
				at + Vector2(-size * 0.45, size * 0.85), at + Vector2(size * 0.45, size * 0.85),
				at + Vector2(size * 0.6, -size * 0.45)]), ink, w)
			for x: float in [-size * 0.2, size * 0.2]:
				_pad.draw_line(at + Vector2(x, -size * 0.25), at + Vector2(x, size * 0.6), ink, w)


func _arrow(from: Vector2, to: Vector2, head: float, ink: Color, width: float) -> void:
	_pad.draw_line(from, to, ink, width)
	var back := (from - to).normalized() * head
	_pad.draw_colored_polygon(PackedVector2Array([to + (to - from).normalized() * width * 0.5,
		to + back + back.orthogonal() * 0.8, to + back - back.orthogonal() * 0.8]), ink)
