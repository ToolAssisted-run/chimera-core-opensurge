# Plan and design log - the Open Surge Engine core

Dated entries. What was decided, why, and what was measured.

## 2026-11-21: the feasibility answers (chimera#628)

The request: a core for the Open Surge Engine (https://github.com/alemart/opensurge,
C, GPL-3.0), the engine of Surge the Rabbit. The owner decided to build it
(2026-11-21). The questions of docs/new-core.md, answered from the source:

- **May it be distributed, modified?** The engine is GPL-3.0; SurgeScript, the
  engine's scripting language (https://github.com/alemart/surgescript), is
  Apache-2.0. A core is the engine's source with patches, published as a binary
  with its licence texts: allowed. Surge the Rabbit's files are a separate
  matter, answered below ("The licence audit").
- **One thread on one clock?** Yes, with Allegro's help. The engine is a loop that
  waits for Allegro's events; the 60 Hz timer's tick is one step of the game
  (input, scripts, physics, then a picture). The core makes the clock: it moves
  Allegro's time by 1/60 of a second and the tick follows. The engine's own
  threads are two: the scripts are compiled in a thread at start (now inline)
  and a file chooser (now a call that says there is no dialog). Allegro's are
  the timer, the music feeder and the audio device's (all replaced).
- **Where does the picture come from?** The engine draws through Allegro's
  OpenGL driver, with GLSL shaders. There is no framebuffer to read. The
  picture is drawn by Mesa's softpipe (OSMesa) compiled into the core, the way
  the Retro Engine v4 core does it. Speed: see below.
- **Does it recompile?** No.
- **What must the user bring?** Nothing for Surge the Rabbit (its files are in
  the core); optionally another game's zip, and the saves of an earlier play.
- **What can a test run on a public runner?** Everything: the game's files are in
  the engine's repository, which is a submodule.

## The machine

One step of the machine is one step of the engine: one tick of its timer (60 a
second, exactly). What the frontend sees:

- **Allegro without a computer.** The libraries are built here, static, from
  the submodules, for the guest and for the host from the same sources and
  flags (`waterbox/build-libs.sh`). Allegro 5.2.9.1 carries a patch
  (`patches/allegro5`) that puts in drivers of this core's own
  (`waterbox/allegro-driver/`): a system and display driver whose OpenGL
  display is an OSMesa context on a memory buffer; a keyboard the core sets (a key
  down or up is an event when it changes, as a window system's would give it);
  a mouse and a joystick that are installed and report nothing (the engine
  refuses to start without them); a clock the core moves; an audio driver with
  no device and no thread. The music streams (Ogg Vorbis) are fed by Allegro
  in a thread of each stream's own; here they are read when the core asks for
  the step's sound.
- **The sound** is the engine's mixer (one voice, 44100 Hz, 16 bits, stereo),
  asked for exactly 735 frames each step.
- **The controls** are the engine's default keyboard map: the four arrows,
  Space (Fire 1, jump), Left Ctrl (Fire 2), Enter (Start), Escape (Back) and
  the two Shift keys (shoulders). The first gamepad is the same buttons
  (`default_keybinds.json`); the engine's own joystick code is not used.
- **The files** are a virtual disk (`waterbox/osfiles.c`): the C library's file
  calls are wrapped, in both builds. /os/share is Surge the Rabbit's files (a
  stored zip that is part of the program, read in place); /os/user is the
  engine's user folder (preferences, saves, logs), in guest memory, carried by
  savestates, with Game > Export Save Data from miniBox's kit; the project's
  `game` slot (a zip of another game's folder) replaces /os/share and is
  played with the engine's own `--game-folder`; the `savedata` slot puts
  files in /os/user before the first step.
- **Time and chance.** `time`, `gettimeofday` and `clock_gettime` answer the
  start time setting plus the steps taken (60 a second); `localtime` is UTC.
  `rand` and `random` are one generator of the core's own (glibc's and musl's
  differ), seeded by what the engine seeds them with, which is the start time.
  SurgeScript seeds its generator, and the perfect hash function it makes for
  its names, from the same clock. The transcendental functions are
  `detmath.c`'s, as in the other game cores.
- **No exit.** The engine ends a failed start with exit(); the core catches
  that (a longjmp), reports the engine's message as the load error, and the
  machine is over.

## Not drawing a step

The first speed measurement: software OpenGL is slow. Steady state in the first
level is about 0.37 seconds of CPU a step at 426x240 (2.6 steps a second), 78%
of which is softpipe running Allegro's fragment shader in its interpreter
(measured by sampling the native build's stack, `OSG_PROF`). Quality low is no
faster, and a 2x picture is four times the work.

Until 2026-12-11 a step whose picture nobody looks at
(`SetRenderingEnabled(0)`: the frontend's fast forward, a seek, a movie played
without a window) skipped the draw calls of Allegro's OpenGL driver and cost
about 0.01 seconds of CPU. That made a savestate stored on such a step
different bytes from one stored after the same steps drawn, so it was removed
(see "2026-12-11: every step is drawn" below). Now the engine draws every step,
and a step not looked at skips only the copy of the picture out of OpenGL's
buffer: it costs about what a drawn step costs. The tests prove that this
leaves the machine as it is: 300 steps drawn every step and drawn every 100th
have the same sound and the same game state, and so does a run whose first
half is not drawn.

## The licence audit (Surge the Rabbit's files)

Every music file (22 of 22), sound effect (91 of 91) and picture (122 of 122)
is listed with its author and licence in the engine's own table,
`src/misc/copyright_data.csv`, and so are the fonts' pictures and the
translations; the `licenses/` folder has the texts. The licences are CC-BY-3.0
(about 157 files), CC-BY-4.0 (55), CC0-1.0 (39), CC-BY-SA-3.0 (ten music
tracks by Johan Brodd, and one picture), CC-BY-SA-4.0 (one picture), MIT (the
translations and a flag picture), Apache-2.0 (the Roboto fonts), OFL-1.1 (the
Noto fonts), and the Allegro Giftware licence (two logos). Nothing is blank,
unknown or "all rights reserved". The levels, sprite and script files
(about 400, the game's own text files) are the engine's, GPL-3.0, as the repository's licence says. One
folder-level blemish: `languages/lihuanian.lng` (a misspelt copy of the
Lithuanian file) is not in the table.

Decision: the package carries them. They are the engine's own sample game, a
free licence covers each file, and what each licence asks is done: the author
of every file is named in the engine's credits screen (the table is compiled
in) and in the package (`licenses.json` and the table itself as the last
licence text), and the licence texts are in `licenses/`. The CC-BY-SA files are
shipped unchanged, as separate files of a zip beside the program (an
aggregate): their share-alike terms apply to them, not to the engine.

## The tests

`waterbox/run-gate.sh` (see its header for the list) and
`waterbox/tests/run-frontend.sh`. The route is `tests/make-route.py`: 3000
steps through the first level, Sunshine Paradise 1, started with the
startLevel setting (the player runs right, jumps in bursts, looks up and ducks
now and then; it reaches the middle of the level, 28 rings, and stops at a wall
it does not jump).

## Results (2026-11-21)

Measured on a shared 256-thread machine (AMD engineering sample, load average
over 200, the jobs run at the lowest priority), so every time is the CPU time of
one process and a slow one.

Speed:

| What | Time |
|---|---|
| a step drawn, in a level, 426x240 | about 0.37 s (600 steps in 3 min 46 s) |
| a step not drawn | as a drawn step since 2026-12-11 (a few ms before: 3000 steps, every 50th drawn, took 32 s native, 37 s sandbox) |
| Chimera's window, steps drawn | about 0.7 s a step (150 steps in 1 min 48 s) |

Where a drawn step's time goes (the native build, its stack sampled 200 times a
second for 230 steps in the first level): 78% of the samples are inside
softpipe's shader interpreter (`shade_quads`, `exec_run`,
`tgsi_exec_machine_run`); triangle setup, the vertex pipeline, Allegro and the
engine are the rest (not separated). So it is the number of pixels shaded: the
engine draws several screen-sized layers of background and bricks every step.
A 2x picture has four times the pixels (not measured).

`waterbox/run-gate.sh` (roughly a quarter of an hour here once everything is built), every leg passing:

| Leg | What it compared |
|---|---|
| equivalence | native and sandbox, 3000 steps of the route: the sound, the lengths, the lag, the game state, and the picture of every 50th step: identical |
| rerecord | the sandbox saved and loaded before every one of the 3000 steps (19.3 MB a state): identical to the straight run |
| session | saved at step 1500, a new host, loaded, finished: identical |
| pictures | native and sandbox, 300 steps with every step drawn: identical |
| undrawn | 300 steps drawn every 100th, against every step drawn: the same sound and game state (since 2026-12-11 a step not drawn is still drawn by the engine; only its picture is not copied out) |
| turbo | the first half not drawn: the second half's pictures, the sound and the state the same (as for undrawn) |
| settings | startTime: the same time the same game, another time another, both builds agree; the host's time zone (Asia/Tokyo against UTC) is not read; resolution 2 draws 852x480 |
| game | Surge the Rabbit's files as a zip in a folder, given to the `game` slot: the same 400 steps, pictures included, as the built-in copy; native = sandbox |
| saves | a file the project starts with is in Game > Export Save Data, byte for byte |
| refusals | a game zip that is not a zip is refused with the load error |
| sound | steps 200 to 700 of the route are 82% loud samples (the level's music, and effects) |
| clock | the guest links no C library `time()` |
| teeth | a route one step different digests differently |

`waterbox/tests/run-frontend.sh` (about ten minutes here), 8 of 8 passing: the package
builds (its SHA-1 was the same in two builds); `chimera-run` plays the route
from a movie made into a project and from a hand-written project, and both end
with the reference's Game State and last picture; Chimera's window, headless,
plays the first 120 steps to the reference's state, `game.list/get/set` work, the
core's own load error (a resolution of 9) is shown, the default bindings are the
package's, and nothing is written under Chimera's checkout. Chimera's contract
tests (`test-packages`) pass on the package.

Each new leg was broken on purpose once and seen to fail:

- undrawn: time not passing on a step that is not drawn changes the sound and the state.
- equivalence (and with it rerecord, session, pictures, which use the same
  comparison): a sandbox run of a route one step different digests differently.
- settings/startTime: ignoring the start time makes two start times one machine.
- settings/resolution, saves: failed in the first run for real (a display that
  could not be resized; an export that listed the engine's log), and passed
  when fixed.
- game: a game zip whose folder is not found (the engine says it is not a game directory).
- saves: not putting the project's files in the user folder.
- refusals: taking a zip that cannot be read.
- sound: silence is refused.
- clock: taking `time` out of the wrapped functions puts the C library's in the guest.

What broke only on a real run, for whoever ports the next Allegro game: the
engine refuses to start without a keyboard, a mouse and a joystick driver (the
core's are installed and empty); Allegro's display driver needs the mouse
cursor and `resize_display` entries (a missing one is an `ASSERT`, then a
crash); PhysicsFS asks `/proc` where the program is (the virtual disk says it is
`/os/bin/opensurge`); the C library's `qsort` and `rand` differ between glibc and
musl, so both are the core's own.

## What is not proved

- **Windows and macOS.** Nothing here was run on either. The package declares
  all three x86_64 hosts like the other game cores, because the guest is one
  file; the tests that find what fails only there (stacks, the thread pointer)
  have not been run for this core. aarch64 is a build of its own and was not
  built.
- **Third-party games.** Ashura The Glitch was played (below, "Other games").
  No other fan game was tried.
- **A gamepad.** The default bindings are checked to be the ones Chimera adopts;
  no pad was connected.
- **Real time.** Drawing is slow (above): the core does not play in real time.
  A drawn frame costs about 0.37 s of CPU because Mesa's softpipe (a software
  OpenGL) draws it; frames that are not shown cost a few milliseconds. Drawing
  on the graphics card is later work.
  Chimera's own window draws every step it shows (about 0.7 seconds a step in
  the test), so the window test plays 120 steps.
- **The menus.** The route starts in the first level (the startLevel setting).
  The intro and the title screen run (the first 400 steps are in the tests, not
  a route through the menus).
- **Translations.** The 25 language tables other than English are
  translated, key for key, with every placeholder kept. They were written by an
  AI model and have not yet been read by native speakers; a speaker is welcome
  to look them over.
- **The mouse and the touch screen.** The engine's mouse is installed and never
  moves; touch is not there. The game's menus need neither.

## 2026-11-30: other games of the engine (chimera#695)

Decision (user-decided, 2026-11-30, chimera#695): the core plays other games
made with the engine, not only Surge the Rabbit.

Surge the Rabbit was not meant to change. That aim was not part of the
decision. One route was compared before and after (below); no user's movie
was played.

**The cause.** The `game` slot already took another game's zip, with its files
in a folder of the zip or not. Ashura The Glitch (the SAGE 24 demo, made with
engine 0.6.1.1; this core builds 0.6.1.3) was read and started, and then ran
out of memory. It loads far larger pictures than Surge the Rabbit: up to
3840x3960 pixels, 58 MB each as a texture, and its 441 pictures would be 1 GB
if all were loaded. The sandbox gave large allocations 512 MiB (the `mmap`
region). Mesa, the software OpenGL, could not get memory for a texture
(`GL_OUT_OF_MEMORY in glTexImage`), and the program then wrote to address 0.
Those are the two errors in the report. The native build has no such limit and
played the same zip.

**What changed.**

- The `mmap` region is 4096 MiB (was 512), and the region the game's zip is
  read into is 1024 MiB (was 256; Ashura's zip is 181 MB). These are limits,
  not memory used. Playing Ashura for 1201 steps, the sandbox's process used
  at most 1.9 GB.
- The picture can be up to 3840x2160 (was 1704x960). The old size was four
  times Surge the Rabbit's 426x240, but a game sets its own size in
  `surge.cfg`: Ashura's is 640x360, so resolutions 3 and 4 were cut off.
- A game whose screen times the Resolution setting is larger than that does
  not start, and the error gives both sizes. Before, it was cut off without a
  word. The error and the Resolution setting's new description are in all 26
  language files.
- The picture's memory is no longer cleared at start, so savestates do not
  carry the part a game never draws. The states of the Surge the Rabbit route
  stay at 21.5 MB.
- `run-wbx`, the test program that runs the sandbox, worked out the region
  sizes in 32 bits, and 4096 MiB became 0. It uses 64 bits now. Chimera
  already did.

**Compatibility mode** (the engine's way of running games made for older
versions) is off, as before: the core starts a game with `--game-folder` only.
Ashura's author asks for it to be off. A game that needs it on is not covered;
that would be a new setting, which is the owner's to decide.

**What was measured.**

- `run-gate.sh`: all 20 tests pass, in 13 minutes. Four are new ("other
  games"): a 640x360 game whose first level has ten 4096x4096 pictures (640 MB
  of textures, made by `make-zips.py`) plays 300 steps; at resolution 4 it
  draws 2560x1440; a 4000x2400 picture is refused; and Ashura plays 600 steps.
  The Ashura test runs only where `tests/roms-local/ashura.zip` exists, so it
  is skipped in CI.
- Broken on purpose: run against the core as it was before this change, all
  four fail. The two that need memory stop with `GL_OUT_OF_MEMORY`, the third
  draws 1704x960, and in the fourth nothing is refused.
- Surge the Rabbit, the core before and after the change, 3000 steps in the
  sandbox: the same sound, game state and pictures (every 50th step drawn).
- Ashura, native and sandbox the same: 1201 steps in `levels/ghz.lev`
  (startLevel), and 2601 steps from power-on, through the title and its menus, to a new game
  and play in its first level. In `ghz.lev`, a state saved at step 600 and
  loaded into a new host, and saving and loading before each of 130 steps, are
  the same as a straight run. The last of those 130 states was 16.2 MB; a
  state deep in play was not measured.
- Ashura as a project in `chimera-run`, 1200 steps in `ghz.lev`: the Game
  State and the last picture are the native build's, every pixel.
- `run-frontend.sh`: 8 of 8. Chimera's contract tests: 0 failed.

**A mistake worth knowing.** In the first full run the new driver code had not
been compiled: the copied files kept timestamps older than the objects built
from them, so `make` skipped them. The new tests for the picture's size and
the refusal failed and showed it. After copying changed files to another
machine, `touch` them. The numbers above are from the run after that.

**Not proved.**

- The pictures were not compared with Ashura running in the standalone engine.
- Ashura was not played past its first level or opened in Chimera's window.
- Its sound was compared only between the native and sandbox builds.
- No zip larger than Ashura's 181 MB was tried.
- Windows and macOS were not run.
- The new texts in the other 25 languages were written by an AI model and not
  read by native speakers.

## 2026-12-11: every step is drawn (owner, 2026-12-11)

Decision (owner, 2026-12-11): the engine draws every step, also a step whose
picture nobody looks at. Chosen knowing that a seek becomes 50 to 100 times
slower.

**Why.** Chimera's Turbo seek runs steps with `SetRenderingEnabled(0)` and
stores savestates on the way; the state history (TAStudio's) compares them
with states stored after the same steps drawn. Chimera's
`chimera-run --check-turbo-states` runs a route both ways and compares the
bytes. On the core as it was (nightly-2026-12-01), at steps 100, 200 and 300
of the 1500-step route in Sunshine Paradise 1, every state differed: 3.6 to
4.0 MB of memory in 1,688 to 3,676 places, and the page map. Skipping the
OpenGL draw calls (`glDrawArrays`, `glDrawElements`, wrapped in `seams.c`)
left Mesa and the memory allocator with other memory in use, so the whole
heap was laid out differently. The picture handed out (`g_video`, 410,784
bytes at 426x240) was in the state too.

**What changed.**

- The draw-call wraps and their switch (`osurge_skip_drawing`) are gone from
  `seams.c` and `sources.mk`: the engine's step is the same whether its
  picture is looked at or not.
- A step not looked at skips only the copy of the picture out of OpenGL's
  buffer into `g_video`.
- `g_video` is `ECL_INVISIBLE` (in no savestate): every step that is looked at
  writes all of it again, and nothing reads it back. The picture's size is
  worked out on every step.
- `waterbox/tests/run-frontend.sh` runs the check at steps 100, 200 and 300
  (`engine:turbo-states`).
- The gate's `undrawn` and `turbo` tests are unchanged: they still compare the
  sound and the game's state of a run with steps not drawn against one with
  every step drawn. They now save the tests little time.

**Measured** (the shared 256-thread machine, load average 130 to 300, so the
times move by a factor of two from run to run; each pair was run one after
the other):

| | before | after |
|---|---|---|
| Turbo seek, 1500 steps of the route, no step drawn (`chimera-run`) | 4.5 s, 8.5 s | 180 s, 486 s |
| the same 1500 steps, every step drawn | 396 s, 507 s | 179 s, 526 s |
| `--check-turbo-states 100,200,300` (two runs drawn, two not) | 277 s, all three differ | 493 s, all three the same |
| a savestate at step 300 | 15,040,778 bytes | 14,631,184 bytes (`g_video` left out) |
| `waterbox/run-gate.sh` | 13 min | 91 min |
| `waterbox/tests/run-frontend.sh` | about 10 min | 34 min (9 of 9 passing, `engine:turbo-states` included) |

A Turbo seek now costs what play costs: 40 to 57 times what it did. The
Game State at step 1500 was the same in all eight runs.

**Broken on purpose.** With `g_video` put back in the state (the
`ECL_INVISIBLE` taken away), the check fails at all three steps and names
it: 410,490 to 410,784 bytes in one place, `g_video`.

**Not proved.** Windows and macOS were not run. Chimera's window was not
used to seek; only `chimera-run` was.
