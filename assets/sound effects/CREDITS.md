# Sound effect credits

All of these are CC0 (public domain): free to use, change and share, no credit required.
They're credited here anyway, and so we know where each one came from.
scripts/audio/sound_bank.gd says which sound plays when.

| Folder | Pack | By | Licence | Where |
|---|---|---|---|---|
| kenney/ (impact*, footstep*) | Impact Sounds | Kenney | CC0 | https://kenney.nl/assets/impact-sounds |
| kenney/ (question, confirmation, minimize, glass, tick) | Interface Sounds | Kenney | CC0 | https://kenney.nl/assets/interface-sounds |
| kenney/ (switch*, click*, mouserelease) | UI Audio | Kenney | CC0 | https://kenney.nl/assets/ui-audio |
| kenney/ (cloth, bookFlip, metalLatch) | RPG Audio | Kenney | CC0 | https://kenney.nl/assets/rpg-audio |
| platformer/ | Platformer Sound FX pack | mmvpm | CC0 | https://mmvpm.itch.io/platformer-sound-fx-pack |
| paper/ | Various Paper Sound Effects | Luckius | CC0 | https://opengameart.org/node/127323 |
| voices/ | Hurt Sound Effects | EZduzziteh | CC0 | https://opengameart.org/content/hurt-sound-effects |
| freesound/siren.wav | "Delta-7 Evacuation Siren" | FusionWolf3740 | CC0 | https://freesound.org/people/FusionWolf3740/sounds/570464/ |
| freesound/crowd_cheer.wav | "Crowd cheer.wav" | BeeProductive | CC0 | https://freesound.org/people/BeeProductive/sounds/430046/ |
| junkala/ (picked from library/) | Essential Retro Video Game Sound Effects Collection [512] | Juhani Junkala | CC0 | https://opengameart.org/content/512-sound-effects-8-bit-style |
| synth/jump_thump.wav | made for this game (a synthesized 8-bit kick) | - | - | - |
| library/ (not in the game, pick from it) | Essential Retro Video Game Sound Effects Collection [512] | Juhani Junkala | CC0 | https://opengameart.org/content/512-sound-effects-8-bit-style |
| library/9_weather_and_ambience/rain | Rain (loopable); Rain + Long Thunder | Ylmir; WuxiaScrub | CC0 | https://opengameart.org/content/rain-loopable , https://opengameart.org/content/rain-long-thunder |

The sounds in the top folder (jump.wav, crash.wav, spring.wav...) replaced the ones that came with
the game (2026-12-04: their licences were never recorded). Each is a CC0 recording from Freesound,
cut and set to the old file's loudness:

| File | Sound | By | Licence | Where |
|---|---|---|---|---|
| jump.wav | "Water_drop_9.wav" | deleted_user_2104797 (account since deleted) | CC0 | https://freesound.org/people/deleted_user_2104797/sounds/166325/ |
| spring.wav | "Cartoon Boing.wav" | reelworldstudio | CC0 | https://freesound.org/people/reelworldstudio/sounds/161122/ |
| crash.wav | "Smash.ogg" | egomassive | CC0 | https://freesound.org/people/egomassive/sounds/536777/ |
| bang.wav | "Car_Door_Hit.wav" | mickyman5000 | CC0 | https://freesound.org/people/mickyman5000/sounds/340539/ |
| button.wav | "Cell phone beep (2012).wav" | TRP | CC0 | https://freesound.org/people/TRP/sounds/616821/ |
| tick.wav | "Clock ticking" | olver | CC0 | https://freesound.org/people/olver/sounds/130388/ |
| trapdoor.wav | "door metal big heavy close kinda slam thud echo offmic.wav" | kyles | CC0 | https://freesound.org/people/kyles/sounds/406197/ |
| dashcharge.wav | "FX swanee whistle up.wav" | v0idation | CC0 | https://freesound.org/people/v0idation/sounds/497092/ |
| playerhurt.wav | "Oof (original)" | unfa | CC0 | https://freesound.org/people/unfa/sounds/719053/ |

The platformer, paper, voice and Freesound sounds were trimmed, split or cut out of longer files, and
set to the same loudness by design-reference/src/build_sounds.py.
The junkala/ sounds are the library files turned up so they peak near -1 dB like the rest (the land and
ground pound ones were also evened out with each other). They keep their library names.
