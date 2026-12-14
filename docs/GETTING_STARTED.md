# Getting started (Windows)

This guide gets the game from GitHub onto your PC, open in Godot, and running.
It assumes no git or Godot experience.

## 1. Get the code with git

Pick **one** of the two ways below. GitHub Desktop is the easier one.

### Option A: GitHub Desktop (point and click)
1. Install GitHub Desktop from <https://desktop.github.com> and sign in with your GitHub account.
2. **File > Clone repository**, pick `jameson72/golfgame`, and set **Local path** to `D:\golfgame`.
   (Use a new folder. Keep `D:\Golf Course Game` as it is until you are happy with the new version.)
3. Before the pull request is merged, the newest work is on a branch: in the **Current branch** menu at the top,
   choose `claude/project-thread-fybebe`. After the pull request is merged, choose `main` instead.
4. Later, to get new changes, press **Fetch origin** and then **Pull origin**.

### Option B: the command line
1. Install Git for Windows from <https://git-scm.com/download/win> (the default options are fine).
2. Open **Command Prompt** and run:
   ```
   cd /d D:\
   git clone https://github.com/jameson72/golfgame.git
   cd golfgame
   git checkout claude/project-thread-fybebe
   ```
   The last line switches to the branch with the newest work. Once the pull request is merged, use
   `git checkout main` instead.
3. Later, to get new changes, run `git pull` inside `D:\golfgame`.

If you change files yourself and `git pull` complains, the safest move is to tell Claude what you changed;
nothing is lost, git just wants to know which version to keep.

## 2. Open it in Godot
1. Install Godot **4.3** or newer, standard build (not .NET), from <https://godotengine.org/download>.
   Godot is a single program; no installer is needed. Put it somewhere like `D:\Godot\`.
2. Start Godot. In the **Project Manager** press **Import**, browse to `D:\golfgame\project.godot`, and press
   **Import & Edit**. The first time, Godot spends a few seconds importing the pixel art.
3. Press **F5** (or the play arrow at the top right) to run the game.

## 3. A five-minute tour of the editor
- **FileSystem** (bottom left): every file in the project. Double-click a `.gd` file to open it in the script editor.
- **Script editor**: where the code lives. Lines starting with `##` explain what the code below them does.
- **Output** (bottom panel): errors and `print()` messages appear here while the game runs. If something breaks,
  copy what it says to Claude.
- **F5** runs the game, **F8** stops it.

### Try a tuning change
1. Open `scripts/sim/terrain.gd`.
2. Find `LIE_DISTANCE`. The fourth number is sand (`0.65`, so shots from sand go 65% as far).
3. Change it to `0.4`, save with **Ctrl+S**, press **F5**, and press **Sim 50**. Golfers who find bunkers now
   score worse. Change it back when you're done (or keep it if you like it better).

The numbers marked `GUESS` in `terrain.gd` and `golfer_sim.gd` are all open to this kind of tweaking.

## 4. Run the tests (optional)
From `D:\golfgame` in Command Prompt, using the console build of Godot that ships in the same zip:
```
D:\Godot\Godot_v4.3-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```
It prints PASS or FAIL for each check and the golfers' average scores per hole.
