#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
game=${PZ_GAME:-'/home/cjstorrs/games/Project Zomboid Linux 42.20.0/game/projectzomboid'}
mkdir -p .build/classes
javac -classpath "$game/projectzomboid.jar:$game/ZombieBuddy.jar" -d .build/classes src/*.java
jar --create --file 42.22/media/java/DiskStorage.jar --date=2024-01-01T00:00:00Z -C .build/classes com
