#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=${1:-"$ROOT/restored"}
source "$WORK/env.sh"
cd "$WORK/build/bin"
mkdir -p "$WORK/qa-battles"
check() {
  local name=$1; shift
  timeout 60 ./generic_driver "$@" > "$WORK/qa-battles/$name.log" 2>&1
  grep -q '^PASS complete AI battle$' "$WORK/qa-battles/$name.log"
  grep '^AI_SUMMARY' "$WORK/qa-battles/$name.log"
}
check dragonfly 1337 battle core:fireDragonFly core:pikeman 10 50
check ranged 2026 battle core:archer core:griffin 40 15
check high-tier 42 battle core:angel core:blackDragon 6 6
check ranged2 99 battle core:monk core:orc 20 40
QA_MULTI=1 check multi 777 battle core:fireDragonFly core:pikeman 10 50
QA_SIEGE=1 check siege 888 battle core:crusader core:archer 25 40
QA_RANK=3 check stack-rank 444 battle core:archer core:pikeman 40 50
printf '%s\n' '1337 battle core:fireDragonFly core:pikeman 10 50' '2026 battle core:archer core:griffin 40 15' | timeout 60 ./generic_driver batch > "$WORK/qa-battles/batch.log" 2>&1
[[ $(grep -c '^PASS complete AI battle$' "$WORK/qa-battles/batch.log") == 2 ]]
grep '^AI_SUMMARY' "$WORK/qa-battles/batch.log"
timeout 60 ./generic_driver 1234 map > "$WORK/qa-battles/map.log" 2>&1
grep -q '^PASS RMG populated both towns and heroes$' "$WORK/qa-battles/map.log"
echo 'PASS: 9 completed AI battles and basic RMG smoke.'
