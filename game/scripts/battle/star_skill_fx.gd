## 星盘技能的即时绘制层。原点是受击者脚底，64 单位高。共用 PixelFxPlayer
## 的投影、飘字与回收。frame 只用于同步事件，形状和粒子按连续时间计算。
extends Node2D

signal frame_changed
signal animation_finished

const BODY := Vector2(0, -32)
# [主色，时长，生效时刻，可选的音效来源 ID]，单位为秒。每次实际命中只发一次事件。
const STYLE := {
	"fx_star_flurry": ["8ad8ff", 0.56, 0.13, "fx_double_slash"],
	"fx_star_draw": ["e2f9ff", 0.98, 0.18, "fx_sword_slash"],
	"fx_star_bash": ["8abaff", 1.03, 0.16, "fx_shield_bash"],
	"fx_star_fire": ["ff7131", 3.20, 0.32, "fx_flame_pillar"],
	"fx_star_ice": ["84e5ff", 1.75, 0.29, "fx_frost_nova"],
	"fx_star_bolt": ["90ccff", 1.86, 0.20, "fx_thunderclap"],
	"fx_star_heal": ["7fffc3", 1.54, 0.29, "fx_heal"],
	"fx_star_crescent": ["ffdb79", 0.65, 0.18, "fx_double_slash"],
	"fx_star_focus": ["ffe8a6", 1.15, 0.35, "fx_sword_slash"],
	"fx_star_leech": ["ff3552", 1.42, 0.25, "fx_scythe_reap"],
	"fx_star_break": ["ff913b", 1.83, 0.28, "fx_heavy_cleave"],
	"fx_star_sweep": ["ffbb64", 0.92, 0.22, "fx_spin_slash"],
	"fx_star_quake": ["eca05a", 2.18, 0.25, "fx_ground_slam"],
	"fx_star_stab": ["b781ff", 1.95, 0.18, "fx_shadowstep_execution"],
	"fx_star_venom": ["95e943", 0.86, 0.21, "fx_dagger_flurry"],
	"fx_star_brace": ["bfd9ff", 0.75, 0.18, "fx_thrust"],
	"fx_star_team": ["9bebff", 1.50, 0.22, "fx_spear_sweep"],
	"fx_star_ride": ["66ffca", 1.02, 0.21, "fx_sword_slash"],
	"fx_star_charge": ["68bfff", 0.79, 0.24, "fx_thrust"],
	"fx_star_pierce": ["99eaff", 0.79, 0.19, "fx_thrust"],
	"fx_star_rush": ["419cff", 1.48, 0.21, "fx_spear_sweep"],
	"fx_star_smite": ["ffdf7c", 2.30, 0.26, "fx_grand_cross"],
	"fx_star_dive": ["aff5ff", 1.69, 0.29, "fx_heavy_landing"],
	"fx_star_gust": ["a3f6ff", 1.72, 0.24, "fx_feather_burst"],
	"fx_star_meteor": ["ff862e", 3.32, 0.39, "fx_meteor"],
	"fx_star_blizzard": ["bbdfff", 1.80, 0.34, "fx_frost_nova"],
	"fx_star_light": ["fff0a3", 2.35, 0.32, "fx_grand_cross"],
	"fx_star_drain": ["e4a4ff", 1.17, 0.23, "fx_life_steal"],
	"fx_star_mass": ["ffe9a1", 2.02, 0.34, "fx_heal_aoe"],
	"fx_star_stance": ["92cdff", 0.84, 0.22],
	"fx_star_cover": ["72baff", 0.88, 0.24],
	"fx_star_wall": ["a6ceff", 0.85, 0.17],
	"fx_star_volley": ["aaff90", 0.55, 0.18],
	"fx_star_trap": ["ccd9e9", 0.82, 0.20],
	"fx_star_mark": ["88ec90", 0.85, 0.30],
	"fx_star_cleanse": ["fff4c9", 1.05, 0.29],
	"fx_star_wind": ["72f5c0", 0.82, 0.23],
	"fx_star_blink": ["ffe39d", 0.56, 0.12],
	"fx_star_fury": ["ff492e", 0.95, 0.20],
	"fx_star_roar": ["ffa24b", 0.78, 0.15],
	"fx_star_hide": ["b080fc", 0.92, 0.26],
	"fx_star_hold": ["a8c7de", 0.93, 0.23],
	"fx_star_retreat": ["e6c096", 0.63, 0.16],
	"fx_star_train": ["88f8dd", 1.00, 0.31],
	"fx_star_oath": ["ffde89", 0.93, 0.28],
	"fx_star_march": ["ffca58", 0.89, 0.23],
	"fx_star_rescue": ["d3faff", 1.03, 0.24],
	"fx_star_snipe": ["ffb54b", 0.74, 0.29],
	"fx_star_sunder": ["ff942d", 0.66, 0.18],
	"fx_star_watch": ["ffca5d", 0.90, 0.23],
	"fx_star_missile": ["c78eff", 0.76, 0.29],
	"fx_star_seal": ["bd83fb", 0.94, 0.38],
	"fx_star_barrier": ["fff0ae", 0.95, 0.25],
	"fx_star_prayer": ["fff2bc", 1.16, 0.37],
}

const DIRECTIONAL := [
	"fx_star_volley", "fx_star_sunder", "fx_star_missile",
	"fx_star_flurry", "fx_star_draw", "fx_star_bash", "fx_star_fire", "fx_star_ice",
	"fx_star_crescent", "fx_star_focus", "fx_star_leech", "fx_star_break", "fx_star_sweep",
	"fx_star_stab", "fx_star_venom", "fx_star_brace", "fx_star_team", "fx_star_ride",
	"fx_star_charge", "fx_star_pierce", "fx_star_rush", "fx_star_smite", "fx_star_dive",
	"fx_star_gust", "fx_star_meteor", "fx_star_light", "fx_star_drain",
]

var strike_index := 0
var drain_source := &""
var source_offset := Vector2.ZERO
var frame := 0
var _id: String
var _color: Color
var _elapsed := 0.0
var _duration: float
var _cue: float
var _flip: bool


static func describe(skill: Dictionary) -> Dictionary:
	var id := String(skill.get("effectId", ""))
	if not STYLE.has(id):
		return {}
	var style: Array = STYLE[id]
	var kind := String(skill.type) if skill.type in [&"damage", &"heal"] else "status"
	return {
		ok = true, script_fx = id, fps = 100.0, frame_count = roundi(style[1] * 100),
		events = [{type = kind, frame = roundi(style[2] * 100)}],
		directional = id in DIRECTIONAL,
		sound_id = style[3] if style.size() > 3 else "",
	}


func _init(id: String, flip: bool) -> void:
	_id = id
	_flip = flip
	var style: Array = STYLE[id]
	_color = Color.from_string(style[0], Color.WHITE)
	_duration = style[1]
	_cue = style[2]


## 战棋在同一帧派发所有命中，沉浸舞台已逐击排好时间。
func delay_strike() -> void:
	_elapsed = -minf(0.4, strike_index * 0.09)


func _process(delta: float) -> void:
	_elapsed = minf(_duration, _elapsed + delta)
	if _elapsed < 0.0:
		return
	frame = floori(_elapsed * 100.0)
	frame_changed.emit()
	queue_redraw()
	if _elapsed >= _duration:
		set_process(false)
		animation_finished.emit()


func _draw() -> void:
	if _flip:
		draw_set_transform(Vector2.ZERO, 0, Vector2(-1, 1))
	var t := _elapsed / _duration
	var rise := smoothstep(0.0, _cue, _elapsed)
	var tail := clampf((_elapsed - _cue) / (_duration - _cue), 0.0, 1.0)
	var c := Color(_color, smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.62, 1.0, t)))
	if t <= 0.0 or t >= 1.0:
		return
	match _id:
		"fx_star_flurry", "fx_star_draw", "fx_star_crescent", "fx_star_focus", "fx_star_ride", "fx_star_leech", "fx_star_stab", "fx_star_venom":
			_slash(rise, tail, c)
		"fx_star_bash", "fx_star_break", "fx_star_sweep", "fx_star_quake":
			_heavy(rise, tail, c)
		"fx_star_brace", "fx_star_team", "fx_star_charge", "fx_star_pierce", "fx_star_rush", "fx_star_smite":
			_lance(rise, tail, c)
		"fx_star_dive", "fx_star_gust":
			_feathers(rise, tail, c)
		"fx_star_fire", "fx_star_meteor":
			_flames(rise, tail, c)
		"fx_star_ice", "fx_star_blizzard":
			_frost(t, rise, tail, c)
		"fx_star_bolt":
			_lightning(rise, tail, c)
		"fx_star_heal", "fx_star_mass":
			_recovery(t, rise, tail, c)
		"fx_star_light", "fx_star_drain":
			_radiance(rise, tail, c)
		"fx_star_stance", "fx_star_cover":
			_ring(Vector2(0, -3), 26 - 7 * rise, 0.26, c)
			for i in 3:
				var a := TAU * (t * 0.64 + i / 3.0)
				var p := BODY + Vector2(23 * cos(a), 7 * sin(a) + 12 * (1 - rise))
				if _id == "fx_star_cover":
					_shield(p, 0.55 + 0.16 * sin(a), c)
				else:
					_blade(p, Vector2.from_angle(a - 1.3), 19, c)
		"fx_star_wall", "fx_star_hold":
			var wall := _id == "fx_star_wall"
			for i in range(-3, 4):
				var h := (43.0 if wall else 22.0) - absi(i) * 3
				var base := Vector2(i * 8, -3 - i * i * 0.75)
				var p := base - Vector2(0, h * rise)
				draw_rect(Rect2(p - Vector2(3, 0), Vector2(7, h * rise)), Color(c.darkened(0.55), c.a * 0.78))
				draw_line(p, base, c, 1)
				if wall:
					_blade(p, Vector2.UP, 9 * rise, c)
				else:
					draw_line(p - Vector2(3, 0), p + Vector2(4, 0), c, 3)
			_sparks(Vector2.ZERO, tail, c, 12)
		"fx_star_volley", "fx_star_sunder", "fx_star_missile":
			_projectile(rise, tail, c)
		"fx_star_trap", "fx_star_watch":
			_ring(Vector2(0, -4), 24 - 6 * rise, 0.26, c)
			for side in [-1, 1]:
				for i in 6:
					var p := Vector2(side * (5 + 19 * (1 - rise)), -4)
					if _id == "fx_star_trap":
						p.x += side * i * 3
						_blade(p, Vector2(-side * rise, -1).normalized(), 14 * rise, c)
					else:
						p += Vector2(side * (i * 4 - 11), -i * 4 * rise)
						_ring(p, 3.5, 0.75 if i % 2 else 1.2, c)
			_sparks(Vector2(0, -9), tail, c, 10)
		"fx_star_mark", "fx_star_snipe":
			var r := 38 - 23 * rise + 5 * tail
			for i in 4:
				var a := i * PI / 2 + (1.0 - rise) * PI / 3
				draw_arc(BODY, r, a - 0.48, a + 0.48, 10, c, 2)
				draw_line(BODY + Vector2.from_angle(a) * (r - 4), BODY + Vector2.from_angle(a) * (r + 5), c, 2)
			if _id == "fx_star_snipe":
				_sparks(BODY, tail, c, 12)
			else:
				_star(BODY, 4 * rise, c)
		"fx_star_cleanse", "fx_star_oath", "fx_star_prayer":
			_light(t, rise, tail, c)
		"fx_star_wind", "fx_star_blink", "fx_star_roar", "fx_star_march":
			_waves(t, rise, c)
		"fx_star_fury", "fx_star_hide", "fx_star_retreat":
			_plumes(t, c)
		"fx_star_train":
			var book := Vector2(0, -50 - rise * 20)
			for side in [-1, 1]:
				var width := Vector2(side * 14 * rise, -5)
				var edge := Vector2(0, 10)
				draw_colored_polygon([book, book + width, book + width + edge, book + edge], Color(c, c.a * 0.66))
				draw_line(book + edge, book + edge + width, c, 2)
				for i in 3:
					var p := book + Vector2(0, i * 3)
					draw_line(p + width * 0.15, p + width * 0.85, Color(Color.WHITE, c.a))
			_motes(t, c)
		"fx_star_rescue":
			for side in [-1, 1]:
				for i in 7:
					var root := BODY + Vector2(side * 8, 6 + i * 2)
					var dir := Vector2(side * (0.2 + rise), -1.6 + i * 0.23).normalized()
					_blade(root, dir, (46 - i * 4) * rise, c)
			_motes(t, c)
		"fx_star_seal", "fx_star_barrier":
			var seal := _id == "fx_star_seal"
			var radius := (26.0 if seal else 37.0) * rise
			var center := BODY + Vector2(0, -22 * (1 - rise))
			_ring(center, radius, 1, c)
			for i in 6:
				var a := TAU * i / 6.0 + t * (1.5 if seal else -0.45)
				var p := center + Vector2.from_angle(a) * radius
				var q := center + Vector2.from_angle(a + PI / 3) * radius
				if seal:
					draw_line(p, center + Vector2.from_angle(a + TAU / 3) * radius, c, 2)
				else:
					draw_colored_polygon([p, q, center], Color(c, c.a * (0.09 + i * 0.025)))
					draw_line(p, q, c, 1)
					draw_line(p, p.lerp(center, 0.26), c, 1)
				_star(p, 3, c)
			if seal:
				draw_line(center - Vector2(10, 0), center + Vector2(10, 0), c, 3)


func _projectile(rise: float, tail: float, c: Color) -> void:
	var missile := _id == "fx_star_missile"
	var dir := Vector2(1, 0.55 if _id == "fx_star_volley" else 0.0).normalized()
	var head := BODY - dir * (1 - rise) * 88
	if tail < 0.4:
		var trail := Color(c, c.a * (1 - tail * 2.5))
		if missile:
			for i in 13:
				var u := maxf(0, rise - 0.025 * i)
				var p := BODY + Vector2((u - 1) * 88, sin(u * TAU) * 10)
				draw_circle(p, 7 - i * 0.5, Color(trail, trail.a * (1.0 - i / 13.0)))
			_star(head + Vector2(0, sin(rise * TAU) * 10), 9, trail)
		else:
			draw_line(head - dir * 47, head, trail, 2)
			_blade(head - dir * 14, dir, 14, trail)
			if _id == "fx_star_sunder":
				for side in [-1, 1]:
					_shield(BODY + Vector2(side * (5 + tail * 30), 0), 0.65, trail)
	_sparks(BODY, tail, c, 15)


func _light(t: float, rise: float, tail: float, c: Color) -> void:
	var r := 20.0 * rise
	if _id == "fx_star_prayer":
		r *= 1.8
		_ring(Vector2(0, -3), r * 0.76, 0.3, c)
		for i in 8:
			var a := t + TAU * i / 8
			_star(Vector2(cos(a) * r, -3 + sin(a) * r * 0.3), 4, c)
	elif _id == "fx_star_oath":
		_shield(BODY, rise * 1.35, c)
	else:
		_ring(Vector2(0, -65 * tail), r, 0.3, c)
	_ring(Vector2(0, -3), r, 0.3, c)
	for i in range(-3, 4):
		var p := Vector2(i * r * 0.27, 0)
		draw_line(p, p * 1.35 + Vector2(0, -98), Color(c, 0.18 * c.a), 5)
	_motes(t, c)


func _waves(t: float, rise: float, c: Color) -> void:
	for i in 3:
		var u := clampf((t - i * 0.13) * 1.35, 0, 1)
		if u <= 0 or u >= 1:
			continue
		var ink := Color(c, c.a * (1.0 - u))
		match _id:
			"fx_star_wind":
				for j in 16:
					var a := TAU * (u * 1.8 + j / 28.0)
					var p := Vector2(cos(a) * 23, -u * 56 + sin(a) * 6 + j * 0.5)
					draw_rect(Rect2(p, Vector2(4, 2)), ink)
				_star(Vector2(cos(TAU * u * 1.8) * 23, -u * 56), 3, ink)
			"fx_star_roar":
				_ring(BODY, 6 + 39 * u, 0.88, ink)
				_sparks(BODY, u, ink, 10)
			"fx_star_blink":
				_ring(Vector2(0, -2), 8 + u * 35, 0.25, ink)
				draw_line(Vector2(-42, -16 * i), Vector2(26 * rise, -16 * i), ink, 2)
			"fx_star_march":
				var p := Vector2(0, -u * 58)
				for side in [-1, 1]:
					draw_line(p, p + Vector2(side * 14, 7), ink, 3)
				_ring(Vector2.ZERO, 10 + u * 31, 0.26, ink)


func _plumes(t: float, c: Color) -> void:
	for i in 22:
		var u := fposmod(t + i * 0.38197, 1.0)
		var side := sin(i * 2.4)
		var p := Vector2(side * 18, -u * 48)
		var ink := Color(c, c.a * sin(PI * u))
		match _id:
			"fx_star_fury":
				p.x += 4 * sin(9 * u + i)
				_blade(p, Vector2(side * 0.3, -1), 12 + 12 * u, ink)
			"fx_star_retreat":
				p = Vector2(side * 10 - u * 37, -u * 10)
				draw_circle(p, 1 + u * 6, Color(ink, ink.a * 0.46))
				draw_line(p, p + Vector2(9, 0), ink)
			"fx_star_hide":
				p.x *= 1.5 - u * 0.7
				draw_circle(p, 6 + u * 9, Color(c.darkened(0.64), ink.a * 0.5))
				_star(p, 2, ink)


func _motes(t: float, c: Color) -> void:
	for i in 14:
		var u := fposmod(t + i * 0.382, 1.0)
		_star(Vector2(sin(i * 9.7 + t) * 22, -u * 74), sin(u * PI) * 3.5, c)


func _sparks(p: Vector2, u: float, c: Color, count: int) -> void:
	if u <= 0 or u >= 1:
		return
	for i in count:
		var dir := Vector2.from_angle(TAU * i / count + 0.2)
		var tip := p + dir * (6 + (1 - pow(1 - u, 3)) * (19 + i % 3 * 6))
		draw_line(tip, tip - dir * (1 - u) * 11, Color(c, c.a * (1 - u)), 2)
	_star(p, 11 * (1 - u), c)


func _star(p: Vector2, r: float, c: Color) -> void:
	draw_line(p - Vector2(r, 0), p + Vector2(r, 0), c, 2)
	draw_line(p - Vector2(0, r), p + Vector2(0, r), c, 2)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(Color.WHITE, c.a))


func _ring(p: Vector2, r: float, aspect: float, c: Color) -> void:
	var points := PackedVector2Array()
	for i in 33:
		points.append(p + Vector2.from_angle(TAU * i / 32) * Vector2(r, r * aspect))
	draw_polyline(points, c, 1.5)


func _blade(p: Vector2, dir: Vector2, length: float, c: Color) -> void:
	if length < 0.1:
		return
	var edge := dir.orthogonal() * 3.0
	var tip := p + dir * length
	draw_colored_polygon([p - edge, tip, p + edge], c)
	draw_line(p, tip, Color(Color.WHITE, c.a))


func _shield(p: Vector2, size: float, c: Color) -> void:
	if size < 0.01:
		return
	var points := PackedVector2Array()
	for offset in [Vector2(-11, -10), Vector2(0, -14), Vector2(11, -10), Vector2(9, 5), Vector2(0, 14), Vector2(-9, 5)]:
		points.append(p + offset * size)
	draw_colored_polygon(points, Color(c.darkened(0.5), c.a * 0.74))
	points.append(points[0])
	draw_polyline(points, c, 2)
	_star(p, size * 6, c)


# 亮芯与半透明外沿共用同一条轨迹，尾端逐渐收尖。
func _ray(a: Vector2, b: Vector2, width: float, c: Color) -> void:
	draw_line(a, b, Color(c, c.a * 0.18), width * 2.4)
	draw_line(a, b, c, width)
	draw_line(a, b, Color(Color.WHITE, c.a * 0.88), maxf(1, width * 0.32))


func _arc(p: Vector2, radius: float, angle: float, span: float, aspect: float, width: float, c: Color) -> void:
	var axes := Vector2(radius, radius * aspect)
	var prev := p + Vector2.from_angle(angle) * axes
	for i in range(1, 25):
		var next := p + Vector2.from_angle(angle + span * i / 24.0) * axes
		_ray(prev, next, 0.6 + width * sin(PI * (i - 0.5) / 24.0), c)
		prev = next


func _slash(rise: float, tail: float, c: Color) -> void:
	var side := 1.0 if strike_index % 2 == 0 else -1.0
	var dir := Vector2(1, -0.94 * side).normalized()
	var stroke := Color(c, c.a * (1 - smoothstep(0.1, 0.64, tail)))
	match _id:
		"fx_star_draw":
			var tip := BODY + Vector2(56 * (rise - 1 + minf(1, tail * 7)), 0)
			_ray(BODY + Vector2.LEFT * 58, tip, 2, stroke)
			_star(tip, 6 + 7 * rise, stroke)
		"fx_star_crescent", "fx_star_leech", "fx_star_ride":
			var heavy := _id == "fx_star_leech"
			var center := BODY + Vector2(-18 + 31 * (rise + tail) - 30, 0)
			var ratio := 0.52 if _id == "fx_star_ride" else 1.0
			var a := side * (rise - 1.0 + tail) * 1.6
			_arc(center, 32, a - 1.45, 2.9, ratio, 9 if heavy else 5, stroke)
			_arc(center, 25, a - 1, 2, ratio, 1, stroke)
			if heavy:
				_return_flow(tail, c)
			elif _id == "fx_star_ride":
				_sparks(Vector2(0, -3), tail, c, 8)
		"fx_star_focus":
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6 + rise)
				_blade(BODY + d * (52 - 50 * rise), -d, 14 * (1 - rise), c)
			_ray(BODY + Vector2.UP * 48, BODY + Vector2.DOWN * (80 * rise - 48), 6, stroke)
		"fx_star_stab":
			var tip := BODY + Vector2.RIGHT * (rise - 1) * 46
			_blade(tip - Vector2(33, 3), Vector2(1, 0.09), 38, stroke)
			_arc(tip, 16, -0.7 + tail, 2.7, 1.0, 3, stroke)
		"fx_star_venom":
			_ray(BODY - dir * 30, BODY + dir * (54 * rise - 30), 4, stroke)
			for i in 9:
				var u := fposmod(tail + i * 0.16, 1.0)
				var p := BODY + Vector2(sin(i * 5.3 + u) * 16, 12 - u * 40)
				draw_arc(p, 1 + i % 4, 0, TAU, 12, Color(c, c.a * sin(u * PI) * rise), 1.5)
		"fx_star_flurry":
			var tip := BODY + dir * (rise - 1 + minf(1, tail * 5)) * 37
			_ray(tip - dir * 48, tip, 4, stroke)
			_ray(tip - dir * 31 + Vector2.DOWN * 6, tip + Vector2.DOWN * 6, 1.2, stroke)
	_sparks(BODY, minf(1, tail * 1.5), c, 10)


func _heavy(rise: float, tail: float, c: Color) -> void:
	var impact := minf(1, tail * 2)
	var flash := Color(c, c.a * (1 - impact))
	match _id:
		"fx_star_bash":
			_shield(BODY + Vector2.LEFT * (1 - rise) * 32, 1.65, flash)
			_arc(BODY, 9 + tail * 32, -1.4, 2.8, 1.15, 4, c)
		"fx_star_sweep":
			for i in 2:
				_arc(BODY, 29 + 17 * rise, PI * (i + 1.7 * (rise + tail)), 2.9, 0.44, 6, c)
			_ring(Vector2(0, -2), 44 * rise, 0.21, flash)
		"fx_star_break":
			_shield(BODY, 1.6, flash)
			var tip := BODY + Vector2(30, 45) * (rise - 1 + impact)
			_ray(tip - Vector2(22, 33), tip, 8, flash)
			for i in 9:
				var d := Vector2.from_angle(TAU * i / 9)
				var p := BODY + d * 35 * impact + Vector2.DOWN * 32 * impact * impact
				_blade(p, d.rotated(5 * impact), 9 * (1 - impact) * rise, flash)
		"fx_star_quake":
			_ray(Vector2(0, -70), Vector2(0, -70 * (1 - rise)), 5, flash)
			_crater(tail, c)
	_sparks(Vector2.ZERO if _id == "fx_star_quake" else BODY, tail, c, 14)


func _crater(tail: float, c: Color) -> void:
	if tail <= 0:
		return
	var radius := 51 * (1.0 - pow(1 - tail, 5))
	_ring(Vector2.ZERO, radius, 0.32, Color(c, c.a * (1 - tail)))
	for i in 11:
		var d := Vector2.from_angle(i * 2.4) * Vector2(1, 0.34)
		var end := d * radius
		var mid := end * 0.55 + d.orthogonal() * sin(i * 13.0) * 5
		draw_polyline([Vector2.ZERO, mid, end], c, 1.5)
		var h := maxf(0, sin(minf(1, tail * 1.6) * PI)) * (16 + i % 5 * 5)
		var p := end - Vector2(0, h)
		draw_rect(Rect2(p, Vector2(4, 4)), c.darkened(0.45))
		draw_line(p, p + Vector2(4, 0), c, 1)


func _lance(rise: float, tail: float, c: Color) -> void:
	var stroke := Color(c, c.a * (1 - smoothstep(0.15, 0.72, tail)))
	var tip := BODY + Vector2(60 * (rise - 1), 0)
	match _id:
		"fx_star_brace":
			for i in range(-1, 2):
				var d := Vector2(1, -0.36 + i * 0.19).normalized()
				var p := tip + Vector2(0, 8 * i)
				_ray(p - d * 55, p, 2, stroke)
				_blade(p - d * 8, d, 16, stroke)
		"fx_star_team":
			for side in [-1, 1]:
				var d := Vector2(side, -0.28).normalized()
				var p := BODY - d * (1 - rise) * 48
				_ray(p - d * 42, p, 3, stroke)
				_blade(p - d * 8, d, 17, stroke)
		"fx_star_pierce":
			tip.x += 65 * minf(1.0, tail * 4)
			_ray(BODY + Vector2.LEFT * 68, tip, 4, stroke)
			_blade(tip - Vector2(10, 0), Vector2.RIGHT, 20, stroke)
			_ring(BODY, 5 + tail * 22, 1.3, stroke)
		"fx_star_charge":
			for i in range(-2, 3):
				_ray(tip - Vector2(43 - abs(i) * 4, 10 * i), tip, 2, stroke)
			_blade(tip - Vector2(24, 0), Vector2.RIGHT, 30, stroke)
		"fx_star_rush":
			_ray(tip - Vector2(0, 30), tip + Vector2(0, 30), 4, stroke)
			for i in 3:
				_arc(tip, 13 + i * 8 + tail * 22, -1.12, 2.24, 1.25, 3, stroke)
		"fx_star_smite":
			_ray(tip - Vector2(52, 0), tip, 5, stroke)
			_cross(BODY, 32 * rise, c)
	_sparks(BODY, minf(1, tail * 2), c, 12)


func _feathers(rise: float, tail: float, c: Color) -> void:
	var dive := _id == "fx_star_dive"
	var center := Vector2(0, -5) if dive else BODY
	if dive:
		var d := Vector2(43, 86)
		_ray(center - d, center - d * (1 - rise), 6, Color(c, c.a * (1 - smoothstep(0, 0.3, tail))))
		_ring(center, 36 * rise, 0.24, c)
	else:
		for i in 3:
			_arc(BODY - Vector2(42 - 36 * (rise + tail) + i * 8, 0), 26, -1.3, 2.6, 1, 3, c)
	for i in 14:
		var d := Vector2.from_angle(-PI + PI * i / 13 if dive else -1.1 + i * 0.17)
		var p := center + d * (1 - pow(1 - tail, 3)) * (22 + i % 5 * 7)
		p.y += tail * tail * 14
		var axis := d.rotated(sin(i + tail * 6) * 0.8)
		_blade(p, axis, 11 * rise, c)
		draw_line(p, p - axis * 5, Color(Color.WHITE, c.a))


func _orb(p: Vector2, radius: float, c: Color) -> void:
	draw_circle(p, radius * 2.0, Color(c, c.a * 0.12))
	draw_circle(p, radius * 1.4, Color(c, c.a * 0.28))
	draw_circle(p, radius, c)
	draw_circle(p, radius * 0.6, Color(Color.WHITE, c.a))


func _flames(rise: float, tail: float, c: Color) -> void:
	var meteor := _id == "fx_star_meteor"
	var impact := Vector2(0, -5) if meteor else BODY
	var dist := Vector2(51, 99) if meteor else Vector2(80, 10)
	var r := 13.0 if meteor else 8.0
	var flash := minf(1.0, tail * 4)
	var p := impact - dist * (1 - rise)
	for i in 8:
		var q := p - dist.normalized() * i * 5
		_orb(q, r * (1 - i / 8.0), Color(c, c.a * (1 - flash) * (1 - i / 8.0)))
	if meteor:
		_crater(tail, c)
	else:
		_ring(BODY, 7 + 27 * flash, 1.0, Color(c, c.a * (1 - flash)))
	if tail <= 0:
		return
	_sparks(impact, flash, c, 15)
	for i in 22:
		var u := fposmod(tail * 2.0 + i * 0.38197, 1.0)
		var x := sin(i * 17.0) * (35 if meteor else 16) * (1.0 - u * 0.55)
		var base := impact + Vector2(x + sin(i + u * 7) * 3, -u * (35 + i % 5 * 6))
		var hot := c.lerp(Color("fff09c", c.a), 1.0 - u)
		hot.a *= sin(u * PI) * (1 - tail)
		_blade(base, Vector2.UP.rotated(0.3 * sin(u * TAU + i)), (21 - u * 16) * flash, hot)
		draw_rect(Rect2(base - Vector2(0, 13), Vector2(2, 2)), hot)


func _frost(t: float, rise: float, tail: float, c: Color) -> void:
	if _id == "fx_star_ice":
		var dir := Vector2(1, 0.33).normalized()
		var tip := BODY - dir * 72 * (1 - rise)
		var ice := Color(c, c.a * (1 - smoothstep(0.02, 0.32, tail)))
		for i in range(-1, 2):
			_blade(tip - dir * 28 + Vector2(0, i * 4), dir, 33 - absi(i) * 7, ice)
		for i in 11:
			var d := Vector2.from_angle(i * 2.4)
			var shard := BODY + d * minf(1, tail * 4) * (10 + i % 4 * 5)
			shard.y = minf(0, shard.y + tail * tail * 67)
			_blade(shard, d.rotated(tail * 4), (1 - tail) * 9 * rise, c)
	else:
		for i in 3:
			var center := BODY + Vector2(0, i * 16 - 12)
			_arc(center, 41 * rise, t * TAU * 2.0 + i * 1.9, 3.6, 0.25, 2.5, c)
		for i in 32:
			var u := fposmod(t * 2.1 + i * 0.382, 1.0)
			var p := Vector2(sin(i * 3.4) * 36 + 16 * (u - 0.5), -93 + u * 97)
			_star(p, 1 + i % 3, Color(c, c.a * sin(u * PI)))
	_ring(Vector2(0, -2), 26 * rise, 0.28, c)
	for i in range(-3, 4):
		_blade(Vector2(i * 7, 0), Vector2(i * 0.13, -1), (11 + i % 2 * 5) * rise, c)


func _lightning(rise: float, tail: float, c: Color) -> void:
	var flicker := floori(_elapsed * 17.0)
	var pulse := 0.6 + 0.4 * cos(tail * 19)
	var bolt := Color(c, c.a * pulse * (1.0 - tail))
	var prev := Vector2(0, -106)
	for i in range(1, 11):
		var x := 0.0 if i == 10 else sin(i * 23.1 + flicker * 5.3) * 11.0
		var p := Vector2(x, -106 + 74 * rise * i / 10)
		_ray(prev, p, 4.0 if tail < 0.2 else 2.0, bolt)
		if i in [4, 7]:
			var d := Vector2(signf(x) * 19, 15)
			_ray(p, p + d, 1.5, bolt)
			_ray(p + d, p + d + Vector2(-4, 12), 1.0, bolt)
		prev = p
	_sparks(BODY, tail, c, 13)
	_ring(Vector2.ZERO, 26 * rise, 0.29, bolt)


func _cross(p: Vector2, r: float, c: Color) -> void:
	_ray(p - Vector2(0, r * 1.3), p + Vector2(0, r), 4, c)
	_ray(p - Vector2(r * 0.75, 0), p + Vector2(r * 0.75, 0), 4, c)
	_orb(p, 5, c)


func _recovery(t: float, rise: float, tail: float, c: Color) -> void:
	var mass := _id == "fx_star_mass"
	var r := 39 if mass else 22
	for i in 2:
		_ring(Vector2(0, -3 - i * 4), (r - i * 7) * rise * (1 + 0.23 * tail), 0.26, c)
	_cross(BODY - Vector2(0, 10 * tail), (17 if mass else 11) * rise, c)
	_motes(t, c)
	if mass:
		for i in range(-3, 4):
			var p := Vector2(i * 9, -3)
			draw_line(p, p * 0.54 - Vector2(0, 97), Color(c, c.a * 0.22), 7)
		for i in 12:
			var u := fposmod(t + i / 12.0, 1.0)
			var a := i * 2.4 + t * 4
			var petal := Vector2(cos(a) * r, -u * 68 + sin(a) * 5)
			_blade(petal, Vector2.from_angle(a), 7 * sin(u * PI), Color("adffcb", c.a))


func _radiance(rise: float, tail: float, c: Color) -> void:
	if _id == "fx_star_light":
		var p := BODY - Vector2(71, -12) * (1 - rise)
		_orb(p, 8 * (1 - tail), c)
		_ring(BODY, 27 * rise, 1.0, c)
		for i in 8:
			_star(BODY + Vector2.from_angle(i * TAU / 8 + tail) * 27 * rise, 3, c)
		_cross(BODY, 22 * rise, c)
		_sparks(BODY, tail, c, 12)
	else:
		for i in 3:
			_arc(BODY, 29 - 19 * rise, i * TAU / 3 + rise * PI + tail * 3, 1.8, 1, 3, c)
		_orb(BODY, 8 * rise * (1 - tail), c)
		_return_flow(tail, c)


# 跟随施术者的当前投影。仅实际恢复生命才显示回流，镜像时转回局部坐标。
func _return_flow(tail: float, c: Color) -> void:
	if tail <= 0 or source_offset == Vector2.ZERO:
		return
	var delta := source_offset * Vector2(-1 if _flip else 1, 1)
	for i in 8:
		var u := clampf(tail * 1.62 - 0.045 * i, 0, 1)
		if u <= 0 or u >= 1:
			continue
		var p := BODY + delta * u + Vector2(0, sin(PI * u) * (-25 + i * 5))
		var ink := c.lerp(Color("ffe9a3", c.a), u) if _id == "fx_star_drain" else c
		_orb(p, 2.6 + sin(u * PI), ink)
