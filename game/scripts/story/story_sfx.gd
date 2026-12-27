## 章回音效与当前台词同寿命，独立于配音队列和自动推进计时。
extends AudioStreamPlayer

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
## 剧本仅可选已登记的音效。每项为相对路径、音量 dB、音高倍率。
const CUES := {
	"sfx_alarm_bell": ["story/sfx_alarm.wav", -5, 1.0],
	"sfx_distant_alarm_fire": ["story/sfx_alarm.wav", -12, 0.88],
	"sfx_street_fire_knocks": ["story/sfx_street.wav", -6, 1.0],
	"sfx_fire_burst": ["story/sfx_fire.wav", -7, 1.0],
	"sfx_bridge_collapse": ["story/sfx_bridge.wav", -6, 1.0],
	"sfx_door_collapse": ["story/sfx_wood.wav", -7, 1.0],
	"sfx_arrow_flyby": ["combat/sfx_bow_release.mp3", -7, 1.0],
	"sfx_whistle_long": ["story/sfx_whistle.wav", -10, 1.0],
	"sfx_whistle_break": ["story/sfx_whistle_break.wav", -10, 0.86],
	"sfx_whistle_pair": ["story/sfx_whistle_pair.wav", -10, 1.0],
	"sfx_whistle_repeat": ["story/sfx_whistle_repeat.wav", -10, 1.0],
	"sfx_whistle_signal": ["story/sfx_whistle_signal.wav", -10, 1.0],
	"sfx_trough_bell": ["story/sfx_bell.wav", -6, 1.0],
	"sfx_box_tap": ["story/sfx_tap.wav", -5, 1.0],
	"sfx_chest_open": ["tactics/sfx_chest.wav", -9, 0.96],
	"sfx_coin_bag": ["tactics/sfx_coin.wav", -6, 0.87],
	"sfx_beads_tighten": ["story/sfx_beads.wav", -6, 1.0],
	"sfx_rosary_snap": ["story/sfx_beads.wav", -5, 1.25],
	"sfx_lockpick": ["story/sfx_lock.wav", -5, 1.0],
	"sfx_gate_slam": ["story/sfx_gate.wav", -7, 1.18],
	"sfx_heavy_gate_drop": ["story/sfx_gate.wav", -6, 0.9],
	"sfx_metal_jam": ["story/sfx_visor.wav", -5, 0.67],
	"sfx_wind_dust": ["story/sfx_wind.wav", -7, 1.0],
	"sfx_wind_snow": ["story/sfx_wind.wav", -9, 0.85],
	"sfx_rain_ambient": ["story/sfx_rain.wav", -5, 1.0],
	"sfx_campfire_loop": ["story/sfx_campfire.wav", -4, 1.0],
	"sfx_paper_storm": ["story/sfx_paper.wav", -8, 1.0],
	"sfx_wagon_wheels_night": ["story/sfx_wheels.wav", -8, 1.0],
	"sfx_horse_gallop": ["story/sfx_hooves.wav", -8, 1.15],
	"sfx_horse_charge": ["story/sfx_hooves.wav", -6, 1.05],
	"sfx_heavy_cavalry": ["story/sfx_hooves.wav", -6, 0.87],
	"sfx_iron_march": ["story/sfx_march.wav", -7, 1.0],
	"sfx_war_clash_massive": ["story/sfx_battle.wav", -7, 1.0],
	"sfx_war_drum": ["story/sfx_drums.wav", -10, 0.92],
	"sfx_war_horn": ["story/sfx_horn.wav", -9, 1.0],
	"sfx_holy_horn": ["story/sfx_horn.wav", -9, 1.14],
	"sfx_war_horn_holy": ["story/sfx_horn.wav", -9, 1.14],
	"sfx_imperial_horn": ["story/sfx_horn.wav", -9, 0.83],
	"sfx_holy_choir_ominous": ["story/sfx_ominous.wav", -9, 1.0],
	"sfx_holy_bell": ["story/sfx_bell.wav", -6, 0.52],
	"sfx_visor_close": ["story/sfx_visor.wav", -6, 1.0],
	"sfx_iron_drop": ["story/sfx_drop.wav", -7, 1.12],
	"sfx_weapon_drop": ["story/sfx_drop.wav", -7, 0.78],
	"sfx_spear_drop": ["story/sfx_drop.wav", -7, 0.96],
	"sfx_chain_break": ["story/sfx_clash.wav", -7, 1.16],
	"sfx_blade_draw": ["story/sfx_draw.wav", -8, 1.0],
	"sfx_sword_half_draw": ["story/sfx_draw.wav", -10, 1.14],
	"sfx_sword_sheathe": ["story/sfx_draw.wav", -9, 0.83],
	"sfx_scabbard_tap": ["story/sfx_knock.wav", -9, 0.92],
	"sfx_sword_clash": ["story/sfx_clash.wav", -7, 1.0],
	"sfx_heavy_sword_clash": ["story/sfx_clash.wav", -6, 0.75],
	"sfx_blade_slash": ["combat/sfx_sword_swing.ogg", -8, 1.0],
	"sfx_execution_slash": ["combat/sfx_hit_blade.mp3", -7, 0.93],
	"sfx_blade_pierce": ["combat/sfx_hit_pierce.mp3", -7, 1.0],
	"sfx_sword_pierce": ["combat/sfx_hit_pierce.mp3", -7, 0.91],
	"sfx_sword_plant_earth": ["combat/sfx_hit_pierce.mp3", -10, 0.76],
	"sfx_lance_ready": ["combat/sfx_lance_swing.mp3", -8, 1.0],
	"sfx_axe_slam": ["combat/sfx_hit_blunt.mp3", -7, 0.78],
	"sfx_shield_bash": ["tactics/sfx_shield.wav", -7, 0.88],
	"sfx_heavy_punch": ["combat/sfx_hit_blunt.mp3", -7, 0.93],
	"sfx_punch_hit": ["combat/sfx_hit_blunt.mp3", -7, 1.0],
	"sfx_leyline_surge": ["ley/sfx_ley_well_pulse.mp3", -8, 1.0],
	"sfx_scroll_resonance": ["ley/sfx_ley_resonance.mp3", -8, 1.0],
	"sfx_four_scrolls_resonate": ["ley/sfx_ley_resonance.mp3", -6, 0.82],
	"sfx_wind_magic": ["combat/sfx_skill_wind.ogg", -8, 1.0],
	"sfx_crystal_extract": ["ley/sfx_source_scar_drain.mp3", -8, 1.0],
	"sfx_crystal_beam": ["combat/sfx_skill_light.ogg", -8, 1.0],
	"sfx_crystal_overload": ["ley/sfx_seal_weaken.ogg", -7, 1.0],
	"sfx_crystal_shatter": ["story/sfx_crack.wav", -8, 1.32],
	"sfx_crystal_shatter_resonance": ["story/sfx_crack.wav", -7, 1.16],
	"sfx_petrify_wave": ["story/sfx_crack.wav", -6, 1.0],
	"sfx_stone_crumble": ["ley/sfx_graytide_crack.ogg", -7, 1.0],
	"sfx_barrier_repel": ["story/sfx_crack.wav", -7, 1.08],
	"sfx_silver_nova": ["story/sfx_crack.wav", -6, 0.91],
	"sfx_magic_pierce": ["combat/sfx_skill_light.ogg", -7, 1.15],
	"sfx_shockwave": ["combat/sfx_skill_earth.mp3", -7, 0.9],
}


func play_cue(cue: String, voiced: bool) -> void:
	if not CUES.has(cue):
		return
	var entry: Array = CUES[cue]
	stream = Resolver.load_audio("res://assets/audio/sfx/" + entry[0])
	if stream == null:
		push_warning("剧情音效不可用：" + cue)
		return
	bus = &"Effects"
	volume_db = float(entry[1]) - (5.0 if voiced else 0.0)
	pitch_scale = entry[2]
	play()
