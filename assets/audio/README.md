# Game audio (placeholder set, 2026-12-14)

All sounds were synthesized in code (numpy), not recorded or AI-generated. PixelLab's sound and music tools need a Tier 2 subscription, and the account is on Tier 1. They are meant as working placeholders that are easy to swap later.

Format: SFX are mono 16-bit 44.1 kHz WAV (import in Godot as AudioStreamWAV). Loops are OGG Vorbis (AudioStreamOggVorbis; turn on `loop` in the import settings).

## sfx/
| File | Length | Use |
| --- | --- | --- |
| swing_driver.wav | 0.9 s | tee shot: whoosh, then a bright crack at 0.27 s (align the ball launch to it) |
| swing_iron.wav | 0.8 s | fairway/rough shot: whoosh, then a turf thwack at 0.24 s |
| putt_tap.wav | 0.3 s | putter contact, play at frame of contact |
| ball_in_cup.wav | 0.8 s | ball rattles in and drops |
| ball_splash.wav | 1.2 s | ball lands in water |
| bunker_thud.wav | 0.5 s | ball lands in sand, or a bunker shot |
| crowd_cheer.wav | 2.2 s | birdie or better, holed long putt |
| crowd_groan.wav | 1.8 s | near miss, water, double bogey |
| cash_register.wav | 1.2 s | income / purchase |
| build_place.wav | 0.12 s | placing ground, objects, buildings |
| demolish.wav | 0.35 s | removing something |
| ui_click.wav | 0.05 s | buttons and toolbar |
| ambient_birds_loop.ogg | 20 s loop | breeze and birds bed, seamless; play quietly (about -12 dB) under everything |

## music/
- calm_course_loop.ogg: 45.7 s seamless loop, 84 BPM, 16 bars (soft electric piano, bass, flute-like lead, light shaker). Loop point is the file end.

Suggested buses: Music -8 dB, Ambience -12 dB, SFX 0 dB, UI -6 dB. Vary pitch on repeated SFX by plus or minus 5% (AudioStreamRandomizer) so they don't sound mechanical.
