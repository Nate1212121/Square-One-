class_name SoundBank
# ALL THE GAME'S SOUND EFFECTS, in one place. Swap files and change volumes here.
#
# Each sound has a name the game plays it by (Sfx.play(self, "lever")). For each one:
#  - "files": one of these is picked at random each time (so repeats don't sound the same).
#    Paths are inside res://assets/sound effects/ (CREDITS.md there says where each came from).
#  - "volume": dB. 0 = as loud as the file, -6 = half as loud, -12 = a quarter. Most files peak
#    at about -1 dB, so these numbers say how loud each sound is next to the others.
#  - "pitch": how much the pitch wobbles at random each time (0.05 = up to 5% higher or lower).
#  - "tune": a fixed pitch change (1.0 = as recorded, 1.5 = higher and shorter, 0.8 = lower).
#  - "gap": seconds before this sound can play again (stops a pile of kids from stacking up 10 bonks).
# Leave out a setting to use the default (volume 0, pitch 0.05, tune 1, gap 0.05).

const SOUNDS := {
	# --- Dad -------------------------------------------------------------------
	"jump": {"files": ["jump.wav"], "volume": -1.0, "pitch": 0.06},          # a wet "bloop" (CC0, Freesound)
	"wall_kick": {"files": ["kenney/impactGeneric_light_000.ogg", "kenney/impactGeneric_light_001.ogg",
			"kenney/impactGeneric_light_002.ogg", "kenney/impactGeneric_light_003.ogg",
			"kenney/impactGeneric_light_004.ogg"], "volume": -12.0, "tune": 1.15},
	"land": {"files": ["kenney/impactSoft_medium_000.ogg", "kenney/impactSoft_medium_001.ogg",
			"kenney/impactSoft_medium_002.ogg", "kenney/impactSoft_medium_003.ogg",
			"kenney/impactSoft_medium_004.ogg"], "volume": -9.0, "gap": 0.1},          # quieter for small drops
	"land_hard": {"files": ["kenney/impactSoft_heavy_000.ogg", "kenney/impactSoft_heavy_001.ogg",
			"kenney/impactSoft_heavy_002.ogg", "kenney/impactSoft_heavy_003.ogg",
			"kenney/impactSoft_heavy_004.ogg"], "volume": -6.0, "gap": 0.1},
	"pound_dive": {"files": ["platformer/swipe_long_1.wav", "platformer/swipe_long_2.wav"],
			"volume": -13.0, "tune": 0.75},
	"pound_slam": {"files": ["kenney/impactWood_heavy_000.ogg", "kenney/impactWood_heavy_001.ogg",
			"kenney/impactWood_heavy_002.ogg", "kenney/impactWood_heavy_003.ogg",
			"kenney/impactWood_heavy_004.ogg"], "volume": -4.0, "tune": 0.9},
	"smash": {"files": ["kenney/impactMining_000.ogg", "kenney/impactMining_001.ogg", "kenney/impactMining_002.ogg",
			"kenney/impactMining_003.ogg", "kenney/impactMining_004.ogg"], "volume": -4.0},   # a cracked block breaking
	"boost": {"files": ["platformer/swipe_long_3.wav"], "volume": -11.0, "tune": 1.2},  # super jump / speed boost
	"death": {"files": ["kenney/impactPunch_heavy_000.ogg", "kenney/impactPunch_heavy_001.ogg",
			"kenney/impactPunch_heavy_002.ogg", "kenney/impactPunch_heavy_003.ogg",
			"kenney/impactPunch_heavy_004.ogg"], "volume": -2.0, "pitch": 0.03},
	"death_crash": {"files": ["crash.wav"], "volume": -8.0, "pitch": 0.0},        # under the hit (the old death sound)
	"slime_bounce": {"files": ["spring.wav"], "volume": 0.0},                       # a jaw-harp boing (CC0, Freesound)

	# --- The kids --------------------------------------------------------------
	"throw": {"files": ["platformer/swipe_1.wav", "platformer/swipe_2.wav", "platformer/swipe_3.wav"],
			"volume": -11.0, "pitch": 0.08},
	"kid_land": {"files": ["kenney/footstep_carpet_000.ogg", "kenney/footstep_carpet_001.ogg",
			"kenney/footstep_carpet_002.ogg", "kenney/footstep_carpet_003.ogg",
			"kenney/footstep_carpet_004.ogg"], "volume": -13.0, "tune": 1.3, "pitch": 0.08, "gap": 0.06},
	"kid_bonk": {"files": ["kenney/impactGeneric_light_000.ogg", "kenney/impactGeneric_light_001.ogg",
			"kenney/impactGeneric_light_002.ogg", "kenney/impactGeneric_light_003.ogg",
			"kenney/impactGeneric_light_004.ogg"], "volume": -13.0, "tune": 1.35, "pitch": 0.08, "gap": 0.06},
	"kid_hit_metal": {"files": ["kenney/impactMetal_light_000.ogg", "kenney/impactMetal_light_001.ogg",
			"kenney/impactMetal_light_002.ogg", "kenney/impactMetal_light_004.ogg"],
			"volume": -16.0, "tune": 1.2, "gap": 0.06},                             # printers and steel doors
	"kid_hit_curtain": {"files": ["kenney/cloth1.ogg", "kenney/cloth2.ogg"], "volume": -12.0, "tune": 1.2},
	"kid_pop": {"files": ["crash.wav"], "volume": -6.0, "tune": 1.8, "pitch": 0.0},   # a kid popped on spikes
	"recall": {"files": ["platformer/swipe_reversed.wav"], "volume": -15.0, "pitch": 0.06},
	"catch": {"files": ["platformer/pop_1.wav", "platformer/pop_2.wav", "platformer/pop_3.wav"],
			"volume": -14.0, "pitch": 0.08},

	# --- Guards ----------------------------------------------------------------
	"guard_alert": {"files": ["kenney/question_002.ogg", "kenney/question_003.ogg", "kenney/question_004.ogg"],
			"volume": -15.0},                                                       # spotted you
	"guard_punch": {"files": ["platformer/swipe_low_1.wav", "platformer/swipe_low_2.wav"],
			"volume": -10.0, "tune": 0.85},
	"guard_ko": {"files": ["kenney/impactPunch_heavy_000.ogg", "kenney/impactPunch_heavy_001.ogg",
			"kenney/impactPunch_heavy_002.ogg", "kenney/impactPunch_heavy_003.ogg",
			"kenney/impactPunch_heavy_004.ogg"], "volume": -4.0},
	"guard_oof": {"files": ["voices/hurt_01.wav", "voices/hurt_02.wav", "voices/hurt_03.wav",
			"voices/hurt_04.wav", "voices/hurt_05.wav", "voices/hurt_06.wav"], "volume": -8.0, "pitch": 0.06},

	# --- Printers (they shoot paper balls) -------------------------------------
	"printer_chug": {"files": ["kenney/tick_001.ogg", "kenney/tick_002.ogg", "kenney/tick_004.ogg"],
			"volume": -18.0, "tune": 0.6, "gap": 0.03},                              # gearing up to fire
	"printer_fire": {"files": ["kenney/bookFlip1.ogg", "kenney/bookFlip3.ogg"], "volume": -11.0, "tune": 1.2},
	"printer_off": {"files": ["kenney/minimize_001.ogg", "kenney/minimize_002.ogg", "kenney/minimize_003.ogg"],
			"volume": -14.0, "tune": 0.8},                                           # its lever switched it off
	"paper_hit": {"files": ["paper/paper_crushed_1.wav", "paper/paper_crushed_2.wav", "paper/paper_sound_3.wav"],
			"volume": -15.0, "pitch": 0.08},                                         # a paper ball hitting a wall

	# --- Levers, buttons, doors ------------------------------------------------
	"lever": {"files": ["kenney/switch20.ogg", "kenney/switch21.ogg", "kenney/switch22.ogg", "kenney/switch25.ogg"],
			"volume": -10.0},
	"button_down": {"files": ["kenney/click1.ogg", "kenney/click2.ogg"], "volume": -12.0, "tune": 0.8},
	"button_up": {"files": ["kenney/mouserelease1.ogg"], "volume": -17.0, "tune": 0.7},
	"door_open": {"files": ["kenney/metalLatch.ogg"], "volume": -13.0, "gap": 0.1},
	"door_close": {"files": ["kenney/impactMetal_medium_000.ogg", "kenney/impactMetal_medium_001.ogg",
			"kenney/impactMetal_medium_002.ogg", "kenney/impactMetal_medium_003.ogg",
			"kenney/impactMetal_medium_004.ogg"], "volume": -11.0, "gap": 0.1},

	# --- Cutscenes -------------------------------------------------------------
	"trophy_chime": {"files": ["kenney/confirmation_002.ogg", "kenney/confirmation_004.ogg"], "volume": -6.0, "pitch": 0.0},
	"trophy_gulp": {"files": ["platformer/pop_1.wav", "platformer/pop_2.wav", "platformer/pop_3.wav"],
			"volume": -5.0, "tune": 0.6, "pitch": 0.03, "gap": 0.0},   # Dad gulping his trophy down (the steal plays it at 1.25 then 0.8: a falling "gl-ulp"; 1.6 = it coming back up)
	"hatch_bang": {"files": ["bang.wav"], "volume": 0.0, "pitch": 0.12, "tune": 0.97, "gap": 0.0},   # guards banging on a hatch (the original bang, which the user liked better)
	"alarm_siren": {"files": ["freesound/siren.wav"], "volume": -14.0, "pitch": 0.0},   # the tower's alarm (an air-raid siren, 10 s: the alarm fades it out when it cuts away)
	"crowd_cheer": {"files": ["freesound/crowd_cheer.wav"], "volume": -8.0, "pitch": 0.0},   # the contest crowd, as Dad gets his trophy
	"march": {"files": ["bang.wav"], "volume": -8.0, "pitch": 0.12, "tune": 0.97, "gap": 0.0},   # the guards' boots, all in step (the same bang as hatch_bang)
	"spotlight_on": {"files": ["kenney/impactPlate_heavy_000.ogg", "kenney/impactPlate_heavy_001.ogg",
			"kenney/impactPlate_heavy_002.ogg"], "volume": -2.0, "tune": 0.75},   # a big light switching on (ka-chunk)
	"pile_thud": {"files": ["kenney/impactSoft_heavy_000.ogg", "kenney/impactSoft_heavy_001.ogg",
			"kenney/impactSoft_heavy_002.ogg", "kenney/impactSoft_heavy_003.ogg",
			"kenney/impactSoft_heavy_004.ogg"], "volume": -3.0, "pitch": 0.1, "gap": 0.0},    # guards piling onto Dad
	# --- Menus (2026-12-04): a soft tick on hover/focus, a click on press. gap 0: the game is
	# paused under the pause menu, and the gap counts game ticks.
	"ui_hover": {"files": ["kenney/tick_001.ogg", "kenney/tick_002.ogg"], "volume": -16.0, "pitch": 0.04, "gap": 0.0},
	"ui_click": {"files": ["kenney/click1.ogg", "kenney/click2.ogg"], "volume": -8.0, "pitch": 0.03, "gap": 0.0},
	"glint": {"files": ["kenney/glass_001.ogg", "kenney/glass_002.ogg", "kenney/glass_003.ogg"],
			"volume": -18.0, "tune": 1.3},                                          # the trophy sparkling
}
