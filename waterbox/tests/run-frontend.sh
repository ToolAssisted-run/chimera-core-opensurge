#!/bin/bash
# The frontend half of the tests: the package, as Chimera loads it, playing
# Surge the Rabbit's first level - so it needs nothing from anyone and runs
# anywhere.
#
# - chimera-run (the engine, no frontend): the test movie from a movie file
#   and from a hand-written project. The Game State
#   domain and the last picture must be the native reference's.
# - Chimera's window, run headless (it needs no display): the same project
#   opened and played through Lua, its domains compared with the native
#   reference; the game's timer in the saved project's headers; the property
#   library (game.list/get/set) tried against the same bytes; the core's own
#   refusal reaching the frontend; the package's keybinds becoming the
#   defaults.
#
# Nothing is written under the Chimera checkout: the config, the data home,
# the Base path and the sandbox's log are all in build/frontend.
#
# Usage: ./run-frontend.sh [--chimera-root <path>] [-m <miniBox dir>]
set -u

here="$(cd "$(dirname "$0")" && pwd)"
wb="$(cd "$here/.." && pwd)"
root="$(cd "$wb/.." && pwd)"
chimera_root=""
mb="${MINIBOX_DIR:-}"
while [ $# -gt 0 ]; do
	case "$1" in
		--chimera-root) chimera_root="$2"; shift ;;
		-m) mb="$2"; shift ;;
		*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
	shift
done
if [ -z "$chimera_root" ]; then
	for candidate in "$root/../chimera" "$HOME/chimera"; do
		[ -d "$candidate" ] && { chimera_root="$candidate"; break; }
	done
fi
[ -n "$chimera_root" ] && [ -d "$chimera_root" ] || { echo "chimera checkout not found; pass --chimera-root" >&2; exit 1; }
chimera_root="$(cd "$chimera_root" && pwd)"
[ -n "$mb" ] || mb="$chimera_root/extern/chimera-common-minibox"

chimera_exe="$chimera_root/build/meson-linux/source/ui/chimera"
crun="$chimera_root/build/dll/chimera-run"
rn="$root/build/native/run-native"
work="$root/build/frontend"
rm -rf "$work"
mkdir -p "$work/data"

ok=0
failed=0
skipped=0
report() {
	printf "%-26s %-6s %s\n" "$1" "$2" "$3"
	case "$2" in PASS) ok=$((ok+1)) ;; SKIP) skipped=$((skipped+1)) ;; *) failed=$((failed+1)) ;; esac
}
printf "%-26s %-6s %s\n" "Check" "Result" "Detail"
printf "%-26s %-6s %s\n" "-----" "------" "------"

[ -x "$rn" ] || { echo "native reference not built (make -f native.mk)" >&2; exit 1; }

# ---------------------------------------------------------------- the package
if sh "$wb/build-package.sh" -m "$mb" -o "$work/pkg" > "$work/package.log" 2>&1; then
	report "package" PASS "$(grep 'package sha1' "$work/package.log")"
else
	report "package" FAIL "see build/frontend/package.log"; echo; echo "$ok ok, $failed failed"; exit 1
fi
pkg="$work/pkg/opensurge.chimeraCore"

# the route through Surge the Rabbit's first level, with the game's own files
# in the core: nothing to supply
frames=1500
settings='{"startLevel": "levels/sunshine-1.lev"}'
mkdir -p "$work/native"
printf '%s' "$settings" > "$work/native/settings"
python3 "$here/make-route.py" "$frames" "$work/route.txt"
movie="$work/route.txt"

# the native reference: the movie, its domain after the last step and its last
# picture (only the last step is drawn: drawing is the slow part)
"$rn" "$work/native" --frames "$frames" --movie "$movie" --draw-every 100000 --dump-domain "Game State" "$work/native.gs.bin" \
	--screenshot "$((frames - 1)):$work/native.last.tga" > /dev/null 2>&1

same() { cmp -s "$work/native.gs.bin" "$1"; }

python3 "$here/make-project.py" "$pkg" "$work/test.chimeraProject" "$frames" --movie "$movie" \
	--settings "$settings" --log-out "$work/test.log"

# ---------------------------------------------------------------- chimera-run
if [ ! -x "$crun" ]; then
	report "engine" SKIP "no chimera-run at $crun"
else
	# a game runs only in a project (Chimera, 2026-10-26): the movie made into
	# one by chimera-run, with no game file
	( cd "$work" && "$crun" --new-project "$work/movie.chimeraProject" "$pkg" --movie test.log --settings "$settings" \
		> "$work/movie.make.log" 2>&1 && "$crun" --project "$work/movie.chimeraProject" "$pkg" \
		--dump "Game State=$work/run.gs.bin" \
		--screenshot "$((frames - 1))=$work/run.last.tga" --meta "$work/run.meta" > "$work/run.log" 2>&1 )
	if grep -q '^status=OK' "$work/run.meta" 2>/dev/null && same "$work/run.gs.bin" &&
	   python3 "$here/compare-pictures.py" "$work/native.last.tga" "$work/run.last.tga" > "$work/run.pic" 2>&1; then
		report "engine:movie" PASS "$frames steps from a movie made into a project: Game State and the last picture are the reference's"
	else
		report "engine:movie" FAIL "$(grep -m1 detail= "$work/run.meta" 2>/dev/null) $(cat "$work/run.pic" 2>/dev/null) (build/frontend/run.log)"
	fi

	( cd "$work" && "$crun" --project "$work/test.chimeraProject" "$pkg" \
		--dump "Game State=$work/proj.gs.bin" --meta "$work/proj.meta" > "$work/proj.log" 2>&1 )
	if grep -q '^status=OK' "$work/proj.meta" 2>/dev/null && same "$work/proj.gs.bin"; then
		report "engine:project" PASS "a project written by hand, with no files: the same machine"
	else
		report "engine:project" FAIL "$(grep -m1 detail= "$work/proj.meta" 2>/dev/null) (build/frontend/proj.log)"
	fi

	# a Turbo seek runs steps without drawing them and stores states on the
	# way: each must be the same bytes as a state stored after the same steps
	# drawn (the engine draws every step; the picture handed out is in no state)
	( cd "$work" && "$crun" --project "$work/test.chimeraProject" "$pkg" \
		--check-turbo-states 100,200,300 > "$work/turbo.log" 2>&1 )
	if [ $? -eq 0 ] && [ "$(grep -c ': the same' "$work/turbo.log")" = 3 ]; then
		report "engine:turbo-states" PASS "states stored at steps 100, 200 and 300 of the route are the same bytes drawn or not"
	else
		report "engine:turbo-states" FAIL "$(grep '^turbo-states ' "$work/turbo.log" | grep -v ': the same' | head -4 | tr '\n' ' ')(build/frontend/turbo.log)"
	fi
fi

# ---------------------------------------------------------------- Chimera itself
if [ ! -x "$chimera_exe" ]; then
	report "frontend" SKIP "Chimera not built: $chimera_exe"
	echo; echo "$ok ok, $failed failed, $skipped skipped"; [ "$failed" -eq 0 ]; exit
fi
# Chimera's window, run headless: the cores installed in the checkout, its
# settings, cache and recovery files the run's own, and nothing carried over
# from a Chimera installed on this machine
export ALSOFT_DRIVERS=null CHIMERA_CORES_DIR="$chimera_root/build/Cores" CHIMERA_QT_CACHE="$work/qt-cache" CHIMERA_QT_RECOVERY="$work/qt-recovery" \
	CHIMERA_QT_HASHES="$work/qt-file-hashes.txt" CHIMERA_QT_CHIMERA_SETTINGS="$work/no-chimera-config.ini"
export MINIBOX_LOG="$work/minibox.log"

# settings of its own, with the Base path (and so every folder Chimera
# writes by default) in the work dir
config="$work/settings.json"
python3 - "$config" "$work" <<'EOF'
import json, sys
json.dump({"paths.base": sys.argv[2]}, open(sys.argv[1], "w"), indent=2)
EOF
# what the home check counts from
touch "$work/configured"

gui() {
	# gui <tag> <config> <project> <frames>
	local tag="$1" cfg="$2" project="$3" nframes="$4"
	mkdir -p "$work/$tag"
	printf 'frames=%s\nout=%s\nmeta=%s\nsave=%s\n' "$nframes" "$work/$tag" "$work/$tag/meta.txt" "${GUI_SAVE:-0}" > "$work/$tag/job.txt"
	( cd "$work" && MINIHAWK_JOB="$work/$tag/job.txt" timeout 900 "$chimera_exe" --headless "--config=$cfg" \
		"--core=$pkg" "--project=$project" "--lua=$here/frontend.lua" ) > "$work/$tag.log" 2>&1
	echo $?
}
meta() { sed -n "s/^$2=//p" "$work/$1/meta.txt" 2>/dev/null; }

# Chimera's window draws every step it shows (about 0.7 seconds a step with the
# software OpenGL), so the window plays the first 120 steps of the route, which
# is the level loading and its first moves, against the reference's 120
gframes=120
"$rn" "$work/native" --frames "$gframes" --movie "$movie" --draw-every 100000 --dump-domain "Game State" "$work/native.gui.gs.bin" > /dev/null 2>&1
cp "$work/test.chimeraProject" "$work/gui.chimeraProject"
GUI_SAVE=1 gui gui "$config" "$work/gui.chimeraProject" "$gframes" > /dev/null
if [ "$(meta gui status)" = "OK" ] && cmp -s "$work/native.gui.gs.bin" "$work/gui/gamestate.bin"; then
	report "gui:project" PASS "the project opened in Chimera: after $(meta gui frames) steps ($(meta gui lag) lag) Game State is the reference's"
else
	report "gui:project" FAIL "status $(meta gui status) $(meta gui detail) (build/frontend/gui.log)"
fi

# the property library: the table is the one the core exports, Score by its
# name is the game's, a set takes, and a name the core does not have is nil
nprops="$("$rn" "$work/native" --frames 1 --props-json "$work/props.json" > /dev/null 2>&1; python3 -c "import json; print(len(json.load(open('$work/props.json'))['properties']))")"
if [ "$(meta gui game_list)" = "absent" ]; then
	report "gui:game-properties" SKIP "this Chimera has no game.* library"
elif [ "$(meta gui game_list)" = "$nprops" ] && [ "$(meta gui game_set)" = "true" ] && [ "$(meta gui game_lives_after_set)" = "7" ] &&
     [ "$(meta gui game_unknown)" = "nil" ] && [ -n "$(meta gui game_score)" ]; then
	report "gui:game-properties" PASS "game.list() has the core's $nprops; Score is $(meta gui game_score); Lives set to 7 took"
else
	report "gui:game-properties" FAIL "list $(meta gui game_list)/$nprops, set $(meta gui game_set)->$(meta gui game_lives_after_set) $(meta gui game_error)"
fi

# the core's own refusal reaches the frontend: a resolution the core does
# not take, which Chimera passes on as a number and only the core refuses
python3 - "$work/gui.chimeraProject" "$work/wide.chimeraProject" <<'PYEOF'
import json, sys, zipfile
# a project is a zip (Chimera's since 2026-11-02): project.json and the input's lines
z = zipfile.ZipFile(sys.argv[1])
p = json.loads(z.read("project.json"))
p["settings"]["resolution"] = 9
with zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_DEFLATED) as o:
    o.writestr("project.json", json.dumps(p, indent="\t"))
    for name in z.namelist():
        if name != "project.json":
            o.writestr(name, z.read(name))
PYEOF
code="$(gui refuse "$config" "$work/wide.chimeraProject" 10)"
if grep -q "The setting resolution is 9. It goes from 1 to 4." "$work/refuse.log"; then
	report "gui:refusal" PASS "the core's load error is what Chimera shows (headless: exit $code with the text)"
else
	report "gui:refusal" FAIL "exit $code; $(grep -m1 -i 'resolution\|error' "$work/refuse.log" | cut -c1-100)"
fi

# the bindings the package ships are the machine's when nobody changed them
# (the window keeps only the keys a person changed; fresh settings have none)
printf 'out=%s/keys.controls.json\nmeta=%s/keys.meta.txt\n' "$work" "$work" > "$work/job.keys.txt"
rm -f "$work/keys.controls.json" "$work/keys.meta.txt"
( cd "$work" && MINIHAWK_JOB="$work/job.keys.txt" timeout 300 "$chimera_exe" --headless "--config=$work/settings.keys.json" \
	"--core=$pkg" "--project=$work/gui.chimeraProject" "--lua=$here/dump-controls.lua" ) > "$work/keys.log" 2>&1
if grep -q "^status=OK" "$work/keys.meta.txt" 2>/dev/null && python3 "$here/check-keybinds.py" "$work/keys.controls.json" "$wb/default_keybinds.json" "Open Surge Engine" > "$work/keys.txt" 2>&1; then
	report "gui:keybinds" PASS "$(cat "$work/keys.txt")"
else
	report "gui:keybinds" FAIL "$(head -1 "$work/keys.txt" 2>/dev/null) (build/frontend/keys.log)"
fi

# nothing written under the Chimera checkout
if [ -z "$(find "$chimera_root/build" -maxdepth 2 -newer "$work/configured" \( -name 'config*.ini' -o -name 'Movies' -o -name 'Firmware' -o -name 'CoreCache' -o -name 'ChimeraMono_last*' \) 2>/dev/null)" ]; then
	report "gui:writes-nothing-home" PASS "after the first start: config, data home, Base path and logs all in build/frontend"
else
	report "gui:writes-nothing-home" FAIL "$(find "$chimera_root/build" -maxdepth 2 -newer "$work/configured" | head -3 | tr '\n' ' ')"
fi

echo
echo "$ok ok, $failed failed, $skipped skipped"
[ "$failed" -eq 0 ]
