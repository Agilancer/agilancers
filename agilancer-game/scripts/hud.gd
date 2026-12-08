## Everything drawn over the world: the loading veil, the title, the fighting HUD (health and mana, the 15-slot bar,
## the target frame, the chain prompt, the crosshair), the skill book, the pause menu and the death screen.
class_name Hud
extends CanvasLayer

static var inst: Hud
static var no_capture := false     # the test harness leaves the mouse alone
static var _ft: Font
static var _fb: Font
static var _radial: GradientTexture2D

const CREAM := Color(0.93, 0.88, 0.76)
const GOLD := Color(1.0, 0.84, 0.52)
const DIM := Color(0.62, 0.56, 0.46)
const BORDER := Color(0.72, 0.56, 0.32, 0.8)
const PANEL := Color(0.035, 0.03, 0.025, 0.92)
const SLOT := 56.0

var book_open := false
var menu_open := false

var ui: Control
var veil: ColorRect
var loading: Control
var title: Control
var play: Control
var dead_scr: Control
var book: Control
var menu: Control

var _load_fill: ColorRect
var _load_label: Label
var _logo_tex: Texture2D
var _title_logo: TextureRect
var _armor_btns: Array[Button] = []
var _armor_name: Label
var _begin_btn: Button

var slots: Array = []
var hp_bar: Bar
var mp_bar: Bar
var target: Kobold
var _target_t := 0.0
var _tgt_box: Control
var _tgt_name: Label
var _tgt_bar: Bar
var _tgt_state: Label
var _chain: ChainPrompt
var _toast: Label
var _announce: Label
var _kills: Label
var _vig: ShaderMaterial
var _hurt := 0.0
var _cross: Crosshair
var _buffs: BuffRow
var _cd_total := {}
var _last_wave := 0

var _sel := ""
var _det_icon: IconView
var _det_name: Label
var _det_meta: Label
var _det_desc: Label
var _det_chain: Label
var _det_points: Label
var _det_glyphs: VBoxContainer
var _tiles: Array = []
var _dead_sub: Label
var _hint: PanelContainer
var _chips: ChipRow
var _tgt_dead_t := 0.0
var pad: TouchPad               # the touch controls (scripts/touch.gd)
var _bar: Control
var _plate: Panel
var _vitals: Control            # where health and mana sit on a touch screen: top left
var _help: Label
var _title_help: Label
var _book_panel: Control
var _book_tip: Label
var _book_close: Button
var _sta: StaBar
var _threat: ThreatRing
var _tip: PanelContainer
var _tip_label: Label
var _tips_seen := {}
var _tip_queue: Array = []
var _tip_t := 0.0
var rewards: Control
var _rw_cards: Array = []
var _rw_picked: Array = []
var _rw_need := 2
var _rw_go: Button
var _rw_title: Label
var _end_title: Label
var _end_stats: Label
var _end_btn: Button
var rewards_open := false
var _announce_tw: Tween
var _cap_next := 0
var _rotate: Control

const TITLE_KEYS := "WASD move   ·   Mouse aim   ·   LMB lance   ·   RMB hold the shield   ·   Space chain   ·   K skill book   ·   Esc menu"
const TITLE_TOUCH := "Left thumb moves   ·   Drag to aim   ·   Big button: the lance   ·   Hold the shield to block   ·   Gold button: chain"
const BOOK_KEYS := "Drag a skill onto your bar. Drag between slots to swap; right-click a slot to clear it."
const BOOK_TOUCH := "Drag a skill onto the bar below. Drag between slots to swap; drag one back up here to clear it."
var _bar_w := 0.0

const HELP_KEYS := "WASD  move          Mouse  aim and turn          Wheel  zoom\nLMB  lance combo          RMB  hold the tower shield\nSpace  chain into the skill shown          K / Tab  skill book\nQ E R F · 1-5 · Z X C · MMB  the rest of your bar"
const HELP_TOUCH := "Left thumb  move (push a little to walk)\nDrag anywhere else  aim and turn\nBig button  lance combo          Shield  hold to block\nThe gold button that appears  chain into the next skill"

const ARMOR_NAMES := ["Gilded Vanguard", "Warden's Plate", "Ashen Bulwark", "Sable Oathkeeper"]


func _init() -> void:
	inst = self
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


# ---- fonts and drawing -------------------------------------------------------------------------------------------

## Every face asks for lining figures (Constantia's default old-style ones make "1170" read like "1I7o").
static func _lining(f: Font) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	var ts := TextServerManager.get_primary_interface()
	v.opentype_features = {ts.name_to_tag("lnum"): 1, ts.name_to_tag("pnum"): 1}
	return v


static func font_title() -> Font:
	if _ft == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Trajan Pro", "Cinzel", "Constantia", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
		f.font_weight = 700
		_ft = _lining(f)
	return _ft


static func font_body() -> Font:
	if _fb == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Constantia", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
		f.font_weight = 400
		_fb = _lining(f)
	return _fb


static var _fn: Font

## Figures for damage and bars: a heavy serif whose numerals are all cap height (Cambria and Palatino draw lining
## figures by default).
static func font_numbers() -> Font:
	if _fn == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cambria", "Palatino Linotype", "Book Antiqua", "Constantia", "Georgia", "serif"])
		f.font_weight = 700
		_fn = _lining(f)
	return _fn


static func spaced(f: Font, px: int) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = px
	return v


static func radial() -> GradientTexture2D:
	if _radial == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.42)
		t.fill_to = Vector2(0.5, 1.05)
		t.width = 64
		t.height = 64
		_radial = t
	return _radial


static func text_c(ci: CanvasItem, r: Rect2, s: String, size: int, col: Color, f: Font = null, outline := 4) -> void:
	if f == null:
		f = font_title()
	var base := r.position.y + (r.size.y + f.get_ascent(size) - f.get_descent(size)) * 0.5
	if outline > 0:
		ci.draw_string_outline(f, Vector2(r.position.x, base), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, outline, Color(0, 0, 0, 0.85))
	ci.draw_string(f, Vector2(r.position.x, base), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, col)


## A skill's icon: a glowing ground in its colour and a pale emblem drawn over it with a shadow.
static func draw_icon(ci: CanvasItem, key: String, r: Rect2, col: Color, dim := 1.0) -> void:
	ci.draw_rect(r, Color(col.r * 0.10, col.g * 0.10, col.b * 0.12, 1.0))
	ci.draw_texture_rect(radial(), r, false, Color(col.r * 0.62 * dim, col.g * 0.62 * dim, col.b * 0.62 * dim, 0.95))
	var em := col.lerp(Color(1, 0.98, 0.92), 0.62) * Color(dim, dim, dim, 1)
	var sh := Color(0, 0, 0, 0.55)
	var inner := r.grow(-r.size.x * 0.08)
	_emblem(ci, key, inner, sh, Vector2(1.6, 1.8) * r.size.x / 56.0)
	_emblem(ci, key, inner, em, Vector2.ZERO)


static func _pv(r: Rect2, off: Vector2, a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(0, a.size(), 2):
		out.append(r.position + Vector2(a[k], a[k + 1]) * r.size + off)
	return out


static func _ln(ci: CanvasItem, r: Rect2, off: Vector2, a: Array, c: Color, w := 1.0) -> void:
	ci.draw_polyline(_pv(r, off, a), c, maxf(1.2, r.size.x * 0.06 * w), true)


static func _pg(ci: CanvasItem, r: Rect2, off: Vector2, a: Array, c: Color) -> void:
	var p := _pv(r, off, a)
	if Geometry2D.triangulate_polygon(p).size() > 0:
		ci.draw_colored_polygon(p, c)


static func _ci(ci: CanvasItem, r: Rect2, off: Vector2, x: float, y: float, rad: float, c: Color, filled := true, w := 1.0) -> void:
	var p := r.position + Vector2(x, y) * r.size + off
	if filled:
		ci.draw_circle(p, rad * r.size.x, c, true, -1.0, true)
	else:
		ci.draw_arc(p, rad * r.size.x, 0, TAU, 32, c, maxf(1.2, r.size.x * 0.06 * w), true)


static func _ar(ci: CanvasItem, r: Rect2, off: Vector2, x: float, y: float, rad: float, a0: float, a1: float, c: Color, w := 1.0) -> void:
	ci.draw_arc(r.position + Vector2(x, y) * r.size + off, rad * r.size.x, a0, a1, 24, c, maxf(1.2, r.size.x * 0.06 * w), true)


## A lance from `a` (butt) to `b` (tip) in unit coordinates, with its cone guard.
static func _lance(ci: CanvasItem, r: Rect2, off: Vector2, ax: float, ay: float, bx: float, by: float, c: Color, w := 1.0) -> void:
	var a := Vector2(ax, ay)
	var b := Vector2(bx, by)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var tip0 := b - d * 0.2
	_ln(ci, r, off, [a.x, a.y, tip0.x, tip0.y], c, 0.8 * w)
	var t1 := tip0 + n * 0.055 * w
	var t2 := tip0 - n * 0.055 * w
	_pg(ci, r, off, [b.x, b.y, t1.x, t1.y, t2.x, t2.y], c)
	var g0 := a + d * 0.16
	var g1 := a + d * 0.32
	var q1 := g0 + n * 0.1 * w
	var q2 := g0 - n * 0.1 * w
	_pg(ci, r, off, [g1.x, g1.y, q1.x, q1.y, q2.x, q2.y], c)


static func _shield(ci: CanvasItem, r: Rect2, off: Vector2, cx: float, cy: float, s: float, c: Color, cross := true) -> void:
	var pts := []
	for p in [[-0.22, -0.32], [0.22, -0.32], [0.24, 0.12], [0.0, 0.36], [-0.24, 0.12], [-0.22, -0.32]]:
		pts.append(cx + p[0] * s)
		pts.append(cy + p[1] * s)
	var fill := pts.slice(0, pts.size() - 2)
	_pg(ci, r, off, fill, Color(c.r, c.g, c.b, c.a * 0.22))
	_ln(ci, r, off, pts, c, 0.8)
	if cross:
		_ln(ci, r, off, [cx, cy - 0.22 * s, cx, cy + 0.24 * s], c, 0.6)
		_ln(ci, r, off, [cx - 0.14 * s, cy - 0.08 * s, cx + 0.14 * s, cy - 0.08 * s], c, 0.6)


static func _emblem(ci: CanvasItem, key: String, r: Rect2, c: Color, o: Vector2) -> void:
	var faint := Color(c.r, c.g, c.b, c.a * 0.55)
	match key:
		"thrust":
			_lance(ci, r, o, 0.14, 0.86, 0.86, 0.14, c)
			_ln(ci, r, o, [0.1, 0.58, 0.3, 0.38], faint, 0.5)
			_ln(ci, r, o, [0.42, 0.9, 0.62, 0.7], faint, 0.5)
		"shield":
			_shield(ci, r, o, 0.5, 0.5, 1.6, c)
		"counter":
			_shield(ci, r, o, 0.38, 0.52, 1.2, c, false)
			_ar(ci, r, o, 0.52, 0.5, 0.32, -PI * 0.75, PI * 0.25, c, 0.7)
			_pg(ci, r, o, [0.75, 0.72, 0.86, 0.6, 0.66, 0.6], c)
		"bash":
			_shield(ci, r, o, 0.38, 0.5, 1.3, c, false)
			for a in [-0.9, -0.45, 0.0, 0.45, 0.9]:
				_ln(ci, r, o, [0.7 + cos(a) * 0.06, 0.48 + sin(a) * 0.06, 0.7 + cos(a) * 0.22, 0.48 + sin(a) * 0.22], c, 0.55)
		"barrage":
			_shield(ci, r, o, 0.36, 0.48, 1.1, faint, false)
			_shield(ci, r, o, 0.6, 0.54, 1.2, c, false)
		"wallop":
			_shield(ci, r, o, 0.5, 0.4, 1.25, c, false)
			_ln(ci, r, o, [0.5, 0.86, 0.3, 0.94], c, 0.5)
			_ln(ci, r, o, [0.5, 0.86, 0.72, 0.95], c, 0.5)
			_ln(ci, r, o, [0.5, 0.86, 0.54, 0.99], c, 0.5)
			_ln(ci, r, o, [0.1, 0.88, 0.9, 0.88], faint, 0.4)
		"spring":
			_ar(ci, r, o, 0.38, 0.92, 0.3, PI * 1.08, PI * 1.62, faint, 0.5)
			_lance(ci, r, o, 0.2, 0.82, 0.88, 0.14, c)
		"debilitate":
			_lance(ci, r, o, 0.12, 0.78, 0.78, 0.3, c)
			_ln(ci, r, o, [0.78, 0.56, 0.78, 0.88], c, 0.6)
			_pg(ci, r, o, [0.66, 0.78, 0.9, 0.78, 0.78, 0.94], c)
		"lockdown":
			_ln(ci, r, o, [0.2, 0.62, 0.8, 0.94], faint, 0.6)
			_ln(ci, r, o, [0.8, 0.62, 0.2, 0.94], faint, 0.6)
			_lance(ci, r, o, 0.5, 0.06, 0.5, 0.82, c)
		"backstep":
			_ln(ci, r, o, [0.56, 0.24, 0.3, 0.5, 0.56, 0.76], c, 0.9)
			_ln(ci, r, o, [0.8, 0.24, 0.54, 0.5, 0.8, 0.76], faint, 0.9)
		"shout":
			_ci(ci, r, o, 0.2, 0.5, 0.09, c)
			_ar(ci, r, o, 0.2, 0.5, 0.24, -0.75, 0.75, c, 0.6)
			_ar(ci, r, o, 0.2, 0.5, 0.42, -0.7, 0.7, c, 0.6)
			_ar(ci, r, o, 0.2, 0.5, 0.6, -0.62, 0.62, faint, 0.6)
		"leash":
			for k in 5:
				var u := k / 4.0
				_ci(ci, r, o, lerpf(0.16, 0.58, u), lerpf(0.86, 0.44, u), 0.05, c, false, 0.45)
			_ln(ci, r, o, [0.6, 0.42, 0.74, 0.18], c, 0.6)
			_ar(ci, r, o, 0.7, 0.3, 0.12, -PI * 0.5, PI * 0.75, c, 0.6)
		"chains":
			_ci(ci, r, o, 0.5, 0.5, 0.11, c)
			for k in 8:
				var a := TAU * k / 8.0
				for j in 2:
					var rr := 0.22 + j * 0.13
					_ci(ci, r, o, 0.5 + cos(a) * rr, 0.5 + sin(a) * rr, 0.035, c, false, 0.35)
		"onslaught":
			_shield(ci, r, o, 0.6, 0.5, 1.4, c)
			for y in [0.34, 0.5, 0.66]:
				_ln(ci, r, o, [0.08, y, 0.3, y], faint, 0.5)
		"lunge":
			_lance(ci, r, o, 0.1, 0.5, 0.92, 0.5, c)
			_ln(ci, r, o, [0.08, 0.3, 0.4, 0.3], faint, 0.45)
			_ln(ci, r, o, [0.14, 0.7, 0.46, 0.7], faint, 0.45)
		"intercept":
			_ln(ci, r, o, [0.12, 0.78, 0.42, 0.5, 0.36, 0.66, 0.8, 0.26], c, 0.8)
			_pg(ci, r, o, [0.9, 0.16, 0.66, 0.22, 0.82, 0.38], c)
		"leap":
			_ar(ci, r, o, 0.5, 0.84, 0.36, PI * 1.05, PI * 1.95, c, 0.7)
			_pg(ci, r, o, [0.84, 0.86, 0.76, 0.66, 0.94, 0.7], c)
			_ln(ci, r, o, [0.1, 0.9, 0.9, 0.9], faint, 0.4)
		"skyfall":
			_ln(ci, r, o, [0.5, 0.08, 0.5, 0.56], c, 1.0)
			_pg(ci, r, o, [0.5, 0.72, 0.34, 0.5, 0.66, 0.5], c)
			_ar(ci, r, o, 0.5, 0.82, 0.3, PI * 0.05, PI * 0.95, c, 0.5)
		"comet":
			_ci(ci, r, o, 0.64, 0.66, 0.15, c)
			_ln(ci, r, o, [0.52, 0.56, 0.14, 0.14], faint, 0.7)
			_ln(ci, r, o, [0.6, 0.52, 0.32, 0.1], faint, 0.5)
			_ln(ci, r, o, [0.5, 0.62, 0.1, 0.36], faint, 0.5)
		"bomb":
			_ci(ci, r, o, 0.5, 0.56, 0.22, c)
			for k in 8:
				var a := TAU * k / 8.0 + 0.2
				var p0 := Vector2(0.5, 0.56) + Vector2(cos(a), sin(a)) * 0.2
				var p1 := Vector2(0.5, 0.56) + Vector2(cos(a), sin(a)) * 0.36
				var nn := Vector2(-sin(a), cos(a)) * 0.05
				_pg(ci, r, o, [p1.x, p1.y, p0.x + nn.x, p0.y + nn.y, p0.x - nn.x, p0.y - nn.y], c)
			_ci(ci, r, o, 0.66, 0.16, 0.05, Color(1, 0.7, 0.3, c.a))
		"mine":
			_ar(ci, r, o, 0.5, 0.76, 0.24, PI, TAU, c, 1.4)
			for a in [PI * 1.15, PI * 1.38, PI * 1.62, PI * 1.85]:
				_ln(ci, r, o, [0.5 + cos(a) * 0.26, 0.76 + sin(a) * 0.26, 0.5 + cos(a) * 0.38, 0.76 + sin(a) * 0.38], c, 0.6)
			_ln(ci, r, o, [0.1, 0.8, 0.9, 0.8], faint, 0.45)
			_ln(ci, r, o, [0.5, 0.12, 0.5, 0.3], c, 0.7)
			_ci(ci, r, o, 0.5, 0.38, 0.03, c)
		"hammers":
			_ar(ci, r, o, 0.5, 0.5, 0.3, 0, TAU, faint, 0.35)
			for k in 3:
				var a := TAU * k / 3.0 - PI / 2
				var p := Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * 0.3
				var d := Vector2(-sin(a), cos(a)) * 0.1
				var h := Vector2(cos(a), sin(a)) * 0.06
				_pg(ci, r, o, [p.x - d.x - h.x, p.y - d.y - h.y, p.x + d.x - h.x, p.y + d.y - h.y, p.x + d.x + h.x, p.y + d.y + h.y, p.x - d.x + h.x, p.y - d.y + h.y], c)
				var e := p - Vector2(cos(a), sin(a)) * 0.2
				_ln(ci, r, o, [p.x, p.y, e.x, e.y], c, 0.45)
		"consecrate":
			_ar(ci, r, o, 0.5, 0.78, 0.36, 0, TAU, faint, 0.4)
			for f in [[0.3, 0.42, 0.12], [0.5, 0.2, 0.16], [0.7, 0.42, 0.12]]:
				var x: float = f[0]
				var top: float = f[1]
				var w: float = f[2]
				_pg(ci, r, o, [x, top, x + w * 0.9, 0.62, x + w * 0.5, 0.8, x - w * 0.5, 0.8, x - w * 0.9, 0.62], c)
		"thunder":
			_pg(ci, r, o, [0.6, 0.06, 0.26, 0.54, 0.46, 0.54, 0.34, 0.94, 0.76, 0.42, 0.54, 0.42, 0.68, 0.06], c)
		"earth":
			_pg(ci, r, o, [0.1, 0.86, 0.24, 0.46, 0.36, 0.86], c)
			_pg(ci, r, o, [0.34, 0.86, 0.5, 0.18, 0.66, 0.86], c)
			_pg(ci, r, o, [0.64, 0.86, 0.78, 0.5, 0.9, 0.86], c)
			_ln(ci, r, o, [0.06, 0.88, 0.94, 0.88], faint, 0.45)
		"tempest":
			var pts := []
			for k in 40:
				var u := k / 39.0
				var a := u * PI * 3.4
				var rr := 0.05 + u * 0.36
				pts.append(0.5 + cos(a) * rr)
				pts.append(0.5 + sin(a) * rr)
			_ln(ci, r, o, pts, c, 0.7)
		"storm":
			for l in [[0.2, 0.1, 0.62], [0.42, 0.04, 0.78], [0.64, 0.14, 0.7], [0.84, 0.06, 0.56]]:
				_lance(ci, r, o, l[0], l[1], l[0], l[2], c, 0.6)
			_ln(ci, r, o, [0.08, 0.9, 0.92, 0.9], faint, 0.4)
		"judgement":
			_pg(ci, r, o, [0.4, 0.0, 0.6, 0.0, 0.58, 0.78, 0.42, 0.78], Color(c.r, c.g, c.b, c.a * 0.45))
			_ln(ci, r, o, [0.5, 0.0, 0.5, 0.78], c, 0.6)
			for a in [-2.6, -2.1, -1.0, -0.5]:
				_ln(ci, r, o, [0.5 + cos(a) * 0.14, 0.8 + sin(a) * 0.14, 0.5 + cos(a) * 0.32, 0.8 + sin(a) * 0.32], c, 0.45)
			_ar(ci, r, o, 0.5, 0.8, 0.3, 0.1, PI - 0.1, faint, 0.4)
		"nova":
			var pts := []
			for k in 17:
				var a := TAU * k / 16.0 - PI / 2
				var rr := 0.42 if k % 2 == 0 else 0.17
				pts.append(0.5 + cos(a) * rr)
				pts.append(0.5 + sin(a) * rr)
			_pg(ci, r, o, pts.slice(0, pts.size() - 2), c)
		"ironwill":
			_shield(ci, r, o, 0.5, 0.5, 1.6, c, false)
			_ln(ci, r, o, [0.5, 0.72, 0.5, 0.34], c, 0.8)
			_pg(ci, r, o, [0.5, 0.24, 0.38, 0.4, 0.62, 0.4], c)
		"rush":
			_ln(ci, r, o, [0.24, 0.56, 0.5, 0.3, 0.76, 0.56], c, 0.9)
			_ln(ci, r, o, [0.24, 0.82, 0.5, 0.56, 0.76, 0.82], faint, 0.9)
		_:
			_ci(ci, r, o, 0.5, 0.5, 0.2, c)


# ---- building -----------------------------------------------------------------------------------------------------

func _ready() -> void:
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = _theme()
	add_child(ui)
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		_logo_tex = load("res://assets/ui/logo.png")
	_build_play()
	_build_book()
	_build_menu()
	_build_rewards()
	_build_dead()
	_build_title()
	_build_loading()
	veil = ColorRect.new()
	veil.color = Color(0, 0, 0, 0)
	_full(veil)
	ui.add_child(veil)
	# a phone held upright: the game is laid out for a wide screen, so it asks to be turned
	_rotate = ColorRect.new()
	_rotate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(_rotate as ColorRect).color = Color(0.02, 0.018, 0.015, 0.96)
	_rotate.mouse_filter = Control.MOUSE_FILTER_STOP
	_rotate.visible = false
	var rl := _label("Turn your phone sideways", 120, GOLD, font_title())
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rl.offset_left = 120
	rl.offset_right = -120
	_rotate.add_child(rl)
	ui.add_child(_rotate)
	apply_touch(TouchPad.active)
	get_viewport().size_changed.connect(func() -> void: apply_touch(TouchPad.active))


func _full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _sb(bg: Color, border: Color, bw := 1, pad := Vector2(18, 9)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(2)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	s.anti_aliasing = true
	return s


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 20
	var bn := _sb(Color(0.05, 0.04, 0.03, 0.78), Color(0.8, 0.62, 0.34, 0.8))
	bn.shadow_color = Color(0, 0, 0, 0.45)
	bn.shadow_size = 6
	bn.border_width_bottom = 2
	t.set_stylebox("normal", "Button", bn)
	var bh := _sb(Color(0.16, 0.11, 0.05, 0.88), Color(1.0, 0.84, 0.52, 1.0))
	bh.shadow_color = Color(1.0, 0.7, 0.3, 0.22)
	bh.shadow_size = 10
	bh.border_width_bottom = 2
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", _sb(Color(0.32, 0.22, 0.08, 0.9), Color(1.0, 0.86, 0.55, 1.0), 2))
	t.set_stylebox("hover_pressed", "Button", _sb(Color(0.36, 0.25, 0.1, 0.92), Color(1.0, 0.9, 0.6, 1.0), 2))
	t.set_stylebox("disabled", "Button", _sb(Color(0.04, 0.035, 0.03, 0.5), Color(0.4, 0.34, 0.25, 0.3)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", GOLD)
	t.set_color("font_pressed_color", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_hover_pressed_color", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_focus_color", "Button", CREAM)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.45, 0.38))
	t.set_font("font", "Button", font_title())
	t.set_font_size("font_size", "Button", 22)
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.7))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	var p := _sb(PANEL, BORDER, 1, Vector2(26, 22))
	p.shadow_color = Color(0, 0, 0, 0.5)
	p.shadow_size = 18
	t.set_stylebox("panel", "PanelContainer", p)
	t.set_stylebox("panel", "Panel", p)
	var sep := StyleBoxLine.new()
	sep.color = Color(0.72, 0.56, 0.32, 0.4)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 14)
	return t


func _label(text: String, size := 20, col := CREAM, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if f:
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, cb: Callable, size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func() -> void: Sfx.play("ui_hover", -20.0))
	b.pressed.connect(func() -> void:
		Sfx.play("ui_ok", -12.0)
		cb.call())
	return b


# ---- loading -------------------------------------------------------------------------------------------------------

func _build_loading() -> void:
	loading = _full(Control.new())
	ui.add_child(loading)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	loading.add_child(_full(bg))
	if _logo_tex:
		var lg := TextureRect.new()
		lg.texture = _logo_tex
		lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lg.set_anchors_preset(Control.PRESET_CENTER)
		lg.size = Vector2(1020, 236)
		lg.position = Vector2(-510, -190)
		lg.modulate = Color(1, 1, 1, 0.92)
		loading.add_child(lg)
	var track := ColorRect.new()
	track.color = Color(0.72, 0.56, 0.32, 0.18)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.set_anchors_preset(Control.PRESET_CENTER)
	track.position = Vector2(-300, 110)
	track.size = Vector2(600, 2)
	loading.add_child(track)
	_load_fill = ColorRect.new()
	_load_fill.color = GOLD
	_load_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_fill.size = Vector2(0, 2)
	track.add_child(_load_fill)
	_load_label = _label("", 18, DIM, font_body())
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_label.set_anchors_preset(Control.PRESET_CENTER)
	_load_label.position = Vector2(-400, 126)
	_load_label.size = Vector2(800, 30)
	loading.add_child(_load_label)
	var lore := _label("The old wood remembers every oath sworn beneath it.", 17, Color(0.5, 0.45, 0.37), font_body())
	lore.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lore.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lore.position = Vector2(-500, -90)
	lore.size = Vector2(1000, 30)
	loading.add_child(lore)


func show_loading() -> void:
	loading.visible = true
	title.visible = false
	play.visible = false


func loading_progress(p: float, label: String) -> void:
	_load_fill.size.x = 600.0 * clampf(p, 0.0, 1.0)
	if label != "":
		_load_label.text = label


# ---- title ---------------------------------------------------------------------------------------------------------

const SHIMMER := """
shader_type canvas_item;
uniform float t = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float x = UV.x - UV.y * 0.22;
	float p = fract(t * 0.11) * 2.2 - 0.6;
	float band = smoothstep(0.07, 0.0, abs(x - p));
	c.rgb += vec3(1.0, 0.92, 0.75) * band * 0.55 * c.a;
	COLOR = c;
}
"""

const VIGNETTE := """
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float low = 0.0;
uniform float dark = 0.32;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.8)) * 1.5;
	float v = smoothstep(0.42, 1.08, d);
	float r = clamp(hurt + low, 0.0, 1.0);
	vec3 c = mix(vec3(0.0), vec3(0.5, 0.02, 0.0), r);
	COLOR = vec4(c, clamp(v * (dark + r * 0.9), 0.0, 1.0));
}
"""


func _build_title() -> void:
	title = _full(Control.new())
	title.visible = false
	ui.add_child(title)
	# shade the lower third so the menu reads over the meadow
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.72))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.25)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.add_child(_full(shade))
	var top := TextureRect.new()
	var g2 := Gradient.new()
	g2.set_color(0, Color(0, 0, 0, 0.55))
	g2.set_color(1, Color(0, 0, 0, 0))
	var gt2 := GradientTexture2D.new()
	gt2.gradient = g2
	gt2.fill_from = Vector2(0, 0)
	gt2.fill_to = Vector2(0, 0.4)
	top.texture = gt2
	top.stretch_mode = TextureRect.STRETCH_SCALE
	top.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.add_child(_full(top))
	if _logo_tex:
		_title_logo = TextureRect.new()
		_title_logo.texture = _logo_tex
		_title_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_title_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_title_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title_logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_title_logo.size = Vector2(1240, 287)
		_title_logo.position = Vector2(-620, 70)
		_title_logo.pivot_offset = _title_logo.size * 0.5
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SHIMMER
		sm.shader = sh
		_title_logo.material = sm
		title.add_child(_title_logo)
	else:
		var l := _label("AGILANCER", 140, GOLD, spaced(font_title(), 18))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_CENTER_TOP)
		l.position = Vector2(-700, 110)
		l.size = Vector2(1400, 180)
		title.add_child(l)
	var sub := _label("HOLD  THE  LINE   ·   BREAK  THE  HORDE", 20, Color(0.86, 0.78, 0.6), spaced(font_title(), 3))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.position = Vector2(-500, 304)
	sub.size = Vector2(1000, 30)
	sub.add_theme_constant_override("outline_size", 8)
	sub.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.85))
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	sub.add_theme_constant_override("shadow_offset_y", 3)
	title.add_child(sub)
	var side := TextureRect.new()
	var g3 := Gradient.new()
	g3.set_color(0, Color(0, 0, 0, 0.5))
	g3.set_color(1, Color(0, 0, 0, 0))
	var gt3 := GradientTexture2D.new()
	gt3.gradient = g3
	gt3.fill_from = Vector2(0, 0)
	gt3.fill_to = Vector2(0.45, 0)
	side.texture = gt3
	side.stretch_mode = TextureRect.STRETCH_SCALE
	side.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.add_child(_full(side))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	col.position = Vector2(170, -430)
	col.size = Vector2(520, 300)
	col.add_theme_constant_override("separation", 14)
	title.add_child(col)
	_begin_btn = _button("Begin", func() -> void: _on_begin(), 34)
	_begin_btn.custom_minimum_size = Vector2(520, 66)
	col.add_child(_begin_btn)
	var arm_l := _label("ARMOUR", 15, DIM, spaced(font_title(), 4))
	arm_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(arm_l)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	for i in 4:
		var n := i + 1
		var b := _button(["I", "II", "III", "IV"][i], func() -> void: _pick_armor(n), 22)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(118, 46)
		row.add_child(b)
		_armor_btns.append(b)
	_armor_name = _label("", 19, GOLD, font_body())
	_armor_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_armor_name)
	var q := _button("Quit", func() -> void: get_tree().quit(), 20)
	q.custom_minimum_size = Vector2(520, 44)
	col.add_child(q)
	var help := _label(TITLE_KEYS, 16, Color(0.72, 0.66, 0.55), font_body())
	_title_help = help
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	help.position = Vector2(-800, -56)
	help.size = Vector2(1600, 30)
	title.add_child(help)
	_pick_armor(1, false)


func _pick_armor(n: int, sound := true) -> void:
	for i in _armor_btns.size():
		_armor_btns[i].set_pressed_no_signal(i == n - 1)
	_armor_name.text = ARMOR_NAMES[n - 1]
	if Game.inst:
		Game.inst.armor_choice = n
		# the hero on the title wears it at once
		if Game.inst.player and Game.inst.armor != n and Game.inst.mode == Game.Mode.TITLE:
			Game.inst.armor = n
			Game.inst.player.set_armor(n)
	if sound:
		Sfx.play("equip", -10.0)


func show_title() -> void:
	title.visible = true
	title.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(loading, "modulate:a", 0.0, 1.6)
	tw.tween_callback(func() -> void: loading.visible = false)
	tw.tween_property(title, "modulate:a", 1.0, 1.8)
	if _title_logo:
		_title_logo.scale = Vector2.ONE * 1.06
		var t2 := create_tween()
		t2.tween_interval(1.0)
		t2.tween_property(_title_logo, "scale", Vector2.ONE, 3.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _on_begin() -> void:
	_begin_btn.disabled = true
	var tw := create_tween()
	tw.tween_property(title, "modulate:a", 0.0, 0.9)
	tw.tween_callback(func() -> void: title.visible = false)
	Game.inst.begin(Game.inst.armor_choice)


# ---- the fighting HUD ---------------------------------------------------------------------------------------------

func _build_play() -> void:
	play = _full(Control.new())
	play.visible = false
	ui.add_child(play)
	var vig := ColorRect.new()
	_vig = ShaderMaterial.new()
	var vs := Shader.new()
	vs.code = VIGNETTE
	_vig.shader = vs
	vig.material = _vig
	play.add_child(_full(vig))
	_cross = Crosshair.new()
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.position = Vector2(-20, -20)
	_cross.size = Vector2(40, 40)
	play.add_child(_cross)
	# the bar: health and mana over the fifteen slots, bottom centre
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var groups := [3, 4, 5, 3]
	var width := 15 * SLOT + 11 * 6.0 + 3 * 20.0
	bar.size = Vector2(width, 120)
	bar.position = Vector2(-width * 0.5, -132)
	play.add_child(bar)
	_bar = bar
	_bar_w = width
	var plate := Panel.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = Vector2(-14, 26)
	plate.size = Vector2(width + 28, SLOT + 26)
	plate.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.018, 0.015, 0.62), Color(0.72, 0.56, 0.32, 0.35), 1, Vector2.ZERO))
	bar.add_child(plate)
	_plate = plate
	var half := (width - 16.0) * 0.5
	hp_bar = Bar.new()
	hp_bar.col = Color(0.78, 0.12, 0.08)
	hp_bar.col2 = Color(0.42, 0.04, 0.03)
	hp_bar.position = Vector2(0, 2)
	hp_bar.size = Vector2(half, 16)
	bar.add_child(hp_bar)
	mp_bar = Bar.new()
	mp_bar.col = Color(0.2, 0.45, 0.95)
	mp_bar.col2 = Color(0.06, 0.15, 0.45)
	mp_bar.position = Vector2(half + 16, 2)
	mp_bar.size = Vector2(half, 16)
	bar.add_child(mp_bar)
	var x := 0.0
	var i := 0
	for gsize in groups:
		for k in gsize:
			var s := SlotBox.new()
			s.i = i
			s.key = Game.SLOT_KEYS[i]
			s.position = Vector2(x, 39)
			s.size = Vector2(SLOT, SLOT)
			s.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_child(s)
			slots.append(s)
			x += SLOT + 6.0
			i += 1
		x += 14.0
	_buffs = BuffRow.new()
	_buffs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buffs.position = Vector2(0, -48)
	_buffs.size = Vector2(300, 34)
	bar.add_child(_buffs)
	_chain = ChainPrompt.new()
	_chain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chain.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_chain.size = Vector2(400, 58)
	_chain.position = Vector2(-200, -222)
	_chain.pivot_offset = _chain.size * 0.5
	play.add_child(_chain)
	# target
	_tgt_box = Control.new()
	_tgt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tgt_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tgt_box.size = Vector2(520, 80)
	_tgt_box.position = Vector2(-260, 28)
	play.add_child(_tgt_box)
	_tgt_name = _label("", 24, CREAM, spaced(font_title(), 2))
	_tgt_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tgt_name.size = Vector2(520, 30)
	_tgt_box.add_child(_tgt_name)
	_tgt_bar = Bar.new()
	_tgt_bar.col = Color(0.75, 0.16, 0.1)
	_tgt_bar.col2 = Color(0.35, 0.05, 0.03)
	_tgt_bar.position = Vector2(0, 34)
	_tgt_bar.size = Vector2(520, 16)
	_tgt_box.add_child(_tgt_bar)
	_tgt_state = _label("", 16, Color(1.0, 0.8, 0.45), font_body())
	_tgt_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tgt_state.position = Vector2(0, 52)
	_tgt_state.size = Vector2(520, 24)
	_tgt_box.add_child(_tgt_state)
	_tgt_box.modulate.a = 0.0
	_toast = _label("", 24, Color(1.0, 0.86, 0.6), font_title())
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.position = Vector2(-400, 120)
	_toast.size = Vector2(800, 36)
	_toast.modulate.a = 0.0
	play.add_child(_toast)
	_announce = _label("", 44, Color(0.95, 0.83, 0.54), spaced(font_title(), 4))
	_announce.add_theme_constant_override("outline_size", 10)
	_announce.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.01, 0.95))
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce.position = Vector2(-700, 190)
	_announce.size = Vector2(1400, 60)
	_announce.modulate.a = 0.0
	play.add_child(_announce)
	_kills = _label("", 20, CREAM, spaced(font_title(), 2))
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_kills.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_kills.position = Vector2(-430, 26)
	_kills.size = Vector2(400, 60)
	play.add_child(_kills)
	_hint = PanelContainer.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs := _sb(Color(0.03, 0.025, 0.02, 0.62), Color(0.78, 0.6, 0.32, 0.5), 1, Vector2(16, 5))
	hs.set_corner_radius_all(14)
	_hint.add_theme_stylebox_override("panel", hs)
	_hint.position = Vector2(26, 22)
	var hl := _label("K  Skill Book      Esc  Menu      Alt  Free the cursor      Space  Chain", 15, Color(0.92, 0.86, 0.74), font_body())
	_hint.add_child(hl)
	play.add_child(_hint)
	# status chips under the target's bar
	_chips = ChipRow.new()
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.position = Vector2(0, 54)
	_chips.size = Vector2(520, 24)
	_tgt_box.add_child(_chips)
	_tgt_state.visible = false
	_sta = StaBar.new()
	_sta.position = Vector2(0, 23)
	_sta.size = Vector2(half, 7)
	bar.add_child(_sta)
	_threat = ThreatRing.new()
	play.add_child(_full(_threat))
	# a line of teaching, shown once each at the moment it matters
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ts := _sb(Color(0.03, 0.025, 0.02, 0.86), Color(1.0, 0.82, 0.45, 0.9), 2, Vector2(26, 12))
	ts.set_corner_radius_all(6)
	_tip.add_theme_stylebox_override("panel", ts)
	_tip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tip.offset_top = 150
	_tip_label = _label("", 24, Color(1.0, 0.93, 0.78), font_body())
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.add_child(_tip_label)
	_tip.modulate.a = 0.0
	play.add_child(_tip)
	_vitals = Control.new()
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play.add_child(_vitals)
	pad = TouchPad.new()
	pad.hud = self
	play.add_child(pad)


## Arranges the fighting HUD for fingers or for keys. On a touch screen the bar's slots become the round buttons
## under the right thumb (the bar itself shows only with the skill book, to drag skills onto), health and mana move
## to the top left out of the thumbs' way, and the key hints go.
func apply_touch(on: bool) -> void:
	if _bar == null:
		return
	var to: Control = _vitals if on else _bar
	for c in [hp_bar, mp_bar, _buffs, _sta]:
		if c.get_parent() != to:
			c.reparent(to, false)
	if on:
		var m: Array[float] = pad.safe()
		var x: float = 36.0 + m[0]
		var y: float = 30.0 + m[1]
		# as wide as the room left of the target's bar (top centre) allows
		var w := clampf(ui.size.x * 0.5 - 260.0 - x - 30.0, 260.0, 440.0)
		hp_bar.position = Vector2(x, y)
		hp_bar.size = Vector2(w, 20)
		mp_bar.position = Vector2(x, y + 32)
		mp_bar.size = Vector2(w, 16)
		_sta.position = Vector2(x, y + 56)
		_sta.size = Vector2(w, 8)
		_buffs.position = Vector2(x, y + 74)
		# an anchored label: its place is its offsets from the top right corner (clear of the buttons up the edge)
		_kills.offset_left = -540.0 - m[2]
		_kills.offset_right = -140.0 - m[2]
		_kills.offset_top = 26.0 + m[1]
		_kills.offset_bottom = 86.0 + m[1]
	else:
		var half := (_bar_w - 16.0) * 0.5
		hp_bar.position = Vector2(0, 2)
		hp_bar.size = Vector2(half, 16)
		mp_bar.position = Vector2(half + 16, 2)
		mp_bar.size = Vector2(half, 16)
		_sta.position = Vector2(0, 23)
		_sta.size = Vector2(half, 7)
		_buffs.position = Vector2(0, -48)
		_kills.offset_left = -430.0
		_kills.offset_right = -30.0
		_kills.offset_top = 26.0
		_kills.offset_bottom = 86.0
	_hint.visible = not on
	_chain.visible = not on
	if _help:
		_help.text = HELP_TOUCH if on else HELP_KEYS
	if _title_help:
		_title_help.text = TITLE_TOUCH if on else TITLE_KEYS
		_title_help.add_theme_font_size_override("font_size", 20 if on else 16)
	if _book_panel:
		_book_tip.text = BOOK_TOUCH if on else BOOK_KEYS
		_book_close.text = "Close" if on else "Close  ·  K"
		# a phone's screen is shorter than the book: it is drawn smaller there, above the bar it fills
		var room := ui.size.y - 46.0 - 150.0
		var k := clampf(room / 760.0, 0.6, 1.0) if on else 1.0
		_book_panel.pivot_offset = Vector2(640, 0)
		_book_panel.scale = Vector2(k, k)
	_bar_vis()


func _bar_vis() -> void:
	var show := not TouchPad.active or book_open
	_plate.visible = show
	for s in slots:
		s.visible = show


func show_play() -> void:
	loading.visible = false
	title.visible = false
	dead_scr.visible = false
	play.visible = true
	play.modulate.a = 0.0
	create_tween().tween_property(play, "modulate:a", 1.0, 1.2)
	_kills.text = ""
	_hint.modulate.a = 1.0
	var ht := _hint.create_tween()
	ht.tween_interval(10.0)
	ht.tween_property(_hint, "modulate:a", 0.0, 1.5)


func _process(delta: float) -> void:
	_update_mouse()
	if _rotate:
		_rotate.visible = ui.size.y > ui.size.x * 1.1
	if _title_logo and title.visible:
		(_title_logo.material as ShaderMaterial).set_shader_parameter("t", Time.get_ticks_msec() / 1000.0)
	if not play.visible or Game.inst == null or Game.inst.player == null:
		return
	var p := Game.inst.player
	hp_bar.set_value(p.hp, p.hp_max)
	mp_bar.set_value(p.mp, p.mp_max)
	_hurt = maxf(0.0, _hurt - delta * 1.6)
	var low := 0.0
	if p.hp < p.hp_max * 0.3 and not p.dead:
		low = (0.3 - p.hp / p.hp_max) * 1.6 * (0.7 + 0.3 * sin(Time.get_ticks_msec() / 1000.0 * 5.0))
	_vig.set_shader_parameter("hurt", _hurt)
	_vig.set_shader_parameter("low", low)
	# a chieftain or the war-chief on the field keeps his frame at the top whenever nothing else is being shown
	if target == null or not is_instance_valid(target) or target.dead or _target_t <= 0.0:
		var lead: Kobold = null
		for e in Game.inst.enemies:
			if is_instance_valid(e) and not e.dead and e.chief and (lead == null or e.boss):
				lead = e
		if lead != null:
			target = lead
			_target_t = 1.0
			_tgt_dead_t = 0.0
	# the target
	if target != null and is_instance_valid(target):
		_target_t -= delta
		_tgt_name.text = target.display_name
		_tgt_name.add_theme_color_override("font_color", GOLD if target.chief else CREAM)
		_tgt_bar.set_value(target.hp, target.hp_max)
		_chips.k = target
		var want := 1.0 if _target_t > 0.0 and not target.dead else 0.0
		if target.dead:
			_tgt_dead_t += delta
			# a beat to see it fall, then on to the nearest foe still standing, if the fight goes on
			if _tgt_dead_t > 0.7 and _target_t > 0.0:
				var nxt := _nearest_foe(p.global_position, 14.0)
				if nxt:
					set_target(nxt)
					_target_t = 4.0
		else:
			_tgt_dead_t = 0.0
		_tgt_box.modulate.a = move_toward(_tgt_box.modulate.a, want, delta * (6.0 if want > 0 else 1.5))
	else:
		_tgt_box.modulate.a = move_toward(_tgt_box.modulate.a, 0.0, delta * 3.0)
	_kills.text = "Slain  %d\nWave  %d / %d" % [Game.inst.kills, maxi(1, Game.inst.wave), Game.WAVES]
	_tick_tips(delta)


func _nearest_foe(at: Vector3, r: float) -> Kobold:
	var best: Kobold = null
	var bd := r
	for e in Game.inst.enemies_in(at, r):
		var d := e.global_position.distance_to(at)
		if d < bd:
			bd = d
			best = e
	return best


func _state_text(k: Kobold) -> String:
	var bits: Array[String] = []
	var st: String = Kobold.S.keys()[k.state]
	match st:
		"STUN":
			bits.append("Stunned")
		"DOWN":
			bits.append("Knocked down")
		"AIRBORNE":
			bits.append("Airborne")
		"STAGGER":
			bits.append("Staggered")
		"PULLED":
			bits.append("Chained")
	if not k.burn.is_empty():
		bits.append("Burning")
	if k.taunted_until > k._t:
		bits.append("Taunted")
	return "  ·  ".join(bits)


func _update_mouse() -> void:
	if Game.inst == null:
		return
	var want := Input.MOUSE_MODE_VISIBLE
	if no_capture:
		return
	if TouchPad.active:
		# fingers: nothing to capture, and the menus want the pointer
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if Game.inst.mode == Game.Mode.PLAY and not book_open and not menu_open and not Input.is_action_pressed("free_mouse") \
			and DisplayServer.window_is_focused():
		want = Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != want:
		if want == Input.MOUSE_MODE_CAPTURED and OS.has_feature("web"):
			# a browser grants the pointer only on a click, and scolds a page that keeps asking: ask on a press, and
			# not more than once a second
			var now := Time.get_ticks_msec()
			if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or now < _cap_next:
				return
			_cap_next = now + 1000
		Input.mouse_mode = want


func set_target(k: Kobold) -> void:
	target = k
	_target_t = 7.0


func hurt(frac: float) -> void:
	_hurt = minf(1.0, _hurt + frac * 4.0 + 0.15)


func toast(text: String, hold := 1.1) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	var tw := _toast.create_tween()
	tw.tween_interval(hold)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


func announce(text: String) -> void:
	_announce.text = text
	_announce.modulate.a = 0.0
	_announce.scale = Vector2.ONE
	if _announce_tw and _announce_tw.is_valid():
		_announce_tw.kill()
	var tw := _announce.create_tween()
	_announce_tw = tw
	tw.tween_property(_announce, "modulate:a", 1.0, 0.4)
	tw.tween_interval(2.2)
	tw.tween_property(_announce, "modulate:a", 0.0, 0.9)
	Sfx.play("wave", -8.0)


func announce_wave(n: int) -> void:
	if n >= Game.WAVES:
		announce("The War-Chief comes!")
	elif Game.WAVE_CHIEF[n - 1] > 0:
		announce("A Kobold Chieftain comes  ·  Wave %d" % n)
	else:
		announce("The kobolds come  ·  Wave %d" % n)


## One wording for keys, one for thumbs.
func words(keys: String, touch: String) -> String:
	return touch if TouchPad.active else keys


## Shows a line of teaching once (per launch), at the moment it is called for; several wait their turn.
func tip(id: String, text: String) -> void:
	if _tips_seen.has(id) or no_tips:
		return
	_tips_seen[id] = true
	_tip_queue.append(text)


static var no_tips := false


func _tick_tips(delta: float) -> void:
	if _tip_t > 0.0:
		_tip_t -= delta
		if _tip_t <= 0.0:
			create_tween().tween_property(_tip, "modulate:a", 0.0, 0.5)
		return
	if _tip_queue.is_empty() or _tip.modulate.a > 0.01 or rewards_open or Game.inst.mode != Game.Mode.PLAY:
		return
	_tip_label.text = _tip_queue.pop_front()
	_tip.reset_size()
	_tip_t = 5.0
	_tip.modulate.a = 0.0
	create_tween().tween_property(_tip, "modulate:a", 1.0, 0.25)
	Sfx.play("ui_hover", -8.0, 0.9)


func on_kill(_k: int) -> void:
	var tw := _kills.create_tween()
	_kills.add_theme_color_override("font_color", GOLD)
	tw.tween_interval(0.25)
	tw.tween_callback(func() -> void: _kills.add_theme_color_override("font_color", CREAM))


func flash_slot(id: String, ok: bool) -> void:
	if ok and Game.inst.player:
		var rem := Game.inst.player.skills.ready_in(id)
		if rem > 0.0:
			_cd_total[id] = rem
	for s in slots:
		if Game.inst.player and Game.inst.player.skills.bar[s.i] == id:
			s.flash = 1.0
			s.flash_ok = ok


func cd_total(id: String) -> float:
	return _cd_total.get(id, maxf(0.1, float(Skills.DEFS[id].cd)))


func offer_chain(id: String) -> void:
	_chain.pop()
	Sfx.play("ui_hover", -10.0, 1.3)


# ---- input: book, menu ---------------------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if Game.inst == null or Game.inst.mode != Game.Mode.PLAY:
		return
	if rewards_open:
		return
	if e.is_action_pressed("book") and not menu_open:
		set_book(not book_open)
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("menu"):
		if book_open:
			set_book(false)
		else:
			set_menu(not menu_open)
		get_viewport().set_input_as_handled()


func _pause(on: bool) -> void:
	get_tree().paused = on
	if on:
		Engine.time_scale = 1.0


## A line in gold at the head of the book for as long as it stays open (a skill won with nowhere to put it).
func book_note(text: String) -> void:
	_book_tip.text = text
	_book_tip.add_theme_color_override("font_color", GOLD)


func set_book(open: bool) -> void:
	book_open = open
	book.visible = open
	if not open:
		_book_tip.text = BOOK_TOUCH if TouchPad.active else BOOK_KEYS
		_book_tip.add_theme_color_override("font_color", DIM)
	for s in slots:
		s.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	_pause(open)
	_bar_vis()
	Sfx.play("ui_open" if open else "ui_close", -10.0)
	if open:
		_select(_sel if _sel != "" else "combo")
		_refresh_points()


var _perf: Label

func set_menu(open: bool) -> void:
	menu_open = open
	menu.visible = open
	if open and _perf:
		_perf.text = "%d frames a second" % roundi(Game.fps_now if Game.fps_now > 0.0 else Engine.get_frames_per_second())
		if Game.lite:
			_perf.text += "  ·  picture at %d%%" % roundi(Game.scale_now * 100.0)
	_pause(open)
	Sfx.play("ui_open" if open else "ui_close", -10.0)


# ---- the skill book -----------------------------------------------------------------------------------------------

func _build_book() -> void:
	book = _full(Control.new())
	book.visible = false
	ui.add_child(book)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.offset_bottom = -160
	book.add_child(dim)
	var panel := BookPanel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.position = Vector2(-640, 46)
	panel.size = Vector2(1280, 760)
	book.add_child(panel)
	_book_panel = panel
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 30)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hb)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 8)
	hb.add_child(left)
	left.add_child(_label("SKILL  BOOK", 34, GOLD, spaced(font_title(), 4)))
	_book_tip = _label(BOOK_KEYS, 17, DIM, font_body())
	left.add_child(_book_tip)
	var sep := HSeparator.new()
	left.add_child(sep)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	left.add_child(grid)
	for id in Skills.ORDER:
		var t := BookTile.new()
		t.id = id
		t.custom_minimum_size = Vector2(108, 112)
		grid.add_child(t)
		_tiles.append(t)
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.custom_minimum_size = Vector2(470, 0)
	right.add_theme_constant_override("separation", 8)
	hb.add_child(right)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 16)
	right.add_child(head)
	_det_icon = IconView.new()
	_det_icon.custom_minimum_size = Vector2(88, 88)
	head.add_child(_det_icon)
	var hv := VBoxContainer.new()
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(hv)
	_det_name = _label("", 30, GOLD, font_title())
	hv.add_child(_det_name)
	_det_meta = _label("", 17, DIM, font_body())
	hv.add_child(_det_meta)
	var close := _button("Close  ·  K", func() -> void: set_book(false), 17)
	_book_close = close
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(close)
	_det_desc = _label("", 19, CREAM, font_body())
	_det_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_det_desc.custom_minimum_size = Vector2(470, 0)
	right.add_child(_det_desc)
	_det_chain = _label("", 17, Color(1.0, 0.8, 0.45), font_body())
	_det_chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_det_chain.custom_minimum_size = Vector2(470, 0)
	right.add_child(_det_chain)
	right.add_child(HSeparator.new())
	var gh := HBoxContainer.new()
	gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(gh)
	gh.add_child(_label("GLYPHS", 20, GOLD, spaced(font_title(), 3)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gh.add_child(sp)
	_det_points = _label("", 17, CREAM, font_body())
	gh.add_child(_det_points)
	_det_glyphs = VBoxContainer.new()
	_det_glyphs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_det_glyphs.add_theme_constant_override("separation", 10)
	right.add_child(_det_glyphs)


func _select(id: String) -> void:
	_sel = id
	var d: Dictionary = Skills.DEFS[id]
	_det_icon.id = id
	_det_icon.queue_redraw()
	_det_name.text = d.name
	var meta: Array[String] = [d.tags]
	if d.get("hold", false):
		meta.append("Hold")
	if d.cd > 0:
		meta.append("%d s cooldown" % int(d.cd))
	if d.mp > 0:
		meta.append("%d mana" % int(d.mp))
	_det_meta.text = "  ·  ".join(meta)
	_det_desc.text = d.desc
	if not Game.inst.player.skills.unlocked.has(id):
		_det_meta.text = "Not yet won  ·  " + _det_meta.text
	var into: String = Skills.CHAINS.get(id, "")
	var from: Array[String] = []
	for k in Skills.CHAINS:
		if Skills.CHAINS[k] == id:
			from.append(Skills.DEFS[k].name)
	var ch := ""
	if into != "":
		ch = ("Chain after it:  " if TouchPad.active else "Space after it:  ") + Skills.DEFS[into].name + "  (half mana)"
	if not from.is_empty():
		ch += ("\n" if ch != "" else "") + "Chained from:  " + ", ".join(from)
	_det_chain.text = ch
	for c in _det_glyphs.get_children():
		c.queue_free()
	var sk := Game.inst.player.skills
	for gl in d.glyphs:
		var gid: String = gl[0]
		var row := VBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 2)
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = "◆  %s   ·   %d pt%s" % [gl[1], gl[3], "" if gl[3] == 1 else "s"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 19)
		b.set_pressed_no_signal(sk.g(gid))
		b.toggled.connect(func(on: bool) -> void: _toggle_glyph(gid, int(gl[3]), on, b))
		row.add_child(b)
		var dl := _label(gl[2], 16, DIM, font_body())
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(470, 0)
		row.add_child(dl)
		_det_glyphs.add_child(row)
	for t in _tiles:
		t.queue_redraw()


func _spent() -> int:
	var sk := Game.inst.player.skills
	var n := 0
	for id in Skills.DEFS:
		for gl in Skills.DEFS[id].glyphs:
			if sk.g(gl[0]):
				n += int(gl[3])
	return n


func _refresh_points() -> void:
	var sk := Game.inst.player.skills
	_det_points.text = "Points  %d / %d" % [sk.glyph_points - _spent(), sk.glyph_points]


func _toggle_glyph(gid: String, cost: int, on: bool, b: Button) -> void:
	var sk := Game.inst.player.skills
	if on:
		var free := sk.glyph_points - _spent()
		var other := ""
		if gid == "leash_hook" and sk.g("leash_net"):
			other = "leash_net"
		elif gid == "leash_net" and sk.g("leash_hook"):
			other = "leash_hook"
		if other != "":
			for gl in Skills.DEFS.leash.glyphs:
				if gl[0] == other:
					free += int(gl[3])
		if cost > free:
			b.set_pressed_no_signal(false)
			toast("Not enough glyph points")
			Sfx.play("ui_no", -8.0)
			return
		if other != "":
			sk.glyphs.erase(other)
		sk.glyphs[gid] = true
		Sfx.play("magic", -14.0, 1.4)
	else:
		sk.glyphs.erase(gid)
	_select(_sel)
	_refresh_points()


# ---- menu and death --------------------------------------------------------------------------------------------------

func _build_menu() -> void:
	menu = _full(Control.new())
	menu.visible = false
	ui.add_child(menu)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	menu.add_child(dim)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.position = Vector2(-300, -300)
	pc.size = Vector2(600, 600)
	menu.add_child(pc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(col)
	var h := _label("PAUSED", 34, GOLD, spaced(font_title(), 6))
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(h)
	col.add_child(HSeparator.new())
	for it in [["Resume", func() -> void: set_menu(false)],
			["Skill Book", func() -> void:
				set_menu(false)
				set_book(true)],
			["Begin the Fight Anew", func() -> void:
				set_menu(false)
				Game.inst.respawn()],
			["Quit", func() -> void: get_tree().quit()]]:
		var b := _button(it[0], it[1], 22)
		b.custom_minimum_size = Vector2(0, 50)
		col.add_child(b)
	col.add_child(HSeparator.new())
	var c := _label(HELP_TOUCH if TouchPad.active else HELP_KEYS, 16, DIM, font_body())
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(c)
	_help = c
	# how the game is running: something to go by (and to report) on a phone
	_perf = _label("", 14, DIM, font_body())
	_perf.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_perf)


func _build_dead() -> void:
	dead_scr = _full(Control.new())
	dead_scr.visible = false
	ui.add_child(dead_scr)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.0, 0.0, 0.62)
	bg.name = "Bg"
	dead_scr.add_child(_full(bg))
	_end_title = _label("YOU  HAVE  FALLEN", 76, Color(0.85, 0.22, 0.14), spaced(font_title(), 8))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.set_anchors_preset(Control.PRESET_CENTER)
	_end_title.position = Vector2(-800, -250)
	_end_title.size = Vector2(1600, 100)
	dead_scr.add_child(_end_title)
	_dead_sub = _label("", 24, CREAM, font_body())
	_dead_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dead_sub.set_anchors_preset(Control.PRESET_CENTER)
	_dead_sub.position = Vector2(-500, -140)
	_dead_sub.size = Vector2(1000, 34)
	dead_scr.add_child(_dead_sub)
	_end_stats = _label("", 22, CREAM, font_body())
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats.set_anchors_preset(Control.PRESET_CENTER)
	_end_stats.position = Vector2(-500, -86)
	_end_stats.size = Vector2(1000, 150)
	dead_scr.add_child(_end_stats)
	_end_btn = _button("Rise Again", func() -> void: Game.inst.respawn(), 28)
	_end_btn.set_anchors_preset(Control.PRESET_CENTER)
	_end_btn.position = Vector2(-170, 110)
	_end_btn.size = Vector2(340, 64)
	dead_scr.add_child(_end_btn)


static func clock(sec: float) -> String:
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]


## The end of a run, won or lost: what he did, and the best this machine has seen.
func show_end(won: bool) -> void:
	var g := Game.inst
	dead_scr.visible = true
	dead_scr.modulate.a = 0.0
	(dead_scr.get_node("Bg") as ColorRect).color = Color(0.05, 0.035, 0.0, 0.66) if won else Color(0.08, 0.0, 0.0, 0.62)
	play.visible = false
	_end_title.text = "THE  LINE  HELD" if won else "YOU  HAVE  FALLEN"
	_end_title.add_theme_color_override("font_color", GOLD if won else Color(0.85, 0.22, 0.14))
	_end_btn.text = "Fight Again" if won else "Rise Again"
	if won:
		_dead_sub.text = "All %d waves broken in %s." % [Game.WAVES, clock(g.run_t)]
	else:
		_dead_sub.text = "Fallen on wave %d of %d, after %s." % [maxi(1, g.wave), Game.WAVES, clock(g.run_t)]
	var st: Dictionary = g.stats
	var lines: Array[String] = []
	lines.append("Kobolds slain  %d      Perfect blocks  %d      Blows blocked  %d" % [g.kills, int(st.get("perfect", 0)), int(st.get("blocks", 0))])
	lines.append("Chains taken  %d      Longest chain  %d      Damage taken  %d" % [int(st.get("chains", 0)), int(st.get("chain", 0)), int(st.get("taken", 0))])
	var rec: Dictionary = g.record
	var best := "Best:  wave %d reached,  %d slain" % [int(rec.get("wave", 0)), int(rec.get("kills", 0))]
	if float(rec.get("time", 0.0)) > 0.0:
		best += ",  fastest victory %s" % clock(float(rec.time))
	lines.append("")
	lines.append(best)
	_end_stats.text = "\n".join(lines)
	create_tween().tween_property(dead_scr, "modulate:a", 1.0, 1.5)


# ---- the spoils of a wave -----------------------------------------------------------------------------------------------

func _build_rewards() -> void:
	rewards = _full(Control.new())
	rewards.visible = false
	ui.add_child(rewards)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	rewards.add_child(dim)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rw_title = _label("", 40, GOLD, spaced(font_title(), 5))
	_rw_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rw_title.set_anchors_preset(Control.PRESET_CENTER)
	_rw_title.position = Vector2(-700, -330)
	_rw_title.size = Vector2(1400, 56)
	rewards.add_child(_rw_title)
	var sub := _label("", 22, CREAM, font_body())
	sub.name = "Sub"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.position = Vector2(-700, -270)
	sub.size = Vector2(1400, 32)
	rewards.add_child(sub)
	for k in 3:
		var c := RewardCard.new()
		c.set_anchors_preset(Control.PRESET_CENTER)
		c.size = Vector2(360, 380)
		c.position = Vector2(-570 + k * 390, -210)
		c.picked.connect(_on_reward_pick.bind(c))
		rewards.add_child(c)
		_rw_cards.append(c)
	_rw_go = _button("Take it", _on_reward_go, 26)
	_rw_go.set_anchors_preset(Control.PRESET_CENTER)
	_rw_go.position = Vector2(-170, 200)
	_rw_go.size = Vector2(340, 62)
	rewards.add_child(_rw_go)


func show_rewards(offer: Array, need: int, wave: int) -> void:
	_rw_need = need
	_rw_picked.clear()
	_rw_title.text = "WAVE  %d  CLEARED" % wave
	(rewards.get_node("Sub") as Label).text = "Choose %s to learn.  You also gain %d glyph points." % ["two skills" if need >= 2 else "a skill", Game.GLYPHS_PER_WAVE]
	for k in 3:
		var c: RewardCard = _rw_cards[k]
		c.visible = k < offer.size()
		c.id = offer[k] if k < offer.size() else ""
		c.on = false
		c.queue_redraw()
	_rw_go.disabled = true
	_tip_t = 0.0
	_tip.modulate.a = 0.0
	if _announce_tw and _announce_tw.is_valid():
		_announce_tw.kill()
	_announce.modulate.a = 0.0
	rewards.visible = true
	rewards_open = true
	rewards.modulate.a = 0.0
	create_tween().tween_property(rewards, "modulate:a", 1.0, 0.3)
	_pause(true)
	Sfx.play("ui_open", -8.0)


func _on_reward_pick(c: RewardCard) -> void:
	if c.on:
		c.on = false
		_rw_picked.erase(c.id)
	elif _rw_picked.size() < _rw_need:
		c.on = true
		_rw_picked.append(c.id)
	else:
		Sfx.play("ui_no", -10.0)
		return
	Sfx.play("ui_hover", -8.0, 1.2)
	c.queue_redraw()
	_rw_go.disabled = _rw_picked.size() < _rw_need


func _on_reward_go() -> void:
	if _rw_picked.size() < _rw_need:
		return
	rewards.visible = false
	rewards_open = false
	_pause(false)
	Sfx.play("equip", -6.0)
	Game.inst.rewards_done(_rw_picked.duplicate())


# ---- widgets ---------------------------------------------------------------------------------------------------------

## A bar with a lagging pale segment that shows the last blow, and its numbers on it.
class Bar extends Control:
	var frac := 1.0
	var lag := 1.0
	var hold := 0.0
	var col := Color.RED
	var col2 := Color.DARK_RED
	var text := ""
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_value(v: float, m: float) -> void:
		var f := clampf(v / maxf(1.0, m), 0.0, 1.0)
		if f < frac - 0.0001:
			hold = 0.45
		frac = f
		if lag < frac:
			lag = frac
		text = "%d / %d" % [int(ceil(v)), int(m)]
	# Every widget here draws itself again only when what it shows has changed: it gathers that into one number
	# (_sig) each frame and redraws when the number differs. Drawing them all every frame, as they once did, was
	# half the cost of a whole frame, and worse in a browser.
	var _sig := 0
	func _sheen() -> float:
		# where the sheen stands along the bar (-1: off it); the phone tier has none
		if Game.lite:
			return -1.0
		var cx := (fmod(Time.get_ticks_msec() / 1000.0 * 0.35, 1.6) - 0.3) * size.x
		return cx if cx > 0.0 and cx < size.x * frac else -1.0
	func _process(delta: float) -> void:
		if hold > 0.0:
			hold -= delta
		else:
			lag = move_toward(lag, frac, delta * 0.8)
		var h := hash([roundi(size.x * frac * 2.0), roundi(size.x * lag * 2.0), text, int(_sheen() / 3.0), col])
		if h != _sig:
			_sig = h
			queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var gold := Color(0.78, 0.6, 0.32, 0.95)
		draw_rect(r.grow(4), Color(0, 0, 0, 0.55))
		draw_rect(r.grow(3), Color(0.09, 0.07, 0.045, 0.95))
		draw_rect(r.grow(2.5), gold, false, 1.0)
		draw_rect(r, Color(0.04, 0.035, 0.03, 0.95))
		draw_rect(Rect2(0, 0, size.x * lag, size.y), Color(1.0, 0.9, 0.7, 0.5))
		var w := size.x * frac
		if w > 0.5:
			# a three-band fall from the light colour to the deep one, a gloss line on top
			draw_rect(Rect2(0, 0, w, size.y), col2)
			draw_rect(Rect2(0, 0, w, size.y * 0.62), col.lerp(col2, 0.35))
			draw_rect(Rect2(0, 0, w, size.y * 0.38), col)
			draw_rect(Rect2(0, 1, w, 1.5), Color(1, 1, 1, 0.28))
			# a slow sheen running along the full part
			var cx := _sheen()
			if cx > 0.0 and cx < w:
				for k in 6:
					var o := float(k - 3) * 6.0
					var x0 := clampf(cx + o, 0.0, w)
					draw_rect(Rect2(x0, 0, minf(6.0, w - x0), size.y), Color(1, 1, 1, 0.05 * (3.0 - absf(float(k) - 2.5))))
			draw_rect(Rect2(w - 1.5, 0, 1.5, size.y), Color(1, 1, 1, 0.35))
		for k in range(1, 10):
			var x := size.x * k / 10.0
			draw_line(Vector2(x, size.y * 0.55), Vector2(x, size.y), Color(0, 0, 0, 0.35), 1.0)
		# studs at the ends
		for e in [Vector2(-3.0, size.y * 0.5), Vector2(size.x + 3.0, size.y * 0.5)]:
			var d := 5.5
			var pts := PackedVector2Array([e + Vector2(0, -d), e + Vector2(d, 0), e + Vector2(0, d), e + Vector2(-d, 0)])
			draw_colored_polygon(pts, Color(0.1, 0.075, 0.04))
			pts.append(pts[0])
			draw_polyline(pts, gold, 1.2, true)
			draw_circle(e, 1.6, Color(1.0, 0.86, 0.55), true, -1.0, true)
		var f := Hud.font_numbers()
		var fs := 14
		var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at := Vector2((size.x - ts.x) * 0.5, (size.y + f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
		draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.96, 0.88))


## Shows a skill's icon.
class IconView extends Control:
	var id := ""
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if id == "":
			return
		var d: Dictionary = Skills.DEFS[id]
		var r := Rect2(Vector2.ZERO, size)
		Hud.draw_icon(self, d.icon, r, d.col)
		draw_rect(r, Color(0.85, 0.68, 0.4, 0.9), false, 1.5)


## One of the fifteen slots.
class SlotBox extends Control:
	var i := 0
	var key := ""
	var flash := 0.0
	var flash_ok := true
	func _init() -> void:
		clip_contents = true
	func _id() -> String:
		if Game.inst == null or Game.inst.player == null:
			return ""
		return Game.inst.player.skills.bar[i]
	var _sig := 0
	func _process(delta: float) -> void:
		flash = maxf(0.0, flash - delta * 3.0)
		if not is_visible_in_tree():
			return
		var id := _id()
		var a: Array = [id, int(flash * 24.0), flash_ok, TouchPad.active]
		var sk: Skills = Game.inst.player.skills if Game.inst and Game.inst.player else null
		if id != "" and sk:
			var rem := sk.ready_in(id)
			if rem > 0.0:
				a.append(int(120.0 * rem / Hud.inst.cd_total(id)))
				a.append(ceili(rem * 10.0))
			a.append(sk.player.mp < float(Skills.DEFS[id].mp))
			a.append(sk.usable(id))
			if sk.chain_id == id and sk.now() < sk.chain_until:
				a.append(Time.get_ticks_msec() / 40)
		var h := hash(a)
		if h != _sig:
			_sig = h
			queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.02, 0.018, 0.015, 0.9))
		var id := _id()
		var sk: Skills = Game.inst.player.skills if Game.inst and Game.inst.player else null
		var t := Time.get_ticks_msec() / 1000.0
		if id != "" and sk:
			var d: Dictionary = Skills.DEFS[id]
			var rem := sk.ready_in(id)
			var short := sk.player.mp < float(d.mp)
			var waiting := id == "shield_counter" and not sk.usable(id) and rem <= 0.0
			Hud.draw_icon(self, d.icon, r.grow(-2), d.col, 0.55 if (rem > 0.0 or waiting) else 1.0)
			if rem > 0.0:
				var frac := clampf(rem / Hud.inst.cd_total(id), 0.0, 1.0)
				var c := r.get_center()
				var rad := r.size.length() * 0.6
				var pts := PackedVector2Array([c])
				var n := maxi(3, int(40 * frac))
				for k in n + 1:
					var a := -PI / 2 + TAU * (1.0 - frac) + TAU * frac * k / n
					pts.append(c + Vector2(cos(a), sin(a)) * rad)
				draw_colored_polygon(pts, Color(0, 0, 0, 0.62))
				Hud.text_c(self, r, str(int(ceil(rem))) if rem >= 1.0 else "%.1f" % rem, 22, Color(1, 0.96, 0.85))
			elif short:
				draw_rect(r, Color(0.1, 0.2, 0.6, 0.45))
			if sk.chain_id == id and sk.now() < sk.chain_until:
				var pulse := 0.55 + 0.45 * sin(t * 12.0)
				draw_rect(r.grow(-1.5), Color(1.0, 0.85, 0.4, pulse), false, 3.0)
			if d.get("hold", false):
				draw_string(Hud.font_body(), Vector2(0, 14), "hold", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4, 12, Color(0.9, 0.85, 0.7, 0.8))
		draw_rect(r, Color(0.72, 0.56, 0.32, 0.7), false, 1.0)
		if flash > 0.0:
			var fc := Color(1.0, 0.9, 0.6, flash * 0.6) if flash_ok else Color(1.0, 0.2, 0.1, flash * 0.5)
			draw_rect(r, fc)
		if TouchPad.active:
			return
		# the key, on a small dark badge with a gold edge in the bottom-left corner
		var f := Hud.font_title()
		var fs := 13
		var tw := f.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var br := Rect2(1, size.y - 17, maxf(16.0, tw + 7.0), 16)
		draw_rect(br, Color(0.03, 0.025, 0.02, 0.88))
		draw_rect(br, Color(0.8, 0.62, 0.34, 0.85), false, 1.0)
		draw_string(f, Vector2(br.position.x + (br.size.x - tw) * 0.5, br.end.y - 3.5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.93, 0.78))
	func _get_drag_data(_at: Vector2) -> Variant:
		var id := _id()
		if not Hud.inst.book_open or id == "":
			return null
		set_drag_preview(Hud.drag_preview(id))
		return {"skill": id, "from": i}
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return Hud.inst.book_open and data is Dictionary and data.has("skill")
	func _drop_data(_at: Vector2, data: Variant) -> void:
		var bar: Array = Game.inst.player.skills.bar
		var id: String = data.skill
		var from: int = data.from
		if from >= 0:
			var tmp: String = bar[i]
			bar[i] = id
			bar[from] = tmp
		else:
			for j in bar.size():
				if bar[j] == id:
					bar[j] = ""
			bar[i] = id
		flash = 1.0
		flash_ok = true
		Sfx.play("equip", -10.0)
		Hud.inst._select(id)
	func _gui_input(e: InputEvent) -> void:
		if not Hud.inst.book_open:
			return
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_RIGHT:
				Game.inst.player.skills.bar[i] = ""
				Sfx.play("ui_close", -12.0)
			elif e.button_index == MOUSE_BUTTON_LEFT and _id() != "":
				Hud.inst._select(_id())


static func drag_preview(id: String) -> Control:
	var wrap := Control.new()
	var v := IconView.new()
	v.id = id
	v.position = Vector2(-28, -28)
	v.size = Vector2(56, 56)
	v.modulate = Color(1, 1, 1, 0.85)
	wrap.add_child(v)
	return wrap


## A skill in the book.
class BookTile extends Control:
	var id := ""
	var hover := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void:
			hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hover = false
			queue_redraw())
	func _draw() -> void:
		var d: Dictionary = Skills.DEFS[id]
		var sel := Hud.inst._sel == id
		var has := Game.inst.player.skills.unlocked.has(id)
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.12, 0.09, 0.05, 0.8) if sel else (Color(0.08, 0.065, 0.045, 0.7) if hover else Color(0.04, 0.035, 0.03, 0.55)))
		var ir := Rect2((size.x - 60) * 0.5, 8, 60, 60)
		Hud.draw_icon(self, d.icon, ir, d.col, 1.0 if has else 0.3)
		if not has:
			# not yet won: dark, with a lock
			draw_rect(ir, Color(0, 0, 0, 0.45))
			var c := ir.get_center() + Vector2(0, 4)
			draw_rect(Rect2(c - Vector2(10, 6), Vector2(20, 15)), Color(0.8, 0.72, 0.55))
			draw_arc(c - Vector2(0, 6), 7.0, PI, TAU, 12, Color(0.8, 0.72, 0.55), 3.0, true)
		draw_rect(ir, Color(0.85, 0.68, 0.4, 0.8), false, 1.0)
		var on_bar := Game.inst.player.skills.bar.has(id)
		if on_bar:
			draw_circle(Vector2(ir.end.x - 2, ir.position.y + 2), 5, Color(1.0, 0.82, 0.4), true, -1.0, true)
		var f := Hud.font_body()
		var name_s: String = d.name
		var lines := name_s.split(" ")
		var l1 := name_s
		var l2 := ""
		if f.get_string_size(name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > size.x - 6 and lines.size() > 1:
			l1 = " ".join(lines.slice(0, lines.size() / 2))
			l2 = " ".join(lines.slice(lines.size() / 2))
		draw_string(f, Vector2(0, 86), l1, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Hud.GOLD if sel else Hud.CREAM)
		if l2 != "":
			draw_string(f, Vector2(0, 102), l2, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Hud.GOLD if sel else Hud.CREAM)
		draw_rect(r, Color(1.0, 0.82, 0.45, 0.9) if sel else Color(0.72, 0.56, 0.32, 0.3 if not hover else 0.7), false, 1.0)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			Hud.inst._select(id)
			Sfx.play("ui_hover", -14.0)
	func _get_drag_data(_at: Vector2) -> Variant:
		Hud.inst._select(id)
		if not Game.inst.player.skills.unlocked.has(id):
			return null
		set_drag_preview(Hud.drag_preview(id))
		return {"skill": id, "from": -1}


## The book's panel; dropping a bar skill back onto it takes it off the bar.
class BookPanel extends PanelContainer:
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("from") and int(data.from) >= 0
	func _drop_data(_at: Vector2, data: Variant) -> void:
		Game.inst.player.skills.bar[int(data.from)] = ""
		Sfx.play("ui_close", -12.0)


## SPACE and the skill it would fire, with the time left to take it.
class ChainPrompt extends Control:
	func pop() -> void:
		scale = Vector2.ONE * 1.18
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var _sig := 0
	func _process(_d: float) -> void:
		if not is_visible_in_tree() or Game.inst == null or Game.inst.player == null:
			return
		var sk := Game.inst.player.skills
		var on := sk.chain_id != "" and sk.now() < sk.chain_until and not Hud.inst.book_open
		var h := hash([on, sk.chain_id, Time.get_ticks_msec() / 33 if on else 0])
		if h != _sig:
			_sig = h
			queue_redraw()
	func _draw() -> void:
		if Game.inst == null or Game.inst.player == null:
			return
		var sk := Game.inst.player.skills
		if sk.chain_id == "" or sk.now() >= sk.chain_until or Hud.inst.book_open:
			return
		var d: Dictionary = Skills.DEFS[sk.chain_id]
		var t := Time.get_ticks_msec() / 1000.0
		var r := Rect2(Vector2.ZERO, size)
		var glow := 0.5 + 0.5 * sin(t * 9.0)
		draw_rect(r.grow(4), Color(1.0, 0.75, 0.3, 0.12 + glow * 0.12))
		draw_rect(r, Color(0.04, 0.03, 0.02, 0.85))
		draw_rect(r, Color(1.0, 0.82, 0.45, 0.6 + glow * 0.4), false, 2.0)
		var kr := Rect2(10, 10, 96, size.y - 20)
		draw_rect(kr, Color(0.9, 0.82, 0.62))
		Hud.text_c(self, kr, "SPACE", 18, Color(0.1, 0.07, 0.03), Hud.font_title(), 0)
		var ir := Rect2(118, 7, size.y - 14, size.y - 14)
		Hud.draw_icon(self, d.icon, ir, d.col)
		draw_string(Hud.font_title(), Vector2(ir.end.x + 12, size.y * 0.5 + 8), d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Hud.GOLD)
		var left := clampf((sk.chain_until - sk.now()) / Skills.CHAIN_WINDOW, 0.0, 1.0)
		draw_rect(Rect2(0, size.y - 3, size.x * left, 3), Color(1.0, 0.82, 0.45))


## The aiming mark: four ticks and a dot, warming to red over a foe.
class Crosshair extends Control:
	var hot := 0.0
	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var want := 0.0
		if Game.inst and Game.inst.player and Game.inst.mode == Game.Mode.PLAY:
			if Game.inst.player.pick_target(24.0, 3.0) != null:
				want = 1.0
		var was := hot
		hot = move_toward(hot, want, delta * 8.0)
		if hot != was:
			queue_redraw()
	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1, 1, 1, 0.8).lerp(Color(1.0, 0.45, 0.25, 0.95), hot)
		var g := 5.0 + hot * 2.0
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * g + Vector2(1, 1), c + d * (g + 7) + Vector2(1, 1), Color(0, 0, 0, 0.6), 2.0, true)
			draw_line(c + d * g, c + d * (g + 7), col, 2.0, true)
		draw_circle(c, 1.6, col, true, -1.0, true)


## Small icons for the buffs that are running, each darkening clockwise as it runs out, its edge pulsing at the end.
class BuffRow extends Control:
	var _full_of := {}
	var _sig := 0
	func _process(_d: float) -> void:
		if not is_visible_in_tree() or Game.inst == null or Game.inst.player == null:
			return
		var sk := Game.inst.player.skills
		var a: Array = []
		for b in ["line", "hallowed", "iron", "rush", "shout"]:
			if sk.has_buff(b):
				var left: float = sk.buffs[b] - sk.now()
				if b == "hallowed":
					left = maxf(0.0, float(sk.get_meta("hallowed_end", sk.now())) - sk.now())
				a.append(b)
				a.append(int(left * 10.0))
				a.append(sk.line)
				if left < 3.0:
					a.append(Time.get_ticks_msec() / 40)
		var h := hash(a)
		if h != _sig:
			_sig = h
			queue_redraw()
	func _draw() -> void:
		if Game.inst == null or Game.inst.player == null:
			return
		var sk := Game.inst.player.skills
		var x := 0.0
		for b in [["line", "stand_fast"], ["hallowed", "consecration"], ["iron", "iron_will"], ["rush", "adrenaline_rush"], ["shout", "challenging_shout"]]:
			if not sk.has_buff(b[0]):
				_full_of.erase(b[0])
			else:
				var d: Dictionary = Skills.DEFS[b[1]]
				var r := Rect2(x, 0, 32, 32)
				Hud.draw_icon(self, d.icon, r, d.col)
				var left: float = sk.buffs[b[0]] - sk.now()
				if b[0] == "hallowed":
					# while he stands in the holy fire: the count is the fire's own time left
					left = maxf(0.0, float(sk.get_meta("hallowed_end", sk.now())) - sk.now())
				var full: float = maxf(left, float(_full_of.get(b[0], left)))
				_full_of[b[0]] = full
				if left < full:
					var frac := 1.0 - clampf(left / full, 0.0, 1.0)
					var c := r.get_center()
					var pts := PackedVector2Array([c])
					var n := maxi(3, int(24 * frac))
					for k in n + 1:
						var a := -PI / 2 + TAU * frac * k / n
						pts.append(c + Vector2(cos(a), sin(a)) * 15.0)
					if pts.size() >= 3:
						draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
				if left < 3.0:
					draw_rect(r, Color(1.0, 0.8, 0.4, 0.35 + 0.35 * sin(Time.get_ticks_msec() / 1000.0 * 10.0)), false, 2.0)
				draw_rect(r, Color(0.85, 0.68, 0.4, 0.9), false, 1.0)
				var rem := ceilf(left)
				var s := "%ds" % rem
				if b[0] == "line":
					s = "x%d" % sk.line
				# the seconds inside the icon's lower right corner, white on a black outline
				draw_string_outline(Hud.font_numbers(), Vector2(r.position.x, r.end.y - 3), s, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 2, 13, 4, Color(0, 0, 0, 1))
				draw_string(Hud.font_numbers(), Vector2(r.position.x, r.end.y - 3), s, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 2, 13, Color(1, 1, 1))
				x += 38.0


## The target's states as chips under its bar: each a small dark tab with its own colour, a count of the seconds left
## where there is one.
class ChipRow extends Control:
	var k: Kobold
	var _sig := 0
	func _process(_d: float) -> void:
		if not is_visible_in_tree():
			return
		var a: Array = []
		for c in _chips():
			a.append(c[0])
			a.append(int(float(c[2]) * 10.0))
		var h := hash(a)
		if h != _sig:
			_sig = h
			queue_redraw()
	func _chips() -> Array:
		var out: Array = []
		if k == null or not is_instance_valid(k):
			return out
		if k.dead:
			out.append(["Slain", Color(0.75, 0.7, 0.62), -1.0])
			return out
		var st: String = Kobold.S.keys()[k.state]
		match st:
			"STUN":
				out.append(["Stunned", Color(1.0, 0.86, 0.35), k._stun_len - k.state_t])
			"DOWN":
				out.append(["Knocked down", Color(0.95, 0.7, 0.45), k._down_len - k.state_t])
			"AIRBORNE":
				out.append(["Airborne", Color(0.6, 0.85, 1.0), -1.0])
			"STAGGER":
				out.append(["Staggered", Color(0.95, 0.9, 0.8), -1.0])
			"PULLED":
				out.append(["Chained", Color(0.75, 0.8, 0.88), -1.0])
		if not k.burn.is_empty():
			var u := 0.0
			for b in k.burn:
				u = maxf(u, float(b.until))
			out.append(["Burning", Color(1.0, 0.55, 0.2), u - k._t])
		if k.taunted_until > k._t:
			out.append(["Taunted", Color(1.0, 0.35, 0.28), k.taunted_until - k._t])
		if k.slow_until > k._t:
			out.append(["Slowed", Color(0.55, 0.75, 1.0), k.slow_until - k._t])
		if k.resist_until > k._t:
			out.append(["Resist", Color(0.85, 0.88, 0.95), k.resist_until - k._t])
		return out
	func _draw() -> void:
		var chips := _chips()
		if chips.is_empty():
			return
		var f := Hud.font_body()
		var fs := 14
		var items: Array = []
		var total := 0.0
		for c in chips:
			var label: String = c[0]
			if float(c[2]) > 0.0:
				label += "  %.1f" % float(c[2]) if float(c[2]) < 10.0 else "  %d" % int(c[2])
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
			items.append([label, c[1], w])
			total += w + 6.0
		var x := (size.x - total + 6.0) * 0.5
		for it in items:
			var col: Color = it[1]
			var r := Rect2(x, 0, it[2], 20)
			draw_rect(r, Color(0.03, 0.025, 0.02, 0.82))
			draw_rect(r, Color(col, 0.75), false, 1.0)
			draw_rect(Rect2(r.position.x + 1, r.position.y + 1, 3, r.size.y - 2), col)
			draw_string_outline(f, Vector2(r.position.x + 11, r.end.y - 5), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
			draw_string(f, Vector2(r.position.x + 11, r.end.y - 5), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lerp(Color.WHITE, 0.35))
			x += it[2] + 6.0


## The shield arm's stamina: a thin gold bar that shows while it is short or the shield is up; red when broken.
class StaBar extends Control:
	var a := 0.0
	var _sig := 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(delta: float) -> void:
		var p := Game.inst.player if Game.inst else null
		if p == null:
			return
		var want := 1.0 if (p.sta < Player.STA_MAX - 0.5 or p.guarding) else 0.0
		a = move_toward(a, want, delta * (6.0 if want > a else 1.5))
		var broken := p.now() < p.guard_broken_until
		var h := hash([int(a * 50.0), roundi(size.x * p.sta / Player.STA_MAX), p.sta < Player.STA_BLOCK, broken, Time.get_ticks_msec() / 40 if broken else 0])
		if h != _sig:
			_sig = h
			queue_redraw()
	func _draw() -> void:
		var p := Game.inst.player if Game.inst else null
		if p == null or a <= 0.01:
			return
		var broken := p.now() < p.guard_broken_until
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r.grow(1.5), Color(0, 0, 0, 0.6 * a))
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.9 * a))
		var f := clampf(p.sta / Player.STA_MAX, 0.0, 1.0)
		var col := Color(0.85, 0.2, 0.12) if broken else (Color(0.95, 0.55, 0.2) if p.sta < Player.STA_BLOCK else Color(0.95, 0.8, 0.42))
		if broken:
			col.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * 14.0)
		draw_rect(Rect2(0, 0, size.x * f, size.y), Color(col, col.a * a))
		# a notch at each block's worth
		var n := int(Player.STA_MAX / Player.STA_BLOCK)
		for k in range(1, n):
			var x := size.x * k / n
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0, 0, 0, 0.5 * a), 1.0)


## Blows coming from where he cannot see: an arc at the edge of a ring round the screen's middle, toward each kobold
## winding up outside the view. Red and wider for one that cannot be blocked.
class ThreatRing extends Control:
	var _busy := false
	func _process(_d: float) -> void:
		# drawn again each frame only while some kobold is winding up (the arcs turn with the camera)
		var any := false
		if Game.inst and Game.inst.mode == Game.Mode.PLAY:
			for e in Game.inst.enemies:
				if is_instance_valid(e) and not e.dead and e.state == Kobold.S.WINDUP:
					any = true
					break
		if any or _busy:
			queue_redraw()
		_busy = any
	func _draw() -> void:
		var g := Game.inst
		if g == null or g.player == null or g.mode != Game.Mode.PLAY:
			return
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.36
		var fwd := -cam.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := cam.global_basis.x
		right.y = 0.0
		right = right.normalized()
		for e in g.enemies:
			if not is_instance_valid(e) or e.dead or e.state != Kobold.S.WINDUP:
				continue
			var to: Vector3 = e.global_position - g.player.global_position
			to.y = 0.0
			if to.length() > 16.0 or to.length() < 0.1:
				continue
			# in view already: its own glint is the warning
			var head: Vector3 = e.global_position + Vector3(0, 1.0, 0)
			if not cam.is_position_behind(head):
				var sp := cam.unproject_position(head)
				if Rect2(Vector2.ZERO, size).grow(-40.0).has_point(sp):
					continue
			var d := to.normalized()
			var ang := atan2(d.dot(right), d.dot(fwd))      # 0 ahead, + to the right
			var slam: bool = e._cur_attack == "slam"
			var k := clampf(e.state_t / maxf(0.1, e.wind_len()), 0.0, 1.0)
			var col := Color(1.0, 0.18, 0.1, 0.35 + 0.6 * k) if slam else Color(1.0, 0.72, 0.3, 0.3 + 0.6 * k)
			var half := deg_to_rad(16.0 if slam else 11.0)
			var a0 := ang - PI / 2
			draw_arc(c, rad, a0 - half, a0 + half, 20, Color(0, 0, 0, col.a * 0.5), 11.0, true)
			draw_arc(c, rad, a0 - half, a0 + half, 20, col, 6.0, true)
			var tipp := c + Vector2(cos(a0), sin(a0)) * (rad + 16.0)
			var n := Vector2(-sin(a0), cos(a0))
			draw_colored_polygon(PackedVector2Array([tipp, tipp - Vector2(cos(a0), sin(a0)) * 14.0 + n * 9.0, tipp - Vector2(cos(a0), sin(a0)) * 14.0 - n * 9.0]), col)


## One of the skills offered when a wave is cleared.
class RewardCard extends Control:
	signal picked
	var id := ""
	var on := false
	var hover := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void:
			hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hover = false
			queue_redraw())
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit()
	func _draw() -> void:
		if id == "" or not Skills.DEFS.has(id):
			return
		var d: Dictionary = Skills.DEFS[id]
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.1, 0.075, 0.04, 0.96) if on else (Color(0.07, 0.055, 0.04, 0.95) if hover else Color(0.035, 0.03, 0.025, 0.94)))
		draw_rect(r, Color(1.0, 0.84, 0.5, 1.0) if on else Color(0.72, 0.56, 0.32, 0.9 if hover else 0.55), false, 3.0 if on else 1.5)
		var ir := Rect2((size.x - 104) * 0.5, 26, 104, 104)
		Hud.draw_icon(self, d.icon, ir, d.col)
		draw_rect(ir, Color(0.85, 0.68, 0.4, 0.9), false, 1.5)
		var ft := Hud.font_title()
		var fb := Hud.font_body()
		draw_string(ft, Vector2(0, 168), d.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Hud.GOLD)
		var meta: Array[String] = [d.tags]
		if d.cd > 0:
			meta.append("%d s" % int(d.cd))
		if d.mp > 0:
			meta.append("%d mana" % int(d.mp))
		draw_string(fb, Vector2(0, 194), "  ·  ".join(meta), HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Hud.DIM)
		draw_multiline_string(fb, Vector2(22, 228), d.desc, HORIZONTAL_ALIGNMENT_LEFT, size.x - 44, 17, 7, Hud.CREAM)
		if on:
			draw_string(ft, Vector2(0, size.y - 14), "CHOSEN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(1.0, 0.86, 0.5))
