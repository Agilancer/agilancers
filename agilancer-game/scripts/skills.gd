## The Lancer's thirty skills, the fifteen-slot bar they sit on, their cooldowns, chains and glyphs.
##
## Each skill is a coroutine. It squares the hero to the crosshair, plays its clip, and on the frames where lance or
## shield lands it finds what it struck and moves it. A newer skill may cut into an older one once the older reaches its
## cancel point (TERA's animation cancelling), and a chain (Space) offers the natural follow-up for a moment after
## certain skills.
class_name Skills
extends Node

var player: Player
var cd := {}                  # id -> game time it is ready again
## A run begins with these eight; the rest are won two at a time as waves are cleared (Game.offer_rewards).
const START := ["combo", "stand_fast", "shield_counter", "shield_bash", "spring_attack", "wallop", "leash", "backstep"]
const START_BAR := ["combo", "stand_fast", "leash", "shield_bash", "spring_attack", "wallop", "backstep",
	"", "", "", "", "", "", "", ""]
const FULL_BAR := ["combo", "stand_fast", "leash", "shield_barrage", "spring_attack", "wallop", "onslaught",
	"spinning_hammers", "consecration", "thunder_stomp", "super_leap", "chained_leash", "spiked_bombs", "backstep", "charging_lunge"]
const CHAIN_WINDOW := 1.3     # seconds a chain stays on offer

var bar: Array = START_BAR.duplicate()
var unlocked := {}            # skill id -> true
var glyphs := {}              # glyph id -> true
var glyph_points := 0
var _streak := 0              # chains taken in a row
var buffs := {}               # buff id -> until
var chain_id := ""            # the skill Space would fire now
var chain_until := 0.0
var cancel_at := INF          # the running skill can be cut into after this time
var _tok := 0
var _combo_step := 0
var _combo_until := 0.0
var _counter_until := 0.0
var hammers_up := false
var line := 0                  # Line Held: stacks from perfect blocks, +4% damage each
var _speed := 1.0              # a chained skill runs faster

const DEFS := {
	"combo": {"name": "Combo Attack", "icon": "thrust", "col": Color(0.85, 0.88, 0.95), "cd": 0.0, "mp": 0, "tags": "Lance",
		"desc": "Three driving thrusts of the lance. Each hit restores mana; the third drives the foe back.",
		"glyphs": [["combo_mp", "Glyph of Fervor", "Combo hits restore 50% more mana.", 2]]},
	"stand_fast": {"name": "Stand Fast", "icon": "shield", "col": Color(0.55, 0.75, 1.0), "cd": 0.0, "mp": 0, "hold": true, "tags": "Shield",
		"desc": "Hold to raise the tower shield: it cuts short anything you are doing. Blocks every blow from the front; you can walk slowly behind it. A block readies Shield Counter; raise it just as the blow lands for a Perfect Block.",
		"glyphs": [["stand_mp", "Glyph of the Wall", "Each block restores 10 more mana.", 1]]},
	"shield_counter": {"name": "Shield Counter", "icon": "counter", "col": Color(1.0, 0.85, 0.45), "cd": 4.0, "mp": 0, "tags": "Shield · Chain",
		"desc": "Only after a block: answer with a shield-and-lance riposte that knocks down everything before you.",
		"glyphs": [["counter_heal", "Glyph of Retribution", "Shield Counter heals you for 4% of your health.", 2]]},
	"shield_bash": {"name": "Shield Bash", "icon": "bash", "col": Color(0.95, 0.8, 0.5), "cd": 8.0, "mp": 20, "tags": "Shield · Stun",
		"desc": "Slam the shield's face into the foe, stunning it for 2.5 seconds. Chains into Shield Barrage.",
		"glyphs": [["bash_wide", "Glyph of the Ram", "Shield Bash strikes a wider arc.", 1]]},
	"shield_barrage": {"name": "Shield Barrage", "icon": "barrage", "col": Color(0.95, 0.72, 0.45), "cd": 6.0, "mp": 25, "tags": "Shield",
		"desc": "Two stepping blows with the shield's rim, the second staggering. Chains into Lockdown Blow.",
		"glyphs": [["barrage_dmg", "Glyph of Battering", "Shield Barrage deals 30% more damage.", 1]]},
	"wallop": {"name": "Wallop", "icon": "wallop", "col": Color(1.0, 0.6, 0.35), "cd": 11.0, "mp": 40, "tags": "Shield · Knockdown",
		"desc": "Hop forward and hammer the shield's rim into the ground before you, cracking the earth and throwing the foe down.",
		"glyphs": [["wallop_quake", "Glyph of Fissures", "The crack runs on, striking a line of foes behind.", 2]]},
	"debilitate": {"name": "Debilitate", "icon": "debilitate", "col": Color(0.5, 0.85, 1.0), "cd": 6.0, "mp": 20, "tags": "Lance · Slow",
		"desc": "A precise thrust to the joints: heavy damage, and the foe is slowed by half for 5 seconds.",
		"glyphs": [["debil_long", "Glyph of Crippling", "The slow lasts 8 seconds.", 1]]},
	"lockdown_blow": {"name": "Lockdown Blow", "icon": "lockdown", "col": Color(0.85, 0.5, 1.0), "cd": 9.0, "mp": 30, "tags": "Lance · Knockdown",
		"desc": "A pinning drive through the guard that throws the foe flat on its back.",
		"glyphs": [["lockdown_cd", "Glyph of the Anvil", "Lockdown Blow recharges 3 seconds faster.", 1]]},
	"backstep": {"name": "Backstep", "icon": "backstep", "col": Color(0.7, 1.0, 0.8), "cd": 6.0, "mp": 0, "tags": "Evade",
		"desc": "Spring back out of harm's way, untouchable for the moment of the leap.",
		"glyphs": [["backstep_far", "Glyph of Agility", "Backstep carries you twice as far.", 1]]},
	"challenging_shout": {"name": "Challenging Shout", "icon": "shout", "col": Color(1.0, 0.45, 0.3), "cd": 14.0, "mp": 0, "tags": "Taunt · Area",
		"desc": "A war cry that drags every foe's eye to you within 14 m, and steels you against them for 6 seconds.",
		"glyphs": [["shout_mp", "Glyph of Rallying", "Each foe that hears it restores 12 mana.", 1]]},
	"leash": {"name": "Leash", "icon": "leash", "col": Color(0.75, 0.8, 0.9), "cd": 9.0, "mp": 20, "tags": "Chain · Pull",
		"desc": "Hurl a hooked chain at the foe under your crosshair, up to 24 m, and drag it to your feet.",
		"glyphs": [["leash_hook", "Glyph of the Hook-Chain", "The chain leaps on from the first foe to two more near it. (Not with Dragnet.)", 2],
			["leash_net", "Glyph of the Dragnet", "The chain bursts into a net: every foe within 5 m of the target is dragged in too. (Not with Hook-Chain.)", 3]]},
	"chained_leash": {"name": "Chained Leash", "icon": "chains", "col": Color(0.6, 0.7, 0.85), "cd": 16.0, "mp": 45, "tags": "Chain · Pull · Area",
		"desc": "Chains burst out from your shield to every foe within 12 m and haul them all in around you.",
		"glyphs": [["chains_far", "Glyph of Long Chains", "Reaches 16 m.", 1]]},
	"onslaught": {"name": "Onslaught", "icon": "onslaught", "col": Color(1.0, 0.75, 0.35), "cd": 12.0, "mp": 40, "tags": "Charge",
		"desc": "Charge behind your shield, bowling over everything in your path, and finish with a driving thrust. Chains into Wallop.",
		"glyphs": [["onslaught_far", "Glyph of Momentum", "Charges 40% farther.", 1]]},
	"charging_lunge": {"name": "Charging Lunge", "icon": "lunge", "col": Color(0.9, 0.9, 1.0), "cd": 8.0, "mp": 25, "tags": "Charge · Knockdown",
		"desc": "Close up to 16 m to the foe under your crosshair in a blink, lance first, knocking it down.",
		"glyphs": [["lunge_cd", "Glyph of Pursuit", "Recharges 3 seconds faster.", 1]]},
	"intercept": {"name": "Intercept", "icon": "intercept", "col": Color(0.6, 0.9, 1.0), "cd": 14.0, "mp": 0, "tags": "Charge · Interrupt",
		"desc": "Become a streak of light and strike a foe up to 24 m away, interrupting it and restoring 30 mana.",
		"glyphs": [["intercept_stun", "Glyph of Arrest", "The interrupt stuns for 2.5 seconds.", 1]]},
	"super_leap": {"name": "Super Leap", "icon": "leap", "col": Color(1.0, 0.85, 0.55), "cd": 16.0, "mp": 45, "tags": "Leap · Area",
		"desc": "Bound high into the air and come down lance-first, knocking down everything within 5 m of the landing.",
		"glyphs": [["leap_quake", "Glyph of Tremors", "The landing leaves the ground shaking: foes inside are slowed.", 1]]},
	"spring_attack": {"name": "Spring Attack", "icon": "spring", "col": Color(1.0, 0.92, 0.7), "cd": 5.0, "mp": 30, "tags": "Lance · Leap",
		"desc": "Spring at the foe under your crosshair and drive the lance up into it with your whole body, then three more blows. Slow to wind up on its own; instant out of a chain.",
		"glyphs": [["spring_dmg", "Glyph of Empowerment", "Spring Attack deals 30% more damage.", 2]]},
	"comet_crash": {"name": "Comet Crash", "icon": "comet", "col": Color(1.0, 0.5, 0.25), "cd": 40.0, "mp": 80, "tags": "Leap · Area",
		"desc": "Rise like a thrown spear and fall as a burning star. The impact craters the earth within 7 m.",
		"glyphs": [["comet_burn", "Glyph of the Pyre", "The crater burns for 5 seconds.", 2]]},
	"spiked_bombs": {"name": "Spiked Bombs", "icon": "bomb", "col": Color(1.0, 0.55, 0.25), "cd": 12.0, "mp": 35, "tags": "Explosive · Area",
		"desc": "Lob three spiked iron balls that bounce, then burst, knocking foes down.",
		"glyphs": [["bombs_five", "Glyph of the Volley", "Throw five bombs.", 2]]},
	"caltrop_mines": {"name": "Caltrop Mines", "icon": "mine", "col": Color(1.0, 0.4, 0.25), "cd": 18.0, "mp": 35, "tags": "Explosive · Trap",
		"desc": "Scatter six spiked mines around you. Any foe that steps near one sets it off and is thrown into the air.",
		"glyphs": [["mines_more", "Glyph of the Minefield", "Scatter ten mines.", 2]]},
	"spinning_hammers": {"name": "Spinning Hammers", "icon": "hammers", "col": Color(1.0, 0.9, 0.55), "cd": 18.0, "mp": 50, "tags": "Holy · Area",
		"desc": "Three blessed hammers spiral out and wheel around you for 7 seconds, battering every foe they pass.",
		"glyphs": [["hammers_four", "Glyph of the Fourth Hammer", "Four hammers.", 2]]},
	"consecration": {"name": "Consecration", "icon": "consecrate", "col": Color(1.0, 0.55, 0.15), "cd": 18.0, "mp": 50, "tags": "Fire · Area",
		"desc": "Drive the lance into the earth and set the ground ablaze in a 7 m circle of holy fire for 9 seconds. Foes in it burn; standing in it, you take 15% less damage.",
		"glyphs": [["consec_wide", "Glyph of the Pyre-Ring", "A 9 m circle.", 2]]},
	"thunder_stomp": {"name": "Thunder Stomp", "icon": "thunder", "col": Color(0.6, 0.75, 1.0), "cd": 14.0, "mp": 40, "tags": "Lightning · Area",
		"desc": "Stamp the ground and send lightning racing out along it in every direction, shocking foes within 9 m.",
		"glyphs": [["thunder_chain", "Glyph of Forking", "Each shocked foe arcs lightning to another.", 2]]},
	"earthshatter": {"name": "Earthshatter", "icon": "earth", "col": Color(0.8, 0.6, 0.4), "cd": 16.0, "mp": 45, "tags": "Shield · Area",
		"desc": "Smash the shield's foot into the ground: the earth bursts upward in a 10 m wedge, throwing foes into the air.",
		"glyphs": [["earth_wide", "Glyph of the Landslide", "A wider wedge.", 1]]},
	"lance_tempest": {"name": "Lance Tempest", "icon": "tempest", "col": Color(0.75, 0.95, 1.0), "cd": 9.0, "mp": 30, "tags": "Lance · Area",
		"desc": "Whirl the lance around you twice, striking everything within 5 m and driving it back.",
		"glyphs": [["tempest_pull", "Glyph of the Vortex", "The whirl draws foes in instead of driving them off.", 1]]},
	"lance_storm": {"name": "Lance Storm", "icon": "storm", "col": Color(0.65, 0.85, 1.0), "cd": 20.0, "mp": 55, "tags": "Holy · Area",
		"desc": "Hurl your lance skyward: a rain of spectral lances falls on the place under your crosshair, 6 m across.",
		"glyphs": [["storm_more", "Glyph of the Deluge", "Half again as many lances.", 2]]},
	"judgement": {"name": "Judgement", "icon": "judgement", "col": Color(1.0, 0.92, 0.6), "cd": 22.0, "mp": 60, "tags": "Holy · Area",
		"desc": "Call down a pillar of sunlight on the place under your crosshair: massive damage and a stun within 4 m.",
		"glyphs": [["judge_twice", "Glyph of Twin Suns", "A second pillar falls a moment later.", 3]]},
	"valor_nova": {"name": "Valor Nova", "icon": "nova", "col": Color(1.0, 0.85, 0.4), "cd": 18.0, "mp": 45, "tags": "Holy · Area · Heal",
		"desc": "Radiance bursts from your armour, hurling back every foe within 7 m and healing you for 8% of your health.",
		"glyphs": [["nova_heal", "Glyph of Grace", "Heals for 14%.", 2]]},
	"iron_will": {"name": "Iron Will", "icon": "ironwill", "col": Color(0.6, 0.8, 1.0), "cd": 30.0, "mp": 0, "tags": "Buff",
		"desc": "For 8 seconds you take 45% less damage and nothing can stagger you.",
		"glyphs": [["iron_long", "Glyph of Adamant", "Lasts 12 seconds.", 1]]},
	"adrenaline_rush": {"name": "Adrenaline Rush", "icon": "rush", "col": Color(1.0, 0.7, 0.25), "cd": 45.0, "mp": 0, "tags": "Buff",
		"desc": "For 12 seconds you strike 30% faster, harder by a fifth, and your mana flows back.",
		"glyphs": [["rush_cd", "Glyph of Fury", "While it lasts, cooldowns run 50% faster.", 2]]},
}

const ORDER := ["combo", "stand_fast", "shield_counter", "shield_bash", "shield_barrage", "spring_attack", "wallop", "debilitate",
	"lockdown_blow", "backstep", "challenging_shout", "leash", "chained_leash", "onslaught", "charging_lunge", "intercept", "super_leap",
	"comet_crash", "spiked_bombs", "caltrop_mines", "spinning_hammers", "consecration", "thunder_stomp", "earthshatter",
	"lance_tempest", "lance_storm", "judgement", "valor_nova", "iron_will", "adrenaline_rush"]

const CHAINS := {"combo": "spring_attack", "shield_barrage": "spring_attack", "shield_counter": "spring_attack",
	"spring_attack": "wallop", "wallop": "super_leap", "shield_bash": "onslaught", "onslaught": "lockdown_blow",
	"debilitate": "lockdown_blow", "lockdown_blow": "wallop", "charging_lunge": "wallop", "leash": "debilitate",
	"challenging_shout": "chained_leash", "intercept": "shield_bash", "super_leap": "lance_tempest"}


func _ready() -> void:
	set_process(true)
	reset_run()


## A new run: the starting eight, an empty rest of the bar, no glyphs.
func reset_run() -> void:
	unlocked.clear()
	for id in START:
		unlocked[id] = true
	bar = START_BAR.duplicate()
	glyphs.clear()
	glyph_points = 0
	chain_id = ""
	_streak = 0
	hammers_up = false
	reset_cooldowns()
	if OS.get_cmdline_user_args().has("--all"):
		unlock_all()


## Everything at once (tests and the photo harness: --all).
func unlock_all() -> void:
	for id in ORDER:
		unlocked[id] = true
	bar = FULL_BAR.duplicate()
	glyph_points = 18


## Wins a skill: his from now on, and onto the first empty slot of the bar if there is one. False if the bar is full
## (the book then has to be opened to swap it in).
func unlock(id: String) -> bool:
	unlocked[id] = true
	if bar.has(id):
		return true
	for i in bar.size():
		if bar[i] == "":
			bar[i] = id
			return true
	return false


func locked_skills() -> Array:
	var out: Array = []
	for id in ORDER:
		if not unlocked.has(id):
			out.append(id)
	return out


## Cuts short whatever skill is running (he has been knocked reeling, or is dead).
func interrupt() -> void:
	_tok += 1
	_buffer = ""
	chain_id = ""
	player.stop_lunge()
	player.charging = false


func now() -> float:
	return player.now()


func g(id: String) -> bool:
	return glyphs.get(id, false)


# ---- input -------------------------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if player == null or not player.controls or player.dead or Hud.inst.book_open:
		return
	for i in 15:
		if Input.is_action_just_pressed("slot_%d" % i):
			var id: String = bar[i]
			if id != "" and not DEFS[id].get("hold", false):
				request(id)
	if Input.is_action_just_pressed("chain"):
		if chain_id != "" and now() < chain_until:
			request(chain_id, true)
	for i in 15:
		if bar[i] == "stand_fast" and Input.is_action_just_pressed("slot_%d" % i):
			_block_cancel()


## Stand Fast cuts short whatever is running, TERA's universal cancel.
func _block_cancel() -> void:
	if not player.locked() or player.acting_id == "challenging_shout" or not player.is_on_floor():
		return
	_tok += 1
	_buffer = ""
	player.release()
	player.stop_lunge()
	player.charging = false
	player.body.stop_act(0.06)


func guard_held() -> bool:
	for i in 15:
		if bar[i] == "stand_fast" and Input.is_action_pressed("slot_%d" % i):
			return true
	return false


## Whether a skill could be used right now (for the bar's lighting).
func ready_in(id: String) -> float:
	return maxf(0.0, cd.get(id, 0.0) - now())


func usable(id: String) -> bool:
	if id == "shield_counter" and now() > _counter_until:
		return false
	return ready_in(id) <= 0.0 and player.mp >= DEFS[id].mp


func request(id: String, chained := false) -> void:
	if id == "" or player.dead or not unlocked.has(id):
		return
	if id == chain_id and now() < chain_until:
		chained = true
	var d: Dictionary = DEFS[id]
	if ready_in(id) > 0.0:
		Hud.inst.flash_slot(id, false)
		return
	var cost: float = d.mp * (0.5 if chained else 1.0)
	if player.mp < cost:
		Hud.inst.toast("Not enough mana")
		Hud.inst.flash_slot(id, false)
		return
	if id == "shield_counter" and now() > _counter_until:
		Hud.inst.toast("Block a blow first")
		return
	# busy: only cut in once the running skill reaches its cancel point
	if player.locked() and now() < cancel_at:
		_buffer = id
		_buffer_until = now() + 0.35
		return
	if player.stowed:
		player.draw_gear()
		await get_tree().create_timer(0.2).timeout
	player.add_mp(-cost)
	var cdl: float = d.cd
	if id == "lockdown_blow" and g("lockdown_cd"):
		cdl -= 3.0
	if id == "charging_lunge" and g("lunge_cd"):
		cdl -= 3.0
	if cdl > 0.0:
		cd[id] = now() + cdl * (0.5 if has_buff("rush") and g("rush_cd") else 1.0)
	chain_id = ""
	_speed = 1.3 if chained else 1.0
	_streak = _streak + 1 if chained else 0
	if chained:
		Game.inst.count("chains")
		Game.inst.best("chain", _streak)
	Hud.inst.flash_slot(id, true)
	call("s_" + id)


var _buffer := ""
var _buffer_until := 0.0


func _physics_process(_d: float) -> void:
	if _buffer != "" and (not player.locked() or now() >= cancel_at):
		var b := _buffer
		_buffer = ""
		if now() < _buffer_until:
			request(b)


## Starts a skill: claims the token (older coroutines see they were cut), squares up, holds the feet.
func _begin(id: String, lock: float, cancel := 0.6) -> int:
	_tok += 1
	player.commit(lock * atk_time(), id)
	cancel_at = now() + lock * atk_time() * cancel
	player.stop_lunge()
	return _tok


func _cut(t: int) -> bool:
	return t != _tok or player.dead


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec * atk_time(), false).timeout


func _offer_chain(from_id: String) -> void:
	if CHAINS.has(from_id) and unlocked.has(CHAINS[from_id]):
		chain_id = CHAINS[from_id]
		chain_until = now() + CHAIN_WINDOW
		Hud.inst.offer_chain(chain_id)
		Hud.inst.tip("chain", Hud.inst.words("Space chains into the skill shown, faster and for half the mana", "Tap the gold button to chain into the next skill"))


func on_blocked() -> void:
	_counter_until = now() + 2.5
	if g("stand_mp"):
		player.add_mp(10.0)
	chain_id = "shield_counter"
	chain_until = _counter_until
	Hud.inst.offer_chain("shield_counter")


func reset_cooldowns() -> void:
	cd.clear()
	buffs.clear()
	line = 0


# ---- buffs ------------------------------------------------------------------------------------------------------

func has_buff(b: String) -> bool:
	return now() < buffs.get(b, 0.0)


func atk_time() -> float:
	return (1.0 / 1.3 if has_buff("rush") else 1.0) / _speed


func buff_mult(kind: String) -> float:
	match kind:
		"dmg":
			return (1.2 if has_buff("rush") else 1.0) * (1.0 + 0.04 * line if has_buff("line") else 1.0)
	return 1.0


func damage_taken_mult() -> float:
	var m := 1.0
	if has_buff("iron"):
		m *= 0.55
	if has_buff("shout"):
		m *= 0.85
	if has_buff("hallowed"):
		m *= 0.85
	return m


# ---- striking ---------------------------------------------------------------------------------------------------

## Deals a blow to each foe: base damage with a little spread, crits, buffs; kind is what it does to the body.
func strike(targets: Array, base: float, kind := "flinch", force := 2.0, origin := Vector3.INF, mp_each := 0.0, sfx := "hit") -> int:
	var o := player.global_position if origin == Vector3.INF else origin
	var n := 0
	for e in targets:
		if not is_instance_valid(e) or e.dead:
			continue
		var crit := randf() < 0.12
		var v := base * randf_range(0.9, 1.1) * buff_mult("dmg") * (1.7 if crit else 1.0)
		e.hurt(v, kind, o, force, crit, school_color())
		Fx.impact(e.global_position + Vector3(0, e.height * 0.55, 0), (e.global_position - o).normalized(), crit)
		n += 1
		if mp_each > 0.0:
			player.add_mp(mp_each)
	if n > 0:
		player.last_combat = now()
		if sfx != "":
			Sfx.play_at(sfx, targets[0].global_position + Vector3(0, 1, 0), -3.0 if n == 1 else 0.0)
	return n


## The colour a blow's number is written in: the school of the skill that dealt it.
const SCHOOLS := {
	"consecration": Color(1.0, 0.86, 0.45), "judgement": Color(1.0, 0.86, 0.45), "valor_nova": Color(1.0, 0.86, 0.45),
	"lance_storm": Color(1.0, 0.86, 0.45), "lance_tempest": Color(1.0, 0.86, 0.45),
	"thunder_stomp": Color(0.55, 0.88, 1.0), "lockdown_blow": Color(0.55, 0.88, 1.0),
	"spiked_bombs": Color(1.0, 0.6, 0.25), "caltrop_mines": Color(1.0, 0.6, 0.25), "comet_crash": Color(1.0, 0.6, 0.25),
	"earthshatter": Color(0.95, 0.72, 0.42), "super_leap": Color(0.95, 0.72, 0.42), "wallop": Color(0.95, 0.72, 0.42),
}

func school_color() -> Color:
	return SCHOOLS.get(player.acting_id, Color(1.0, 0.97, 0.92))


func _front(reach: float, half_deg: float) -> Array:
	return Game.inst.enemies_cone(player.global_position, player.forward(), reach, half_deg)


func _around(r: float, at := Vector3.INF) -> Array:
	return Game.inst.enemies_in(player.global_position if at == Vector3.INF else at, r)


func _feel(shake: float, stop := 0.0, dur := 0.22) -> void:
	Game.inst.shake(shake, dur)
	if stop > 0.0:
		Game.inst.hitstop(stop)


# ==== the skills ==================================================================================================

## Combo Attack: thrust, thrust, driving thrust. Press again within the window to go on.
func s_combo() -> void:
	if now() > _combo_until:
		_combo_step = 0
	var step := _combo_step
	_combo_step = (_combo_step + 1) % 3
	_combo_until = now() + 0.95
	var clips := [["thrust_1", 0.18], ["thrust_2", 0.18], ["thrust_3", 0.26]]
	var c: Array = clips[step]
	var lock := 0.48 if step < 2 else 0.68
	var t := _begin("combo", lock, 0.55)
	_play(c[0], 1.25)
	player.lunge(0.35 if step < 2 else 0.9, 0.16)
	Sfx.play_at("swing", player.global_position + Vector3(0, 1.2, 0), -8.0, 1.1 + step * 0.05)
	await _wait(c[1])
	if _cut(t):
		return
	Fx.thrust(player, 4.2, Color(0.9, 0.95, 1.0, 0.8) if step < 2 else Color(1.0, 0.85, 0.5, 0.9))
	var hits := _front(4.0, 28.0 if step < 2 else 34.0)
	var mp := 9.0 * (1.5 if g("combo_mp") else 1.0)
	var n := strike(hits, [190.0, 210.0, 320.0][step], "flinch" if step < 2 else "stagger", 1.5 if step < 2 else 4.0, Vector3.INF, mp)
	if n > 0:
		_feel(0.18 if step < 2 else 0.4, 0.03 if step < 2 else 0.06)
	if step == 2:
		_offer_chain("combo")


func s_shield_counter() -> void:
	_counter_until = 0.0
	var t := _begin("shield_counter", 0.85, 0.7)
	_play("shield_bash", 1.4)
	player.lunge(1.4, 0.22)
	await _wait(0.22)
	if _cut(t):
		return
	var hits := _front(4.5, 55.0)
	Fx.ring(player.global_position + player.forward() * 1.5 + Vector3(0, 1.1, 0), 2.0, Color(1.0, 0.85, 0.45), 0.3, player.forward())
	if strike(hits, 620.0, "knock", 6.0, Vector3.INF, 10.0, "parry") > 0:
		_feel(0.55, 0.08)
	if g("counter_heal"):
		player.heal(player.hp_max * 0.04)
	await _wait(0.18)
	if _cut(t):
		return
	_play("thrust_3", 1.4, 0.15)
	await _wait(0.18)
	if _cut(t):
		return
	Fx.thrust(player, 4.6, Color(1.0, 0.85, 0.5, 0.9))
	strike(_front(4.6, 30.0), 380.0, "flinch", 2.0)
	_offer_chain("shield_counter")


func s_shield_bash() -> void:
	var t := _begin("shield_bash", 0.62, 0.6)
	_play("shield_bash", 1.35)
	player.lunge(0.8, 0.2)
	await _wait(0.2)
	if _cut(t):
		return
	var hits := _front(3.4, 60.0 if g("bash_wide") else 40.0)
	Fx.ring(player.body.shield_center(), 1.3, Color(1.0, 0.85, 0.5), 0.25, player.forward())
	if strike(hits, 260.0, "stun", 1.0, Vector3.INF, 0.0, "parry") > 0:
		_feel(0.45, 0.07)
	_offer_chain("shield_bash")


func s_shield_barrage() -> void:
	var t := _begin("shield_barrage", 0.95, 0.75)
	var dmg := 300.0 * (1.3 if g("barrage_dmg") else 1.0)
	for k in 2:
		_play("shield_bash", 1.6 + k * 0.2)
		player.lunge(1.2, 0.2)
		await _wait(0.18)
		if _cut(t):
			return
		var sc := player.body.shield_center()
		var fw := player.forward()
		# the shockwave thrown off the shield's face, out ahead of him (not a bubble round him)
		Fx.ring(sc + fw * 1.1, 0.8 + k * 0.3, Color(1.0, 0.78, 0.45), 0.2, fw, 3.0, 0.1)
		# the shield's face meeting them: a spray of sparks off its face, a flash, the turf kicked up before it
		Fx.streaks(sc + fw * 0.45, 9 + k * 5, Color(1.0, 0.86, 0.6), 7.0, 0.3, 40.0, 0.22, -8.0, fw)
		Fx.flash(sc + fw * 0.6, Color(1.0, 0.8, 0.5), 1.6 + k * 0.6, 5.0, 0.18)
		var kick := player.global_position + fw * 1.5
		kick.y = Game.inst.world.height_at(kick.x, kick.z)
		Fx.dust(kick, 0.8 + k * 0.4)
		if strike(_front(3.4, 45.0), dmg, "flinch" if k == 0 else "stagger", 2.5 + k * 2.0, Vector3.INF, 0.0, "parry") > 0:
			_feel(0.3 + k * 0.2, 0.04 + k * 0.03)
		await _wait(0.22)
		if _cut(t):
			return
	_offer_chain("shield_barrage")


func s_wallop() -> void:
	var t := _begin("wallop", 1.15, 0.8)
	_play("wallop", 1.1)
	# off the ground once the push is through (clip frame 5); down 0.37 s later, as the point goes in (frame 17)
	await _wait(0.15)
	if _cut(t):
		return
	player.hop(4.4)
	player.lunge(2.4, 0.37)
	Sfx.play_at("jump", player.global_position, -10.0)
	await _wait(0.37)
	if _cut(t):
		return
	var at := player.global_position + player.forward() * 1.4
	at.y = Game.inst.world.height_at(at.x, at.z)
	Fx.slam_impact(at, 3.2, Color(1.0, 0.86, 0.6), player.forward())
	if g("wallop_quake"):
		Fx.fissure(at, player.forward(), 9.0, Color(1.0, 0.6, 0.3), 1.4)
	Fx.sparks(at + Vector3(0, 0.3, 0), Vector3.UP, Color(1.0, 0.85, 0.55), 18)
	Sfx.play_at("slam", at, 0.0)
	var hits := _front(4.4, 50.0)
	if g("wallop_quake"):
		for e in Game.inst.enemies_line(player.global_position, player.forward(), 10.0, 2.4):
			if not hits.has(e):
				hits.append(e)
	if strike(hits, 950.0, "knock", 3.0, Vector3.INF, 0.0, "crunch") > 0:
		_feel(0.85, 0.07, 0.35)
	else:
		_feel(0.5, 0.0)
	_offer_chain("wallop")


func s_debilitate() -> void:
	var t := _begin("debilitate", 0.6, 0.6)
	_play("thrust_2", 1.1)
	player.lunge(0.6, 0.16)
	await _wait(0.2)
	if _cut(t):
		return
	Fx.thrust(player, 4.6, Color(0.5, 0.85, 1.0, 0.9))
	var hits := _front(4.6, 22.0)
	strike(hits, 520.0, "stagger", 2.0)
	for e in hits:
		e.slow(0.5, 8.0 if g("debil_long") else 5.0)
		Fx.frost_mark(e)
	if not hits.is_empty():
		_feel(0.3, 0.05)
	_offer_chain("debilitate")


func s_lockdown_blow() -> void:
	var t := _begin("lockdown_blow", 0.8, 0.7)
	_play("thrust_3", 1.0)
	player.lunge(1.4, 0.24)
	await _wait(0.28)
	if _cut(t):
		return
	Fx.thrust(player, 5.0, Color(0.85, 0.55, 1.0, 0.9))
	if strike(_front(4.8, 26.0), 560.0, "knock", 5.0, Vector3.INF, 0.0, "crunch") > 0:
		_feel(0.6, 0.09)
	_offer_chain("lockdown_blow")


func s_backstep() -> void:
	var t := _begin("backstep", 0.42, 0.9)
	player.iframes_until = now() + 0.4
	var far := 9.0 if g("backstep_far") else 5.0
	_play("backstep", 1.6)
	player.lunge(far, 0.32, -player.forward())
	player.hop(4.5)
	Fx.afterimage(player, Color(0.7, 1.0, 0.85))
	Sfx.play_at("jump", player.global_position, -10.0)
	await _wait(0.34)
	if _cut(t):
		return
	Fx.dust(player.global_position, 0.8)


func s_challenging_shout() -> void:
	var t := _begin("challenging_shout", 1.0, 0.75)
	_play("shout", 1.0)
	await _wait(0.35)
	if _cut(t):
		return
	Sfx.play_at("wave", player.global_position, 2.0, 0.7)
	Fx.ring(player.global_position + Vector3(0, 0.3, 0), 14.0, Color(1.0, 0.45, 0.3), 0.7)
	Fx.ring(player.global_position + Vector3(0, 1.5, 0), 8.0, Color(1.0, 0.7, 0.4), 0.45)
	buffs["shout"] = now() + 6.0
	var hits := _around(14.0)
	for e in hits:
		e.taunt(8.0)
		Fx.taunt_mark(e)
		if g("shout_mp"):
			player.add_mp(12.0)
	strike(hits, 90.0, "flinch", 0.5, Vector3.INF, 0.0, "")
	_feel(0.4, 0.0, 0.5)
	_offer_chain("challenging_shout")


## Leash: one foe under the crosshair, dragged to your feet. Hook-Chain leaps on to two more, Dragnet takes a crowd.
func s_leash() -> void:
	var target := player.pick_target(24.0, 16.0)
	var t := _begin("leash", 0.85, 0.7)
	_play("throw", 1.3)
	await _wait(0.22)
	if _cut(t):
		return
	if target == null:
		# nothing there: the chain lashes out and falls back
		var p := player.cam.aim_point(24.0)
		Fx.chain_shot(player, p, 0.45)
		Sfx.play_at("chain", player.global_position, -4.0)
		return
	var victims: Array = [target]
	if g("leash_hook"):
		var from: Kobold = target
		for k in 2:
			var nxt: Kobold = null
			var bd := 7.0
			for e in Game.inst.enemies:
				if is_instance_valid(e) and not e.dead and not victims.has(e) and e.global_position.distance_to(from.global_position) < bd:
					bd = e.global_position.distance_to(from.global_position)
					nxt = e
			if nxt:
				victims.append(nxt)
				from = nxt
	elif g("leash_net"):
		for e in Game.inst.enemies_in(target.global_position, 5.0):
			if not victims.has(e):
				victims.append(e)
	Sfx.play_at("chain", player.global_position, 0.0)
	var front := player.global_position + player.forward() * 1.8
	for i in victims.size():
		var e: Kobold = victims[i]
		var src: Variant = player if (i == 0 or not g("leash_hook")) else victims[i - 1]
		Fx.chain(src, e, 0.75 + i * 0.1, Color(0.85, 0.85, 0.95))
	await _wait(0.16)
	if _cut(t):
		pass
	for i in victims.size():
		var e: Kobold = victims[i]
		if not is_instance_valid(e) or e.dead:
			continue
		var side := player.forward().cross(Vector3.UP) * ((i % 3) - 1) * 1.3
		e.pull(front + side, 26.0)
		e.hurt(140.0, "none", player.global_position)
	_feel(0.35, 0.05)
	await _wait(0.45)
	for e in victims:
		if is_instance_valid(e) and not e.dead:
			e.stun(1.0)
	_offer_chain("leash")


func s_chained_leash() -> void:
	var t := _begin("chained_leash", 1.1, 0.75)
	_play("chains", 1.0)
	await _wait(0.4)
	if _cut(t):
		return
	var r := 16.0 if g("chains_far") else 12.0
	var hits := _around(r)
	Fx.ring(player.global_position + Vector3(0, 0.2, 0), r, Color(0.7, 0.8, 0.95), 0.5)
	Sfx.play_at("chain", player.global_position, 3.0, 0.85)
	for e in hits:
		Fx.chain(player, e, 0.8, Color(0.75, 0.8, 0.95))
	await _wait(0.14)
	for i in hits.size():
		var e: Kobold = hits[i]
		if not is_instance_valid(e) or e.dead:
			continue
		var a := TAU * i / maxf(1, hits.size())
		var spot := player.global_position + Vector3(sin(a), 0, cos(a)) * 2.2
		e.pull(spot, 24.0)
		e.hurt(160.0, "none", player.global_position)
	if not hits.is_empty():
		_feel(0.5, 0.05, 0.4)
	_offer_chain("chained_leash")


func s_onslaught() -> void:
	var far := 13.0 if g("onslaught_far") else 9.5
	var dur := far / 9.0
	var t := _begin("onslaught", dur + 0.6, 0.95)
	player.charging = true
	if player.body.has_anim("l_charge"):
		player.body.hold("l_charge", 1.25, 0.0, -1.0, 0.12)
	player.cam.kick_fov(10.0)
	Sfx.play_at("step", player.global_position, -2.0)
	player.lunge(far, dur)
	var hit := {}
	var el := 0.0
	var fx := Fx.ram(player, Color(1.0, 0.8, 0.45))
	while el < dur:
		await get_tree().physics_frame
		if _cut(t):
			player.charging = false
			player.body.stop_act(0.15)
			if is_instance_valid(fx):
				fx.queue_free()
			return
		el += get_physics_process_delta_time()
		for e in _front(2.2, 70.0):
			if hit.has(e):
				continue
			hit[e] = true
			var side: Vector3 = (e.global_position - player.global_position).cross(Vector3.UP).normalized()
			if side.dot(player.forward().cross(Vector3.UP)) < 0.0:
				side = -side
			strike([e], 360.0, "knock", 0.0, Vector3.INF, 4.0, "parry")
			e.knockdown((player.forward() * 4.0 + side * -3.0), 1.3)
			_feel(0.35, 0.03)
	player.charging = false
	if is_instance_valid(fx):
		fx.queue_free()
	_play("thrust_3", 1.3, 0.1)
	await _wait(0.2)
	if _cut(t):
		return
	Fx.thrust(player, 4.6, Color(1.0, 0.85, 0.5, 0.9))
	if strike(_front(4.6, 32.0), 420.0, "stagger", 4.0) > 0:
		_feel(0.45, 0.06)
	_offer_chain("onslaught")


func s_charging_lunge() -> void:
	var target := player.pick_target(16.0, 18.0)
	var t := _begin("charging_lunge", 0.75, 0.75)
	var dist := 8.0
	if target:
		var to := target.global_position - player.global_position
		to.y = 0.0
		player.yaw = atan2(-to.x, -to.z) + PI
		player.rotation.y = player.yaw
		dist = maxf(0.0, to.length() - target.radius - 1.4)
	_play("lunge", 1.2)
	player.cam.kick_fov(8.0)
	var dur := clampf(dist / 26.0, 0.08, 0.5)
	player.lunge(dist, dur)
	var fx := Fx.charge_trail(player, Color(0.9, 0.9, 1.0))
	await _wait(dur)
	if is_instance_valid(fx):
		fx.queue_free()
	if _cut(t):
		return
	Fx.thrust(player, 4.4, Color(0.95, 0.95, 1.0, 0.9))
	if strike(_front(4.0, 35.0), 480.0, "knock", 5.0, Vector3.INF, 6.0, "crunch") > 0:
		_feel(0.55, 0.08)
	_offer_chain("charging_lunge")


func s_intercept() -> void:
	var target := player.pick_target(24.0, 20.0)
	var t := _begin("intercept", 0.55, 0.75)
	var dist := 10.0
	if target:
		var to := target.global_position - player.global_position
		to.y = 0.0
		player.yaw = atan2(-to.x, -to.z) + PI
		player.rotation.y = player.yaw
		dist = maxf(0.0, to.length() - target.radius - 1.2)
	player.iframes_until = now() + 0.3
	_play("lunge", 1.6, 0.1)
	player.cam.kick_fov(14.0)
	Fx.afterimage(player, Color(0.6, 0.9, 1.0))
	Sfx.play_at("magic", player.global_position, -4.0, 1.4)
	var dur := clampf(dist / 60.0, 0.05, 0.4)
	player.lunge(dist, dur)
	var fx := Fx.charge_trail(player, Color(0.55, 0.85, 1.0), true)
	await _wait(dur)
	if is_instance_valid(fx):
		fx.queue_free()
	if _cut(t):
		return
	player.add_mp(30.0)
	var hits := _front(3.2, 45.0)
	if strike(hits, 300.0, "stun" if g("intercept_stun") else "stagger", 3.0, Vector3.INF, 0.0, "magic") > 0:
		_feel(0.45, 0.07)
		Fx.ring(player.global_position + player.forward() * 1.5 + Vector3(0, 1, 0), 2.4, Color(0.6, 0.9, 1.0), 0.3, player.forward())
	_offer_chain("intercept")


func s_super_leap() -> void:
	var t := _begin("super_leap", 1.7, 0.85)
	_play("leap_slam", 1.1)
	await _wait(0.33)
	if _cut(t):
		return
	Sfx.play_at("jump", player.global_position, -4.0)
	player.lunge(7.0, 0.75)
	player.hop(9.0)
	player.superarmor_until = now() + 1.2
	await _wait(0.78)
	if _cut(t):
		return
	var at := player.global_position + player.forward() * 1.5
	_slam(at, 5.0, 780.0, "knock", Color(1.0, 0.85, 0.55))
	if g("leap_quake"):
		for e in _around(5.0, at):
			e.slow(0.5, 4.0)
	_offer_chain("super_leap")


## Spring Attack: a spring off the back foot at the foe and the lance driven up into it, then three quick blows.
func s_spring_attack() -> void:
	var fast := _speed > 1.0
	var target := player.pick_target(9.0, 22.0)
	var t := _begin("spring_attack", 1.55 if fast else 1.95, 0.75)
	var dist := 2.0
	if target:
		var to := target.global_position - player.global_position
		to.y = 0.0
		player.yaw = atan2(-to.x, -to.z) + PI
		player.rotation.y = player.yaw
		dist = clampf(to.length() - target.radius - 1.5, 0.0, 7.0)
	if not fast:
		# alone it needs its gathering: lance drawn back, weight sinking
		if player.body.has_anim("l_spring"):
			player.body.act("l_spring", 0.42, 0.0, 0.17, 0.1, 0.1)
		else:
			player.body.act("attack3", 0.55, 0.85, 1.05, 0.1, 0.1)
		await _wait(0.4)
		if _cut(t):
			return
	_play("spring", 1.2, 0.17 if not fast and player.body.has_anim("l_spring") else -1.0)
	player.hop(4.2)
	player.lunge(dist + 0.6, 0.3)
	Sfx.play_at("jump", player.global_position, -10.0)
	Fx.dust(player.global_position, 0.8)
	await _wait(0.3)
	if _cut(t):
		return
	var mult := 1.3 if g("spring_dmg") else 1.0
	Fx.thrust(player, 4.8, Color(1.0, 0.9, 0.65, 0.95))
	Fx.crescent(player.global_position + Vector3(0, 0.9, 0) + player.forward() * 0.4, player.forward(), Vector3.UP, 2.7, -45.0, 100.0, Color(1.0, 0.88, 0.6), 0.36, 0.3)
	if strike(_front(4.8, 26.0), 560.0 * mult, "stagger", 3.0, Vector3.INF, 4.0) > 0:
		_feel(0.5, 0.06)
	for k in 3:
		await _wait(0.2)
		if _cut(t):
			return
		_play(["thrust_1", "thrust_2", "thrust_3"][k], 1.6)
		await _wait(0.12)
		if _cut(t):
			return
		Fx.thrust(player, 4.4, Color(1.0, 0.9, 0.65, 0.85))
		if strike(_front(4.4, 24.0), (220.0 if k < 2 else 380.0) * mult, "flinch" if k < 2 else "knock", 2.0 + k * 2.0, Vector3.INF, 3.0) > 0:
			_feel(0.2 + k * 0.15, 0.03 + k * 0.02)
	_offer_chain("spring_attack")


func s_comet_crash() -> void:
	var t := _begin("comet_crash", 2.3, 0.9)
	var own := player.body.has_anim("l_leap_slam")
	if own:
		player.body.act("l_leap_slam", 1.05, 0.0, 0.367, 0.08, 0.05)
	else:
		_play("comet", 0.9)
	await _wait(0.35)
	if _cut(t):
		return
	if own:
		player.body.act("l_leap_slam", 0.71, 0.367, -1.0, 0.05, 0.25)   # the feet meet the ground (frame 36) as he lands
	Sfx.play_at("jump", player.global_position, 0.0, 0.8)
	player.hop(14.0)
	player.lunge(4.0, 1.0)
	player.superarmor_until = now() + 2.0
	var trail := Fx.meteor_trail(player, Color(1.0, 0.5, 0.2))
	# the camera draws back to take in the whole fall and the crater, then settles in again after the blast
	var cam := player.cam
	var dist_was := cam.dist_target
	cam.dist_target = dist_was + 2.6
	await _wait(1.05)
	if is_instance_valid(trail):
		trail.queue_free()
	get_tree().create_timer(0.45, false).timeout.connect(func() -> void:
		if is_instance_valid(cam):
			cam.dist_target = dist_was)
	if _cut(t):
		return
	var at := player.global_position
	# the fireball blooms a stride ahead, so the hero stands dark against it at the heart of the crater
	Fx.explosion(at + player.forward() * 1.5, 5.5, Color(1.0, 0.5, 0.2))
	_slam(at, 7.0, 1250.0, "launch", Color(1.0, 0.5, 0.2), true)
	if g("comet_burn"):
		Fx.fire_field(at, 5.5, 5.0, 140.0, "comet")


## The landing of every leap: dust, a ring, the shake, and what it throws down.
func _slam(at: Vector3, r: float, dmg: float, kind: String, col: Color, huge := false) -> void:
	Fx.slam_impact(at, r, col, player.forward(), huge)
	Sfx.play_at("slam", at, 3.0 if huge else 0.0)
	if huge:
		Sfx.play_at("quake", at, 2.0)
	var hits := _around(r, at)
	strike(hits, dmg, kind, 6.0, at, 0.0, "crunch")
	_feel(1.1 if huge else 0.8, 0.1 if not hits.is_empty() else 0.0, 0.45)


func s_spiked_bombs() -> void:
	var t := _begin("spiked_bombs", 0.8, 0.7)
	_play("throw", 1.2)
	await _wait(0.3)
	if _cut(t):
		pass
	var n := 5 if g("bombs_five") else 3
	var aim := player.cam.aim_point(16.0)
	var base := (aim - player.global_position)
	base.y = 0.0
	var dist := clampf(base.length(), 5.0, 14.0)
	Sfx.play_at("throw", player.global_position, -2.0)
	for i in n:
		var spread := (i - (n - 1) * 0.5) * 0.22
		var dir := base.normalized().rotated(Vector3.UP, spread)
		Fx.bomb(self, player.global_position + Vector3(0, 1.8, 0) + player.forward() * 0.5, dir, dist * randf_range(0.85, 1.1))


## Called by a bomb or a mine when it goes off.
func detonate(at: Vector3, r: float, dmg: float, kind: String) -> void:
	Fx.explosion(at, r, Color(1.0, 0.55, 0.2))
	Sfx.play_at("boom", at, 2.0)
	var hits := _around(r, at)
	strike(hits, dmg, kind, 6.0, at, 0.0, "")
	if player.global_position.distance_to(at) < 14.0:
		_feel(0.6 * clampf(1.0 - player.global_position.distance_to(at) / 16.0, 0.2, 1.0), 0.04 if not hits.is_empty() else 0.0)


func s_caltrop_mines() -> void:
	var t := _begin("caltrop_mines", 0.9, 0.7)
	_play("crouch_place", 1.2)
	await _wait(0.35)
	if _cut(t):
		pass
	var n := 10 if g("mines_more") else 6
	Sfx.play_at("mine", player.global_position, -4.0)
	for i in n:
		var a := TAU * i / n + randf() * 0.3
		var r := randf_range(2.5, 4.5) if n <= 6 else randf_range(2.5, 6.0)
		Fx.mine(self, player.global_position + Vector3(0, 1.0, 0), player.global_position + Vector3(sin(a) * r, 0, cos(a) * r))


func s_spinning_hammers() -> void:
	var t := _begin("spinning_hammers", 0.75, 0.6)
	_play("cast_up", 1.3)
	await _wait(0.32)
	if _cut(t):
		pass
	Sfx.play_at("magic", player.global_position, 0.0, 0.8)
	Fx.ring(player.global_position + Vector3(0, 0.1, 0), 3.0, Color(1.0, 0.9, 0.55), 0.35)
	Fx.hammers(self, player, 4 if g("hammers_four") else 3, 7.0)


func s_consecration() -> void:
	var t := _begin("consecration", 1.0, 0.75)
	_play("plant", 1.15)
	await _wait(0.45)
	if _cut(t):
		pass
	var r := 9.0 if g("consec_wide") else 7.0
	Sfx.play_at("fire", player.global_position, 2.0)
	Sfx.play_at("slam", player.global_position, -3.0)
	_feel(0.5, 0.0, 0.4)
	Fx.fire_field(player.global_position, r, 9.0, 170.0, "consecration", true)


func s_thunder_stomp() -> void:
	var t := _begin("thunder_stomp", 0.9, 0.7)
	_play("stomp", 1.2)
	await _wait(0.4)
	if _cut(t):
		pass
	var at := player.global_position
	Sfx.play_at("thunder", at, 4.0)
	Fx.ring(at + Vector3(0, 0.1, 0), 9.0, Color(0.6, 0.75, 1.0), 0.4)
	Fx.dust(at, 1.5)
	_feel(0.7, 0.05, 0.4)
	# bolts run out along the ground; each finds the nearest foe in its lane
	var hits := _around(9.0, at)
	var arcs := 10
	for k in arcs:
		var a := TAU * k / arcs + randf() * 0.2
		var dir := Vector3(sin(a), 0, cos(a))
		Fx.ground_bolt(at, dir, 9.0)
	Fx.crack(at, player.forward(), 4.0, true, Color(0.5, 0.7, 1.0))
	for e in hits:
		Fx.lightning(at + Vector3(0, 0.3, 0), e.global_position + Vector3(0, e.height * 0.6, 0), Color(0.45, 0.6, 1.0))
		var sky: Vector3 = e.global_position + Vector3(randf_range(-2.0, 2.0), 14.0, randf_range(-2.0, 2.0))
		Fx.lightning(sky, e.global_position + Vector3(0, e.height * 0.8, 0), Color(0.7, 0.82, 1.0), 0.22)
	# stray strikes round about, but only out ahead of the camera: one coming down past the lens reads as a laser
	var cam_fwd := -player.cam.camera.global_basis.z if player.cam and player.cam.camera else player.forward()
	var ahead := atan2(cam_fwd.x, cam_fwd.z)
	for k in 3:
		var a := ahead + randf_range(-1.1, 1.1)
		var g := at + Vector3(sin(a), 0, cos(a)) * randf_range(3.0, 8.0)
		g.y = Game.inst.world.height_at(g.x, g.z)
		get_tree().create_timer(0.05 + k * 0.07, false).timeout.connect(func() -> void:
			Fx.lightning(g + Vector3(randf_range(-2, 2), 14.0, randf_range(-2, 2)), g, Color(0.7, 0.82, 1.0), 0.2))
	strike(hits, 520.0, "stun", 1.0, at, 0.0, "")
	for e in hits:
		e.stun(1.0)
	if g("thunder_chain"):
		for e in hits:
			var best: Kobold = null
			var bd := 8.0
			for o in Game.inst.enemies:
				if is_instance_valid(o) and not o.dead and o != e and not hits.has(o) and o.global_position.distance_to(e.global_position) < bd:
					bd = o.global_position.distance_to(e.global_position)
					best = o
			if best:
				Fx.lightning(e.global_position + Vector3(0, 1, 0), best.global_position + Vector3(0, 1, 0), Color(0.45, 0.6, 1.0))
				strike([best], 300.0, "stun", 1.0, e.global_position, 0.0, "")


func s_earthshatter() -> void:
	var t := _begin("earthshatter", 1.1, 0.8)
	_play("earth", 1.15)
	await _wait(0.5)
	if _cut(t):
		return
	var half := 38.0 if g("earth_wide") else 26.0
	Fx.earth_wave(player.global_position + player.forward() * 1.0, player.forward(), 10.0, half)
	Sfx.play_at("quake", player.global_position, 3.0)
	Sfx.play_at("slam", player.global_position, 0.0)
	_feel(0.9, 0.0, 0.5)
	# the wave travels: foes further out are thrown a beat later
	var hits := _front(10.5, half)
	hits.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var o := player.global_position
	for e in hits:
		var d: float = e.global_position.distance_to(o)
		get_tree().create_timer(d / 22.0, false).timeout.connect(func() -> void:
			if is_instance_valid(e) and not e.dead:
				strike([e], 680.0, "launch", 2.0, o, 0.0, "crunch"))


func s_lance_tempest() -> void:
	var t := _begin("lance_tempest", 1.15, 0.8)
	_play("spin", 1.3)
	for k in 2:
		await _wait(0.3 + k * 0.1)
		if _cut(t):
			return
		Fx.sweep(player, 4.8, Color(0.8, 0.95, 1.0))
		Sfx.play_at("swing", player.global_position + Vector3(0, 1.2, 0), -2.0, 0.85)
		var hits := _around(5.0)
		var n := 0
		if g("tempest_pull"):
			n = strike(hits, 360.0, "flinch", 0.0)
			for e in hits:
				e.pull(player.global_position + (e.global_position - player.global_position).normalized() * 1.8, 10.0)
		else:
			n = strike(hits, 360.0, "stagger" if k == 0 else "knock", 4.0)
		if n > 0:
			_feel(0.4, 0.05)


func s_lance_storm() -> void:
	var at := player.cam.aim_point(20.0)
	var flat := at - player.global_position
	flat.y = 0.0
	if flat.length() > 20.0:
		at = player.global_position + flat.normalized() * 20.0
	at.y = Game.inst.world.height_at(at.x, at.z)
	var t := _begin("lance_storm", 1.0, 0.75)
	_play("cast_up", 1.0)
	Fx.rune_circle(at, 6.0, Color(0.45, 0.72, 1.0), 2.2, 1.1)
	await _wait(0.45)
	if _cut(t):
		pass
	var n := 18 if g("storm_more") else 12
	Sfx.play_at("magic", at, 0.0, 0.7)
	for i in n:
		var r := sqrt(randf()) * 6.0
		var a := randf() * TAU
		var p := at + Vector3(sin(a) * r, 0, cos(a) * r)
		p.y = Game.inst.world.height_at(p.x, p.z)
		get_tree().create_timer(0.1 + i * 1.5 / n, false).timeout.connect(func() -> void:
			Fx.falling_lance(p, Color(0.65, 0.88, 1.0), func() -> void:
				strike(_around(1.8, p), 260.0, "stagger", 2.0, p + Vector3(0, 2, 0), 0.0, "")
				Sfx.play_at("hit", p, -6.0, 1.3)
				Game.inst.shake(0.12, 0.1)))


func s_judgement() -> void:
	var at := player.cam.aim_point(20.0)
	var flat := at - player.global_position
	flat.y = 0.0
	if flat.length() > 20.0:
		at = player.global_position + flat.normalized() * 20.0
	at.y = Game.inst.world.height_at(at.x, at.z)
	var t := _begin("judgement", 1.1, 0.8)
	_play("cast_up", 0.9)
	var count := 2 if g("judge_twice") else 1
	for k in count:
		var p := at + (Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)) if k > 0 else Vector3.ZERO)
		p.y = Game.inst.world.height_at(p.x, p.z)
		Fx.rune_circle(p, 4.0, Color(1.0, 0.9, 0.55), 0.9 + k * 0.6)
		get_tree().create_timer(0.7 + k * 0.6, false).timeout.connect(func() -> void:
			Fx.pillar(p, 4.0, Color(1.0, 0.92, 0.6))
			Sfx.play_at("thunder", p, 2.0, 1.3)
			Sfx.play_at("magic", p, 2.0, 0.6)
			var hits := _around(4.0, p)
			strike(hits, 1150.0, "stun", 1.0, p, 0.0, "")
			Game.inst.shake(0.7, 0.35)
			if not hits.is_empty():
				Game.inst.hitstop(0.07))
	await _wait(0.6)


func s_valor_nova() -> void:
	var t := _begin("valor_nova", 0.95, 0.75)
	_play("nova", 1.2)
	await _wait(0.42)
	if _cut(t):
		pass
	var at := player.global_position
	Fx.nova(at, 7.0, Color(1.0, 0.85, 0.45))
	Sfx.play_at("magic", at, 3.0, 0.75)
	Sfx.play_at("wave", at, 0.0)
	var hits := _around(7.0)
	strike(hits, 460.0, "knock", 9.0, at, 0.0, "")
	player.heal(player.hp_max * (0.14 if g("nova_heal") else 0.08))
	_feel(0.6, 0.06 if not hits.is_empty() else 0.0, 0.4)


func s_iron_will() -> void:
	var t := _begin("iron_will", 0.8, 0.6)
	_play("shout", 1.4)
	await _wait(0.3)
	var dur := 12.0 if g("iron_long") else 8.0
	buffs["iron"] = now() + dur
	player.superarmor_until = now() + dur
	Sfx.play_at("ice", player.global_position, -2.0, 0.7)
	Fx.aura(player, Color(0.55, 0.75, 1.0), dur)
	Fx.ring(player.global_position + Vector3(0, 0.2, 0), 3.0, Color(0.55, 0.75, 1.0), 0.4)


func s_adrenaline_rush() -> void:
	var t := _begin("adrenaline_rush", 0.8, 0.6)
	_play("shout", 1.4)
	await _wait(0.3)
	buffs["rush"] = now() + 12.0
	Sfx.play_at("fire", player.global_position, 0.0, 1.2)
	Sfx.play_at("fire", player.global_position, -2.0)
	Fx.aura(player, Color(1.0, 0.65, 0.2), 12.0)
	Fx.ring(player.global_position + Vector3(0, 0.2, 0), 3.0, Color(1.0, 0.65, 0.2), 0.4)
	player.add_mp(60.0)


# ---- the clips each skill moves to ----------------------------------------------------------------------------------
# Names here are the Lancer's moves; MOVES maps each to a clip of the library and the part of it to play. Where a custom
# Blender clip exists (lance thrusts, the shield bash) it is used; otherwise the closest move of the pack stands in.

const MOVES := {
	"thrust_1": ["l_thrust_1", "attack2", 0.0, 0.75],
	"thrust_2": ["l_thrust_2", "slash", 0.3, 1.05],
	"thrust_3": ["l_thrust_3", "attack3", 0.85, 1.73],
	"shield_bash": ["l_shield_bash", "block", 0.0, -1.0],
	"wallop": ["l_wallop", "attack4", 0.0, -1.0],
	"backstep": ["l_backstep", "jump2", 0.0, 0.7],
	"shout": ["l_shout", "u_standing_taunt_battlecry", 0.25, 1.9],
	"throw": ["l_throw", "cast2", 0.0, -1.0],
	"chains": ["l_chains", "power_up", 0.2, 1.4],
	"lunge": ["l_lunge", "attack2", 0.05, 0.75],
	"leap_slam": ["l_leap_slam", "attack", 0.0, -1.0],
	"spring": ["l_spring", "attack2", 0.0, 0.75],
	"comet": ["u_standing_melee_run_jump_attack", "", 0.6, 3.2],
	"crouch_place": ["l_place", "crouch", 0.0, -1.0],
	"cast_up": ["l_cast", "power_up", 0.3, 1.6],
	"plant": ["l_plant", "u_standing_melee_attack_downward", 0.3, 1.8],
	"stomp": ["l_stomp", "u_standing_melee_attack_kick_ver_2", 0.0, 1.2],
	"earth": ["l_earth", "u_standing_melee_attack_downward", 0.2, 1.8],
	"spin": ["l_spin", "u_standing_melee_attack_360_high", 0.4, 2.6],
	"nova": ["l_nova", "power_up", 0.6, 2.0],
}


func _play(move: String, rate := 1.0, from_override := -1.0, to_override := -2.0) -> float:
	var m: Array = MOVES.get(move, [move, "", 0.0, -1.0])
	var clip: String = m[0]
	var from: float = m[2]
	var to: float = m[3]
	if not player.body.has_anim(clip):
		if m[1] == "":
			return 0.0
		clip = m[1]
	else:
		from = 0.0
		to = -1.0
	if from_override >= 0.0:
		from = from_override
	if to_override > -2.0:
		to = to_override
	return player.body.act(clip, rate / atk_time(), from, to)
