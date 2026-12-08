#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
game=${PZ_GAME:-'/home/cjstorrs/games/Project Zomboid Linux 42.20.0/game/projectzomboid'}
live=${PZ_MODS:-'/home/cjstorrs/games/Project Zomboid Linux 42.20.0/user-data/Zomboid/mods'}
mkdir -p "$root/.build"
profile=$(mktemp -d "$root/.build/profile.XXXXXX")
echo "Isolated test profile: $profile"
mkdir -p "$profile/mods" "$profile/classes"
cp -r "$root/tests/game/DiskProbe" "$profile/mods/"
probe="$profile/mods/DiskProbe/42.22"
mkdir -p "$probe/media/java"
javac -cp "$game/projectzomboid.jar" -d "$profile/classes" "$root/tests/game/ProbeBridge.java"
jar cf "$probe/media/java/Probe.jar" -C "$profile/classes" com
ln -s "$root" "$profile/mods/cjsDiskStorage"
for name in ZombieBuddy SaucedCarts NeatUI_Framework Neat_Crafting cjsLinuxPathCompat; do ln -s "$live/$name" "$profile/mods/$name"; done
touch "$profile/mods/reset-mods-42_00.txt"
cat >"$profile/mods/default.txt" <<'LIST'
VERSION = 1,
mods
{
    mod = ZombieBuddy,
    mod = NeatUI_Framework,
    mod = Neat_Crafting,
    mod = SaucedCarts,
    mod = cjsLinuxPathCompat,
    mod = cjsDiskStorage,
    mod = DiskProbe,
}
maps
{
}
LIST
if [[ ${PZ_TEST_BUILD_BUY:-0} == 1 ]]; then
    for name in SurvivalBuildMode survivalBuildModeCjsTweaks; do
        ln -s "$live/$name" "$profile/mods/$name"
        sed -i "/mod = cjsDiskStorage,/i\    mod = $name," "$profile/mods/default.txt"
    done
fi
if [[ ${PZ_TEST_VANILLA:-0} == 1 ]]; then sed -i '/mod = Neat_Crafting,/d' "$profile/mods/default.txt"; fi
if [[ ${PZ_TEST_VIEWPOINT:-0} == 1 ]]; then
    ln -s "$live/Viewpoint" "$profile/mods/Viewpoint"
    sed -i '/mod = cjsDiskStorage,/i\    mod = Viewpoint,' "$profile/mods/default.txt"
fi
grep -E '^(version|termsOfServiceVersion|tutorialDone|fontSize)=' "$(dirname "$live")/options.ini" >"$profile/options.ini"
printf 'width=1024\nheight=768\nfullScreen=false\nshowSurvivalGuide=false\n' >>"$profile/options.ini"
cd "$game"
run_game() {
timeout 240 xvfb-run -a -s '-screen 0 1024x768x24 +extension GLX' bash -eu -c '
    export ALSOFT_DRIVERS=null
    ./jre64/bin/java --enable-native-access=ALL-UNNAMED --add-exports=java.base/jdk.internal.misc=ALL-UNNAMED \
        -Xmx8g -Dzomboid.steam=0 -Djava.library.path=natives/ -Djava.awt.headless=true \
        -javaagent:ZombieBuddy.jar=policy=allow-all -cp .:projectzomboid.jar zombie.gameStates.MainScreenState \
        "-cachedir=$1" -nosound -debug >"$1/runtime.log" 2>&1 &
    pid=$!
    trap "kill $pid 2>/dev/null || true" EXIT
    while kill -0 "$pid" 2>/dev/null; do
        if grep -q "DISKPROBE $2" "$1/console.txt" 2>/dev/null; then
            if [[ "$2" == PASS ]] && command -v import >/dev/null; then
                import -window root "$1/terminal.png"
            fi
            grep DISKPROBE "$1/console.txt"
            exit 0
        fi
        if grep -q "Lua((MOD:Disk Probe)).*lua:" "$1/console.txt" 2>/dev/null; then exit 1; fi
        if grep -q "game loading took" "$1/console.txt" 2>/dev/null && ! grep -q "binkId: 3" "$1/console.txt"; then
            xdotool mousemove 512 575 mousedown 1
            sleep 0.4
            xdotool mouseup 1
        fi
        sleep 1
    done
    exit 1
' bash "$profile" "$1"
}
if [[ ${PZ_TEST_VIEWPOINT:-0} == 1 ]]; then
    run_game "Viewpoint use opened the aimed drive"
    exit 0
fi
if [[ ${PZ_TEST_BUILD_BUY:-0} == 1 ]]; then
    run_game "BuildBuy SAVED"
else
    run_game SAVED
fi
mv "$profile/console.txt" "$profile/first-run.log"
if [[ ${PZ_TEST_BUILD_BUY:-0} == 1 ]]; then
    cp "$root/tests/game/BuildBuyResume.lua" "$probe/media/lua/client/Probe.lua"
else
    cp "$root/tests/game/Resume.lua" "$probe/media/lua/client/Probe.lua"
fi
save_name=$(head -1 "$profile/latestSave.ini" | tr -d '\r')
cp "$profile/mods/default.txt" "$profile/Saves/Sandbox/$save_name/mods.txt"
run_game PASS
