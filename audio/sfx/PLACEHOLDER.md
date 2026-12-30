# audio/sfx/

AudioManager loads clips by name: `res://audio/sfx/<clip_name>.ogg`.
State of each file is in `audio/MANIFEST.md`.

Present, placeholder (synthetic tone, to be replaced):
  hit_light.ogg          — Nick light attack lands on enemy
  hit_heavy.ogg          — Nick heavy bionic arm lands (distorted thud + electric crackle)
  death_nick.ogg         — Nick death sting (low drone, cut to silence)
  combo_tick.ogg         — Combo counter increment blip
  boss_bar_appear.ogg    — Boss health bar slides in
  dash.ogg               — Nick dash/dodge whoosh

Present, not marked placeholder: enemy_death.ogg, jump.ogg, land.ogg, shield_break.ogg, ui_cancel.ogg, ui_confirm.ogg

Still wanted (not in the repo):
  hit_react.ogg          — Enemy flinch/stagger on hit
  pause_open.ogg         — Pause menu opens
  pause_close.ogg        — Pause menu closes
  footstep_metal.ogg     — Nick footstep on metal (zones 1-7)
  footstep_concrete.ogg  — Nick footstep on concrete/rooftop (zones 8-10)
  (death_enemy.ogg from the old brief is now enemy_death.ogg)
