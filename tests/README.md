# Tests

Headless test suite for the course data, view coordinate math, golfer
simulation and golfer thoughts. No addons needed. Run it from the project folder.

Windows:

    Godot_v4.3-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd

Linux:

    ./Godot_v4.3-stable_linux.x86_64 --headless --path . --script res://tests/run_tests.gd

Each test prints PASS or FAIL, then a summary. The exit code is 1 if anything failed.
The golfer test also prints average strokes per hole for skill 0.0, 0.5 and 1.0, handy for tuning.

The club (money, golfers, reputation) has its own suite, run the same way with
`res://tests/test_club.gd`. It prints ten simulated days for tuning.

Playing the course yourself (clubs, the swing, putting physics) has its own suite too:
`res://tests/test_player.gd`.

Inspecting golfers live (moods, hole-by-hole opinions, shot reactions, clicking a
golfer) has its own suite: `res://tests/test_golfers_live.gd`.
