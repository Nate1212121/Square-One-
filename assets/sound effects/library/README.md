# Sound library (pick from here)

521 free retro / pixel-art sound effects, sorted by what they're for and named by what they sound like.
**Godot ignores this folder** (the `.gdignore` file), so none of it ends up in the game build until you
pick a sound and copy it out.

## How to pick

1. Open `index.html` in a browser (double-click it in Finder).
2. Click a row to hear it, or use the arrow keys to step through and hear each one. **▶ play all** plays a whole folder.
3. Star the ones you like (☆ or `P`). **Copy list** copies the picked paths.
4. Paste the list to Claude with where each sound goes ("jump_low_zoom_up_02 for the slime bounce").
   Or do it yourself: copy the file into `assets/sound effects/` and add it to `scripts/audio/sound_bank.gd`.

## How the names work

`<what it is>_<how it sounds>_<number>`, for example:

| Part | Words | Meaning |
|---|---|---|
| pitch | `low` `mid` `high` `very_high` | how high a tonal sound is |
| | `deep` `bright` `hissy` | the same idea for noisy sounds (explosions, swishes) |
| movement | `zoom_up` `rising` `steady` `falling` `drop` `up_down` | which way the pitch moves |
| weight | `deep` `heavy` `crunchy` `crackly` | for hits and booms: bassy thud → bright crackle |
| length | `tiny` <0.1s, `short` <0.3s, `medium` <0.8s, `long` <2s, `very_long` | |
| `loop` | | loops seamlessly. In Godot, set its import Loop Mode to Forward |
| `step_a` / `step_b` | | ladder/stairs steps: alternate a and b |
| `_open` / `_close` | | pause sounds come in matching pairs |

The words come from measuring each file (pitch over time, noise vs tone, bass content, length),
plus looking at the spectrograms, so treat them as a guide. Your ears decide. `sounds.csv` lists every
file with a one-line description and its original file name.

## Folders

| Folder | What's in it |
|---|---|
| `1_movement/` | jump, land, **ground_pound** (short bassy slams), fall (falling whistles), footsteps, ladder, stairs, door, teleport |
| `2_pickups_and_rewards/` | coin, powerup, fanfare |
| `3_hurt_and_death/` | hurt, death_human, death_robot, death_alien |
| `4_weapons/` | gunshot, shotgun, machine_gun, laser, cannon, missile_bomb, melee, empty_and_reload |
| `5_explosions_and_hits/` | explosion_tiny / small / medium / big / chain / weird, hit |
| `6_menu_and_ui/` | button, menu_move, menu_select, pause, error, blip |
| `7_bleeps_and_bloops/` | beep, warble, sweep_up, zap_down, click_swish, buzz_hum, stutter |
| `8_machines_and_alarms/` | alarm, low_health_alarm, machine, vehicle |
| `9_weather_and_ambience/` | rain (4 loops) and rain with a thunder crack |

## Where they came from (all CC0: free to use, no credit needed)

| Sounds | Pack | By | Where |
|---|---|---|---|
| everything except rain (512 sounds) | The Essential Retro Video Game Sound Effects Collection | Juhani Junkala (SubspaceAudio) | https://opengameart.org/content/512-sound-effects-8-bit-style |
| `rain_loop_*` | Rain (loopable) | Ylmir | https://opengameart.org/content/rain-loopable |
| `rain_with_thunder_crack` | Rain + Long Thunder | WuxiaScrub | https://opengameart.org/content/rain-long-thunder |
| `jump_soft_thump_01`…`04` | made for this game (synthesized 8-bit kicks) | | |

The audio itself is untouched (WAVs are 44.1 kHz 16-bit mono at about -6 dB; rain is OGG). Only the names
and folders changed. Juhani Junkala sells bigger packs (1000 and 6000 sounds) on itch.io if you want more.
