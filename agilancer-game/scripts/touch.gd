## Touch controls for phones and tablets. The left thumb moves him with a stick that appears where it lands; the right
## thumb turns the camera by dragging anywhere that is not a button, and works a cluster of round buttons at the
## bottom right, none further than a thumb's reach (330 units) from the lance: the lance (the bar's first slot) under
## the thumb, the tower shield (the hold skill) beside it, the chain straight above it when one is on offer, the
## evade between them, and six more skills on an arc beyond, with a pager at its foot for the rest of the bar.
## Dragging off a button that is held turns the camera too, so he can be steered behind a raised shield with one
## thumb.
##
## The buttons press the same input actions the keys do (slot_0..14, chain, move_*), so nothing else in the game
## knows which is in use. It turns itself on at the first touch (or at once on a phone, or with --touch, which also
## lets the mouse stand in for a finger) and off again at the first key.
class_name TouchPad
extends Control

static var active := false
static var inst: TouchPad

const LOOK := 0.0042            # radians of camera turn per pixel dragged
const STICK_R := 120.0          # how far the knob travels
const DEAD := 0.12
const GOLD := Color(0.86, 0.68, 0.38)

var hud: Hud
var forced := false
var btns: Array = []            # every Btn
var _slots: Array = []          # the fifteen, by slot
var _chain: Btn
var _book: Btn
var _menu: Btn
var _pager: Btn
var page := 0
var pages := 1
var _other: Array = []          # the slots on the pages not showing (the pager lights when one of them is ready)

## What each button says under its icon.
const LABELS := {"combo": "Lance", "stand_fast": "Shield", "shield_counter": "Counter", "shield_bash": "Bash",
	"shield_barrage": "Barrage", "wallop": "Wallop", "debilitate": "Cripple", "lockdown_blow": "Lockdown",
	"backstep": "Evade", "challenging_shout": "Shout", "leash": "Leash", "chained_leash": "Chains",
	"onslaught": "Charge", "charging_lunge": "Lunge", "intercept": "Intercept", "super_leap": "Leap",
	"spring_attack": "Spring", "comet_crash": "Comet", "spiked_bombs": "Bombs", "caltrop_mines": "Mines",
	"spinning_hammers": "Hammers", "consecration": "Fire", "thunder_stomp": "Thunder", "earthshatter": "Earth",
	"lance_tempest": "Tempest", "lance_storm": "Storm", "judgement": "Judge", "valor_nova": "Nova",
	"iron_will": "Iron", "adrenaline_rush": "Rush"}
var _stick_id := -1
var _stick_o := Vector2.ZERO    # where the stick's base sits while held
var _stick_v := Vector2.ZERO    # -1..1, y down
var _look_id := -1
var _held := {}                 # touch index -> Btn
var _dragged := {}              # touch index -> pixels it has moved while on a button
var _mouse_ev := {}             # action -> its mouse events, put aside while touch is on
var _bar_key := ""
var _size_key := Vector2.ZERO
var _idle := 0.0


func _init() -> void:
	inst = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# The buttons are not drawn onto the screen directly. Each is some twenty shapes (discs, an emblem, a rim, a name),
# and a dozen of them were 280 things to draw every frame, most of the interface's cost in a browser. They are drawn
# into a picture of their own (_vp) only when one of them changes, at most twelve times a second (at once for a
# press), and the screen gets that picture: one thing to draw.
var _vp: SubViewport
var _stage: Control
var _view: PadView
var _stale := true
var _urgent := true
var _drawn_at := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.gui_disable_input = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp.add_child(_stage)
	_view = PadView.new()
	_view.pad = self
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA      # a picture drawn onto nothing comes out premultiplied
	_view.material = pm
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 15:
		var b := Btn.new()
		b.kind = "slot"
		b.i = i
		_stage.add_child(b)
		_slots.append(b)
		btns.append(b)
	_chain = _make("chain")
	_book = _make("book")
	_menu = _make("menu")
	_pager = _make("pager")
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	forced = args.has("--touch")
	if forced:
		Input.emulate_touch_from_mouse = true
	set_active(forced or on_phone())


func _make(kind: String) -> Btn:
	var b := Btn.new()
	b.kind = kind
	_stage.add_child(b)
	btns.append(b)
	return b


## A button has changed: its picture is drawn again (now, for a press; else within a twelfth of a second).
func stale(now := false) -> void:
	_stale = true
	_urgent = _urgent or now


## The buttons' picture at the screen's own pixels, whatever the canvas is stretched by.
func _fit() -> void:
	var k := float(DisplayServer.window_get_size().x) / maxf(1.0, size.x)
	if k <= 0.0:
		k = 1.0
	_vp.size = Vector2i((size * k).ceil()).max(Vector2i(8, 8))
	_vp.size_2d_override = Vector2i(size.ceil())
	_vp.size_2d_override_stretch = true
	if "oversampling_override" in _vp:
		_vp.set("oversampling_override", k)
	_stage.size = size
	stale(true)


## How much larger the whole interface is drawn under a thumb: 1.35 on a phone (about 65 mm of screen height), down
## to 1 on a tablet (120 mm and up) and on a desktop; --ui-scale=<n> sets it by hand.
static func ui_scale() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ui-scale="):
			return clampf(float(a.trim_prefix("--ui-scale=")), 0.8, 1.6)
	if not on_phone():
		return 1.0
	var dpi := float(DisplayServer.screen_get_dpi())
	var h := float(mini(DisplayServer.window_get_size().x, DisplayServer.window_get_size().y))
	if dpi < 60.0 or h <= 0.0:
		return 1.25
	var mm := h / dpi * 25.4
	return lerpf(1.35, 1.0, clampf((mm - 65.0) / 55.0, 0.0, 1.0))


static func on_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


## Turns the touch layout on or off: the buttons, the HUD's arrangement, and the mouse buttons' hold on the first
## three slots (a finger is also a left click, which must not swing the lance wherever the screen is touched).
func set_active(on: bool) -> void:
	active = on
	visible = on
	# a phone is held close but is small: everything on the screen is drawn larger there
	get_tree().root.content_scale_factor = ui_scale() if on else 1.0
	for k in 3:
		var act := "slot_%d" % k
		if not InputMap.has_action(act):
			continue
		if on:
			var kept: Array = []
			for ev in InputMap.action_get_events(act):
				if ev is InputEventMouseButton:
					kept.append(ev)
					InputMap.action_erase_event(act, ev)
			if not kept.is_empty():
				_mouse_ev[act] = kept
			Input.action_release(act)
		elif _mouse_ev.has(act):
			for ev in _mouse_ev[act]:
				InputMap.action_add_event(act, ev)
			_mouse_ev.erase(act)
	if not on:
		_release_all()
	if hud:
		hud.apply_touch(on)
	_bar_key = ""


## The screen's unsafe margins (notch, rounded corners, gesture bar) in canvas units: left, top, right, bottom.
func safe() -> Array[float]:
	var out: Array[float] = [0.0, 0.0, 0.0, 0.0]
	if not on_phone():
		return out
	var win := Vector2(DisplayServer.window_get_size())
	var sa := DisplayServer.get_display_safe_area()
	if win.x <= 0.0 or win.y <= 0.0 or sa.size.x <= 0 or sa.size.y <= 0:
		return out
	var k := size / win
	out[0] = maxf(0.0, sa.position.x) * k.x
	out[1] = maxf(0.0, sa.position.y) * k.y
	out[2] = maxf(0.0, win.x - sa.end.x) * k.x
	out[3] = maxf(0.0, win.y - sa.end.y) * k.y
	return out


func _playing() -> bool:
	var g := Game.inst
	return g != null and g.mode == Game.Mode.PLAY and g.player != null and g.player.controls \
			and not hud.book_open and not hud.menu_open and not hud.rewards_open


# ---- where everything sits --------------------------------------------------------------------------------------------

func _put(b: Btn, c: Vector2, d: float) -> void:
	b.size = Vector2(d, d)
	b.position = c - b.size * 0.5
	b.visible = true


func _polar(c: Vector2, r: float, deg: float) -> Vector2:
	var a := deg_to_rad(deg)
	return c + Vector2(cos(a), -sin(a)) * r


func _place() -> void:
	var m := safe()
	var W: float = size.x - float(m[2])
	var H: float = size.y - float(m[3])
	var bar: Array = Game.inst.player.skills.bar if Game.inst and Game.inst.player else []
	var c := Vector2(W - 175.0, H - 200.0)
	# the lance under the thumb, the shield (whichever skill is held) beside it, the evade between them
	var guard := -1
	var evade := -1
	for i in bar.size():
		if i == 0 or bar[i] == "":
			continue
		var d: Dictionary = Skills.DEFS[bar[i]]
		if guard < 0 and d.get("hold", false):
			guard = i
		elif evade < 0 and String(d.tags).contains("Evade"):
			evade = i
	for b in _slots:
		b.visible = false
	var rest: Array = []
	for i in bar.size():
		if i == 0:
			_put(_slots[0], c, 196.0)
		elif i == guard:
			_put(_slots[i], c + Vector2(-190.0, -5.0), 148.0)
		elif i == evade:
			_put(_slots[i], c + Vector2(-150.0, -135.0), 100.0)
		elif bar[i] != "":
			rest.append(i)
	# the rest of the bar in its order on the arc beyond: six to a page (seven if that is all of them)
	var per := 7 if rest.size() <= 7 else 6
	pages = maxi(1, int(ceil(rest.size() / float(per))))
	page = clampi(page, 0, pages - 1)
	for k in per:
		var idx := page * per + k
		if idx < rest.size():
			_put(_slots[rest[idx]], _polar(c, 334.0, 92.0 + 18.0 * k), 102.0)
	_pager.visible = pages > 1
	_other.clear()
	for k in rest.size():
		if k < page * per or k >= (page + 1) * per:
			_other.append(rest[k])
	if pages > 1:
		_put(_pager, _polar(c, 334.0, 200.0), 96.0)
	_put(_chain, c + Vector2(-10.0, -190.0), 140.0)
	# the book and the pause menu: top left under his health, out of both thumbs' way
	_put(_menu, Vector2(m[0] + 74.0, m[1] + 178.0), 76.0)
	_put(_book, Vector2(m[0] + 166.0, m[1] + 178.0), 76.0)
	queue_redraw()


func stick_rest() -> Vector2:
	var m := safe()
	return Vector2(m[0] + 250.0, size.y - m[3] - 250.0)


# ---- the frame --------------------------------------------------------------------------------------------------------

var _sig := 0

func _process(delta: float) -> void:
	if not active:
		return
	# the buttons give way to the book (whose bar they stand for) and to the menu
	visible = hud != null and not hud.book_open and not hud.menu_open and not hud.rewards_open
	var bar: Array = Game.inst.player.skills.bar if Game.inst and Game.inst.player else []
	var key := ",".join(bar)
	if key != _bar_key or size != _size_key:
		if size != _size_key:
			_fit()
		_bar_key = key
		_size_key = size
		_place()
		stale(true)
		_view.queue_redraw()
	var sk: Skills = Game.inst.player.skills if Game.inst and Game.inst.player else null
	_chain.offer = sk != null and sk.chain_id != "" and sk.now() < sk.chain_until
	if not _playing() and (_stick_id >= 0 or _look_id >= 0 or not _held.is_empty()):
		_release_all()
	_idle = 0.0 if _stick_id >= 0 else _idle + delta
	# the stick is drawn again only when it has moved (see Hud.Bar on why)
	var h := hash([_stick_id >= 0, _stick_o, _stick_v, size])
	if h != _sig:
		_sig = h
		queue_redraw()
	var now := Time.get_ticks_msec()
	if _stale and visible and (_urgent or now - _drawn_at >= 80):
		_stale = false
		_urgent = false
		_drawn_at = now
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	# the stick: a ring where the thumb landed (or where it waits), the knob riding inside it
	var held := _stick_id >= 0
	var o := _stick_o if held else stick_rest()
	var a := 0.75 if held else 0.5
	draw_circle(o, STICK_R + 26.0, Color(0.02, 0.018, 0.015, 0.3), true, -1.0, true)
	draw_arc(o, STICK_R + 26.0, 0.0, TAU, 64, Color(GOLD, 0.55 * a), 2.0, true)
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI * 0.5)
		var p := o + d * (STICK_R + 8.0)
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([p + d * 11.0, p + n * 8.0, p - n * 8.0]), Color(GOLD, 0.6 * a))
	var k := o + _stick_v * STICK_R
	draw_circle(k, 58.0, Color(0.05, 0.04, 0.03, 0.62 * a / 0.75), true, -1.0, true)
	draw_circle(k, 44.0, Color(0.3, 0.24, 0.15, 0.5 * a / 0.75), true, -1.0, true)
	draw_arc(k, 58.0, 0.0, TAU, 48, Color(GOLD, 0.95 * a), 2.5, true)


# ---- fingers ----------------------------------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not active:
		set_active(true)
	elif e is InputEventKey and e.pressed and active and not forced and not on_phone():
		set_active(false)
	if not active:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if _playing():
				_down(e.index, e.position)
		else:
			_up(e.index)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android's back: out of the book, else the pause menu and back out of it
		if hud and Game.inst and Game.inst.mode == Game.Mode.PLAY:
			_release_all()
			if hud.book_open:
				hud.set_book(false)
			else:
				hud.set_menu(not hud.menu_open)
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		# the app sent to the background mid-fight: he does not stand there being clubbed
		_release_all()
		if hud and Game.inst and Game.inst.mode == Game.Mode.PLAY and not hud.menu_open and not hud.book_open:
			hud.set_menu(true)


func _hit(at: Vector2) -> Btn:
	var best: Btn = null
	var best_d := INF
	for b in btns:
		if not b.visible or (b.kind == "chain" and not b.offer):
			continue
		var c: Vector2 = b.position + b.size * 0.5
		var d: float = at.distance_to(c) / (float(b.size.x) * 0.5 + 10.0)
		if d <= 1.0 and d < best_d:
			best_d = d
			best = b
	return best


func _down(idx: int, at: Vector2) -> void:
	var b := _hit(at)
	if b != null:
		_held[idx] = b
		_dragged[idx] = 0.0
		b.down = true
		b.pop = 1.0
		match b.kind:
			"slot":
				Input.action_press("slot_%d" % b.i)
			"chain":
				Input.action_press("chain")
			"pager":
				page = (page + 1) % pages
				_bar_key = ""
				Sfx.play("ui_hover", -10.0, 1.2)
			"book":
				_release_all()
				hud.set_book(true)
			"menu":
				_release_all()
				hud.set_menu(true)
		return
	if _stick_id < 0 and at.x < size.x * 0.42 and at.y > size.y * 0.2:
		_stick_id = idx
		var m := safe()
		_stick_o = Vector2(clampf(at.x, m[0] + STICK_R + 40.0, size.x), clampf(at.y, 0.0, size.y - m[3] - STICK_R - 40.0))
		_stick(at)
		return
	if _look_id < 0:
		_look_id = idx


func _drag(idx: int, at: Vector2, rel: Vector2) -> void:
	if idx == _stick_id:
		_stick(at)
	elif idx == _look_id:
		_look(rel)
	elif _held.has(idx):
		_dragged[idx] += rel.length()
		if _dragged[idx] > 30.0:
			_look(rel)


func _up(idx: int) -> void:
	if idx == _stick_id:
		_stick_id = -1
		_stick_v = Vector2.ZERO
		_moves()
	elif idx == _look_id:
		_look_id = -1
	elif _held.has(idx):
		var b: Btn = _held[idx]
		_held.erase(idx)
		_dragged.erase(idx)
		_let_go(b)


func _let_go(b: Btn) -> void:
	for o in _held.values():
		if o == b:
			return      # another finger still has it
	b.down = false
	if b.kind == "slot":
		Input.action_release("slot_%d" % b.i)
	elif b.kind == "chain":
		Input.action_release("chain")


func _release_all() -> void:
	_stick_id = -1
	_stick_v = Vector2.ZERO
	_look_id = -1
	_moves()
	var held := _held.values()
	_held.clear()
	_dragged.clear()
	for b in held:
		_let_go(b)


func _stick(at: Vector2) -> void:
	var d: Vector2 = at - _stick_o
	# past the rim the base is dragged along, so the thumb never runs off the stick
	if d.length() > STICK_R:
		_stick_o += d - d.normalized() * STICK_R
		d = at - _stick_o
	_stick_v = d / STICK_R
	_moves()


## The stick as the four movement actions, each with its strength (a half-pushed stick walks).
func _moves() -> void:
	var v := _stick_v
	var l := v.length()
	if l < DEAD:
		v = Vector2.ZERO
	else:
		# from the dead zone out: his walk (1.2 m/s) through the first half of the travel, a full run at the rim
		v = v / l * lerpf(0.22, 1.0, pow(clampf((l - DEAD) / (0.92 - DEAD), 0.0, 1.0), 1.6))
	for a in [["move_r", v.x], ["move_l", -v.x], ["move_b", v.y], ["move_f", -v.y]]:
		if not InputMap.has_action(a[0]):
			continue
		if a[1] > 0.01:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])


func _look(rel: Vector2) -> void:
	if Game.inst and Game.inst.player and _playing():
		Game.inst.player.cam.look(rel * LOOK)


# ---- the buttons' picture on the screen -------------------------------------------------------------------------------

class PadView extends Control:
	var pad: TouchPad

	func _draw() -> void:
		if pad == null or pad._vp == null:
			return
		var tex := pad._vp.get_texture()
		var k := Vector2(pad._vp.size) / pad.size
		var all := Rect2(Vector2.ZERO, pad.size)
		# the thumb's cluster as one piece (the buttons' rims and rings reach past their own squares, and two pieces
		# that overlapped would be laid on twice); the book and the menu, up in the corner, each their own
		var cluster := Rect2()
		var pieces: Array[Rect2] = []
		for b in pad.btns:
			if not b.visible and b.kind != "chain":
				continue
			var r := Rect2(b.position, b.size)
			if b.kind == "book" or b.kind == "menu":
				pieces.append(r.grow(6.0))
			else:
				cluster = r if cluster.size == Vector2.ZERO else cluster.merge(r)
		if cluster.size != Vector2.ZERO:
			pieces.append(cluster.grow(20.0))
		for r in pieces:
			var q := r.intersection(all)
			draw_texture_rect_region(tex, q, Rect2(q.position * k, q.size * k))


# ---- a round button ---------------------------------------------------------------------------------------------------

class Btn extends Control:
	var kind := "slot"
	var i := -1
	var down := false
	var offer := false
	var pop := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	var _sig := 0

	## Drawn again only when what it shows has changed (see Hud.Bar): a cooldown's sweep moves in 120 steps, a
	## pulsing rim 25 times a second, and a button at rest is not drawn again at all.
	var _was_down := false

	func _process(delta: float) -> void:
		pop = maxf(0.0, pop - delta * 5.0)
		if not visible or not TouchPad.inst.visible:
			return
		var a: Array = [down, offer, int(pop * 12.0)]
		var sk := _skills()
		if kind == "pager":
			a.append(TouchPad.inst.pages)
			a.append(TouchPad.inst.page)
			if sk:
				for i2 in TouchPad.inst._other:
					var oid := str(sk.bar[i2])
					if oid != "" and sk.usable(oid):
						a.append(true)
						break
		elif sk and (kind == "slot" or kind == "chain"):
			var id: String = sk.chain_id if kind == "chain" else str(sk.bar[i])
			a.append(id)
			if id != "" and Skills.DEFS.has(id) and not (kind == "chain" and not offer):
				var d: Dictionary = Skills.DEFS[id]
				var rem := sk.ready_in(id)
				if rem > 0.0:
					a.append(int(120.0 * rem / Hud.inst.cd_total(id)))
					a.append(ceili(rem * 10.0))
				a.append(sk.player.mp < float(d.mp) * (0.5 if kind == "chain" else 1.0))
				a.append(sk.usable(id))
				if kind == "chain":
					a.append(Time.get_ticks_msec() / 40)
					a.append(int(80.0 * (sk.chain_until - sk.now()) / Skills.CHAIN_WINDOW))
				elif sk.chain_id == id and sk.now() < sk.chain_until:
					a.append(Time.get_ticks_msec() / 40)
				if kind == "slot" and i < Hud.inst.slots.size():
					a.append(int(Hud.inst.slots[i].flash * 24.0))
					a.append(Hud.inst.slots[i].flash_ok)
		var h := hash(a)
		if h != _sig:
			_sig = h
			queue_redraw()
			TouchPad.inst.stale(down != _was_down)
			_was_down = down

	func _skills() -> Skills:
		return Game.inst.player.skills if Game.inst and Game.inst.player else null

	func _draw() -> void:
		var sk := _skills()
		var c := size * 0.5
		var rad := size.x * 0.5
		var t := Time.get_ticks_msec() / 1000.0
		var gold := TouchPad.GOLD
		# pressed: it sinks a little
		var s := 0.93 if down else 1.0 + pop * 0.05
		draw_set_transform(c * (1.0 - s), 0.0, Vector2(s, s))
		# idle buttons sit back a little so the fight shows through; the one under the thumb is solid
		modulate.a = 1.0 if (down or (kind == "chain" and offer)) else 0.8
		if kind == "book" or kind == "menu" or kind == "pager":
			draw_circle(c, rad, Color(0.03, 0.025, 0.02, 0.62), true, -1.0, true)
			draw_arc(c, rad - 1.0, 0.0, TAU, 40, Color(gold, 0.85), 2.0, true)
			var col := Color(0.95, 0.88, 0.72)
			if kind == "pager":
				# the bar's other page: two chevrons, and a dot for each page
				for k in 2:
					var x := c.x - 9.0 + k * 14.0
					draw_polyline(PackedVector2Array([Vector2(x - 6, c.y - 16), Vector2(x + 4, c.y - 5), Vector2(x - 6, c.y + 6)]), col, 3.0, true)
				var n: int = TouchPad.inst.pages
				for k in n:
					var on := k == TouchPad.inst.page
					draw_circle(Vector2(c.x + (k - (n - 1) * 0.5) * 14.0, c.y + rad * 0.52), 4.0 if on else 3.0, col if on else Color(col, 0.4), true, -1.0, true)
				# something on the page not showing is ready: a gold light on the rim
				if sk:
					for i2 in TouchPad.inst._other:
						var oid := str(sk.bar[i2])
						if oid != "" and sk.usable(oid):
							draw_arc(c, rad - 1.0, 0.0, TAU, 40, Color(1.0, 0.84, 0.45, 0.95), 3.5, true)
							draw_circle(c + Vector2(rad * 0.62, -rad * 0.62), 7.0, Color(1.0, 0.86, 0.45), true, -1.0, true)
							break
			elif kind == "menu":
				for k in 3:
					var y := c.y + (k - 1) * rad * 0.3
					draw_line(Vector2(c.x - rad * 0.38, y), Vector2(c.x + rad * 0.38, y), col, 3.0, true)
			else:
				# an open book
				var w := rad * 0.5
				var h := rad * 0.36
				for sgn in [-1.0, 1.0]:
					var pts := PackedVector2Array([c + Vector2(0, -h * 0.8), c + Vector2(sgn * w, -h), c + Vector2(sgn * w, h * 0.9), c + Vector2(0, h * 1.1)])
					draw_polyline(pts, col, 2.5, true)
				draw_line(c + Vector2(0, -h * 0.8), c + Vector2(0, h * 1.1), col, 2.5, true)
			return
		var id := ""
		if sk:
			id = sk.chain_id if kind == "chain" else str(sk.bar[i])
		if kind == "chain" and not offer:
			return
		if id == "" or not Skills.DEFS.has(id):
			return
		var d: Dictionary = Skills.DEFS[id]
		var col: Color = d.col
		var rem := sk.ready_in(id)
		var short := sk.player.mp < float(d.mp) * (0.5 if kind == "chain" else 1.0)
		var waiting := id == "shield_counter" and not sk.usable(id) and rem <= 0.0
		var dim := 0.5 if (rem > 0.0 or waiting) else 1.0
		# the disc: dark, lit from inside in the skill's colour
		draw_circle(c, rad, Color(col.r * 0.09, col.g * 0.09, col.b * 0.11, 0.8), true, -1.0, true)
		draw_circle(c + Vector2(0, -rad * 0.08), rad * 0.8, Color(col.r * 0.5 * dim, col.g * 0.5 * dim, col.b * 0.5 * dim, 0.32), true, -1.0, true)
		draw_circle(c + Vector2(0, -rad * 0.12), rad * 0.52, Color(col.r * 0.7 * dim, col.g * 0.7 * dim, col.b * 0.7 * dim, 0.34), true, -1.0, true)
		var labelled := kind != "chain" and TouchPad.LABELS.has(id)
		var side := rad * (1.12 if labelled else 1.28)
		var ir := Rect2(c - Vector2(side, side) * 0.5 - Vector2(0, rad * 0.12 if labelled else 0.0), Vector2(side, side))
		var em := col.lerp(Color(1, 0.98, 0.92), 0.62) * Color(dim, dim, dim, 1)
		Hud._emblem(self, d.icon, ir, Color(0, 0, 0, 0.55), Vector2(1.6, 1.8) * side / 56.0)
		Hud._emblem(self, d.icon, ir, em, Vector2.ZERO)
		if rem > 0.0:
			var frac := clampf(rem / Hud.inst.cd_total(id), 0.0, 1.0)
			var pts := PackedVector2Array([c])
			var n := maxi(3, int(48 * frac))
			for k in n + 1:
				var a := -PI / 2 + TAU * (1.0 - frac) + TAU * frac * k / n
				pts.append(c + Vector2(cos(a), sin(a)) * (rad - 1.0))
			if frac < 0.995:
				draw_colored_polygon(pts, Color(0, 0, 0, 0.6))
			else:
				draw_circle(c, rad - 1.0, Color(0, 0, 0, 0.6), true, -1.0, true)
			Hud.text_c(self, Rect2(Vector2.ZERO, size), str(int(ceil(rem))) if rem >= 1.0 else "%.1f" % rem, int(rad * 0.62), Color(1, 0.96, 0.85))
		elif short:
			draw_circle(c, rad - 1.0, Color(0.1, 0.2, 0.6, 0.45), true, -1.0, true)
		# the rim: gold; brighter under the thumb; pulsing when this is the chain on offer
		var chained := kind == "chain" or (sk.chain_id == id and sk.now() < sk.chain_until)
		if chained:
			var pulse := 0.55 + 0.45 * sin(t * 12.0)
			draw_arc(c, rad + 3.0, 0.0, TAU, 56, Color(1.0, 0.8, 0.35, 0.25 + 0.25 * pulse), 9.0, true)
			draw_arc(c, rad - 2.0, 0.0, TAU, 56, Color(1.0, 0.86, 0.45, pulse), 4.0, true)
		else:
			draw_arc(c, rad - 1.5, 0.0, TAU, 56, Color(gold, 1.0 if down else 0.8), 3.5 if down else 2.5, true)
		if kind == "chain":
			# the time left to take it, as the rim burning down
			var left := clampf((sk.chain_until - sk.now()) / Skills.CHAIN_WINDOW, 0.0, 1.0)
			draw_arc(c, rad + 8.0, -PI / 2, -PI / 2 + TAU * left, 56, Color(1.0, 0.9, 0.6, 0.95), 4.0, true)
		if labelled:
			# its name, so three shields are not told apart by squinting
			var txt: String = TouchPad.LABELS[id]
			if d.get("hold", false):
				txt = "Hold"
			Hud.text_c(self, Rect2(0, size.y * 0.69, size.x, size.y * 0.2), txt, maxi(15, int(rad * 0.32)), Color(1.0, 0.95, 0.84, 0.95 * (0.7 if dim < 1.0 else 1.0)), Hud.font_body(), 4)
		if down:
			draw_circle(c, rad - 1.0, Color(1.0, 0.92, 0.7, 0.16), true, -1.0, true)
		# the bar's own flash: taken, or refused
		if kind == "slot" and i < Hud.inst.slots.size():
			var fl: float = Hud.inst.slots[i].flash
			if fl > 0.0:
				var fc := Color(1.0, 0.9, 0.6, fl * 0.5) if Hud.inst.slots[i].flash_ok else Color(1.0, 0.2, 0.1, fl * 0.45)
				draw_circle(c, rad - 1.0, fc, true, -1.0, true)
