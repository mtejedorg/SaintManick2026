# AI foley raws

Generated 2026-11-19 locally in ComfyUI with Stable Audio Open 1.0 (stable-audio-open-1.0.safetensors + t5-base text encoder),
3 s, 50 steps, cfg 5, dpmpp_3m_sde_gpu / exponential, seeds 11 / 22 / 33. Script: gen_foley.py (needs a running ComfyUI on :8188).

Licence: Stability AI Community License (https://huggingface.co/Comfy-Org/stable-audio-open-1.0_repackaged/blob/main/LICENSE.md).
Outputs are owned by the user to the extent the law allows; commercial use requires registering with Stability AI (free under US$1M annual revenue);
shipping the model itself or a derivative would add attribution duties (not done here). Read the licence before release.

Negative prompt: music, melody, speech, voice, noise, hiss, reverb, echo, ambience, low quality

| file prefix | prompt |
|---|---|
| punch_leather_<seed>.flac | single punch hitting a leather jacket, close microphone, dry, sharp transient, foley |
| body_slam_<seed>.flac | heavy body slam, deep thud with a bone crunch, dry, close microphone, foley |
| door_slam_<seed>.flac | steel door slamming shut, loud metallic industrial clang, dry, one hit |
| chain_rattle_<seed>.flac | heavy metal chain rattling and clanking on concrete, industrial factory, dry |
| sword_whoosh_<seed>.flac | fast sword swish cutting through the air, whoosh, dry, one hit |
| cloth_whoosh_<seed>.flac | quick fabric whoosh, jacket sleeve movement, dry, foley |
| glass_shatter_<seed>.flac | glass shattering and shards falling on the floor, dry, one event |
| boot_land_<seed>.flac | heavy boots landing on a concrete floor, single thud, dry, foley |
| steam_hiss_<seed>.flac | short burst of steam released from a pipe, hiss, industrial, one event |
| anvil_strike_<seed>.flac | metal hammer hitting an anvil, single ringing strike, dry |
| piston_thump_<seed>.flac | hydraulic machine piston thump and release, industrial, dry, one event |
| elec_zap_<seed>.flac | short electric zap and crackle, spark discharge, one event |
