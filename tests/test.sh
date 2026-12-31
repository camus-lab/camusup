#!/bin/sh
# End-to-end tests against a loopback server. Usage: sh tests/test.sh [shell]
set -u

SHELL_UNDER_TEST=${1:-sh}
CAMUSUP=$(cd "$(dirname "$0")/.." && pwd)/camusup
PORT=${CAMUSUP_TEST_PORT:-8765}
work=$(mktemp -d)
work=$(cd "$work" && pwd -P)
unset CAMUS_SERVER
export CAMUS_HOME="$work/home"
passed=0 failed=0

mkdir "$work/web" "$work/release"
printf '#!/bin/sh\nexec node -e '"'"'console.log("fake camus " + process.version)'"'"'\n' > "$work/release/camus"
chmod 755 "$work/release/camus"
tar -czf "$work/web/client.tar.gz" -C "$work/release" camus
cp "$CAMUSUP" "$work/web/camusup"
echo 'not a script' > "$work/web/broken"
if command -v sha256sum >/dev/null 2>&1; then sum=$(sha256sum "$work/web/client.tar.gz"); else sum=$(shasum -a 256 "$work/web/client.tar.gz"); fi
sum=${sum%% *}
url=http://127.0.0.1:$PORT/client.tar.gz

(cd "$work/web" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) &
server=$!
trap 'kill $server 2>/dev/null; wait $server 2>/dev/null; rm -rf "$work"' EXIT
sleep 1

# manifest <name> <version> <url> <sha256> <node>
manifest() {
  printf '{"demo":{"version":"%s","url":"%s","sha256":"%s","node":"%s"}}\n' "$2" "$3" "$4" "$5" > "$work/$1.json"
}
# expect <label> <exit code> <text in output> <manifest> [camusup args]
expect() {
  label=$1 want=$2 text=$3 name=$4
  shift 4
  out=$(CAMUSUP_MANIFEST="$work/$name.json" "$SHELL_UNDER_TEST" "$CAMUSUP" "$@" 2>&1)
  code=$?
  if [ "$code" = "$want" ] && { [ -z "$text" ] || printf '%s' "$out" | grep -qF -- "$text"; }; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAIL %s (exit %s): %s\n' "$label" "$code" "$out"
  fi
}
# check <label> <command...>
check() {
  label=$1
  shift
  if "$@" >/dev/null 2>&1; then passed=$((passed + 1)); else failed=$((failed + 1)); echo "FAIL $label"; fi
}

manifest good 2026-01-01.1 "$url" "$sum" 24.19.0
manifest newer 2026-01-02.1 "$url" "$sum" 24.19.0
manifest badsum 2026-01-03.1 "$url" "$(printf '%064d' 0)" 24.19.0
manifest changed 2026-01-01.1 "$url" "$(printf '%064d' 1)" 24.19.0
manifest http 2026-01-03.1 http://example.com/client.tar.gz "$sum" 24.19.0
manifest userinfo 2026-01-03.1 "http://127.0.0.1:80@example.com/client.tar.gz" "$sum" 24.19.0
manifest inject "1;touch $work/pwned" "$url" "$sum" 24.19.0
manifest traversal ../../escape "$url" "$sum" 24.19.0
manifest node 2026-01-03.1 "$url" "$sum" 25.0.0
manifest missing 2026-01-03.1 "http://127.0.0.1:$PORT/missing.tar.gz" "$sum" 24.19.0
echo '{}' > "$work/empty.json"
echo 'not json' > "$work/garbage.json"

expect "usage" 0 "camusup <campaign>" good
expect "version" 0 "camusup 0." good --version
expect "unknown flag" 2 "" good --nope
expect "too many arguments" 2 "" good a b
expect "empty list" 0 "" good list
expect "empty manifest" 1 "available: none yet" empty demo
expect "unknown campaign" 1 "available: demo" good other
expect "invalid campaign name" 1 "invalid campaign name" good 'bad name'
expect "garbage manifest" 1 "not valid" garbage demo
expect "wrong sha256" 1 "failed its sha256 check" badsum demo
check "nothing installed after wrong sha256" test ! -e "$CAMUS_HOME/versions"
expect "plain http url" 1 "invalid url" http demo
expect "userinfo url" 1 "invalid url" userinfo demo
expect "shell injection in version" 1 "invalid version" inject demo
check "injection did not run" test ! -e "$work/pwned"
expect "path traversal in version" 1 "invalid version" traversal demo
expect "other node version" 1 "needs Node 25.0.0" node demo
expect "missing archive" 22 "" missing demo
check "no temp directories left" sh -c "! ls -A '$CAMUS_HOME' | grep -q '^\.tmp'"

expect "install" 0 "demo 2026-01-01.1 is active" good demo
check "installed cli runs on the pinned node" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
expect "no silent legacy join" 1 "does not support workspace join" good join demo
expect "reject duplicate campaign options" 1 "duplicate rung" good join demo --rung low --rung high
expect "flag is not a hub" 1 "missing value for --hub" good join demo --hub --help
expect "flag is not a rung" 1 "missing value for --rung" good join demo --rung -h
expect "run requires release" 1 "requires --release" good join demo --run experiment
expect "reinstall" 0 "is active" good demo
check "reinstall downloads nothing" sh -c "! CAMUSUP_MANIFEST='$work/good.json' '$SHELL_UNDER_TEST' '$CAMUSUP' demo | grep -q downloading"
expect "same version with another sha256" 1 "different sha256" changed demo
expect "newer version" 0 "demo 2026-01-02.1 is active" newer demo
expect "list marks the active release" 0 "* demo 2026-01-02.1" good list
expect "list keeps the older release" 0 "  demo 2026-01-01.1" good list
expect "switch back" 0 "demo 2026-01-01.1 is active" good demo
expect "failed update" 1 "failed its sha256 check" badsum demo
check "failed update keeps the active release" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "cli still runs after a failed update" "$CAMUS_HOME/bin/camus"

CAMUS_HOME=relative expect "relative CAMUS_HOME" 1 "absolute path" good demo
CAMUS_HOME="$work/with space" expect "CAMUS_HOME with a space" 0 "is active" good demo
check "cli runs from a path with a space" "$work/with space/bin/camus"

CAMUSUP_SELF_URL=http://127.0.0.1:$PORT/camusup expect "self update" 0 "installed camusup 0." good update
check "self update installs the script" cmp "$CAMUSUP" "$CAMUS_HOME/bin/camusup"
CAMUSUP_SELF_URL=http://127.0.0.1:$PORT/broken expect "self update rejects a non-script" 1 "not a valid script" good update
check "rejected update keeps the script" cmp "$CAMUSUP" "$CAMUS_HOME/bin/camusup"
out=$(CAMUS_HOME="$work/piped" CAMUSUP_SELF_URL=http://127.0.0.1:$PORT/camusup "$SHELL_UNDER_TEST" -s -- update < "$CAMUSUP" 2>&1)
check "piped install" test -x "$work/piped/bin/camusup"

mkdir "$work/workspace"
cd "$work/workspace" || exit 1
echo demo > "$work/release/JOIN_V1"
cat > "$work/release/camus" <<'EOF'
#!/bin/sh
echo "$*"
[ "$*" != "join --init demo --hub http://127.0.0.1 --rung missing" ] || exit 7
case "$*" in *uncommitted) exit 0 ;; esac
mkdir -p .camus
printf '{"activationId":"%s"}\n' "$CAMUSUP_ACTIVATION_ID" > .camus/joined.json
EOF
tar -czf "$work/web/join.tar.gz" -C "$work/release" camus JOIN_V1
if command -v sha256sum >/dev/null 2>&1; then sum=$(sha256sum "$work/web/join.tar.gz"); else sum=$(shasum -a 256 "$work/web/join.tar.gz"); fi
manifest scoped 2026-01-04.1 "http://127.0.0.1:$PORT/join.tar.gz" "${sum%% *}" 24.19.0
CAMUS_SERVER=https://other.example expect "reject conflicting environment" 1 "CAMUS_SERVER conflicts" scoped join demo
CAMUS_SERVER=https://other.example expect "reject conflicting explicit hub" 1 "CAMUS_SERVER conflicts" scoped join demo --hub http://127.0.0.1
unset CAMUS_SERVER
check "conflict keeps launcher" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
expect "zero exit without workspace commit" 1 "did not commit" scoped join demo --rung uncommitted
check "missing commit preserves active version" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "missing commit clears pending transaction" test ! -e "$CAMUS_HOME/pending-join.json"
expect "join fails" 7 "" scoped join demo --hub http://127.0.0.1 --rung missing
check "failed join preserves active version" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "failed join preserves launcher" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
CAMUS_SERVER="http://127.0.0.1:$PORT/" expect "join forwards target" 0 "join --init demo@v1.0 --hub http://127.0.0.1:$PORT --rung low --run default" scoped join demo --release v1.0 --rung low --run default
check "activate after join" grep -qx "demo 2026-01-04.1" "$CAMUS_HOME/active"

# Exercise both sides of an interruption between workspace commit and marker replacement.
printf '{"id":"attempt","release":"demo 2026-01-01.1","workspace":"%s/joined.json"}\n' "$work" > "$work/pending"
echo '{"activationId":"earlier"}' > "$work/joined.json"
cp "$work/pending" "$CAMUS_HOME/pending-join.json"
expect "interruption before workspace commit keeps old version" 0 "* demo 2026-01-04.1" scoped list
check "pre-commit journal cleared" test ! -e "$CAMUS_HOME/pending-join.json"
echo '{"activationId":"attempt"}' > "$work/joined.json"
cp "$work/pending" "$CAMUS_HOME/pending-join.json"
check "launcher finishes interrupted workspace commit" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
check "launcher and marker agree after recovery" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "post-commit journal cleared" test ! -e "$CAMUS_HOME/pending-join.json"
expect "recovered release remains active" 0 "* demo 2026-01-01.1" scoped list

unset CAMUS_SERVER
original_dir=$PWD
mkdir -p "$work/broken-workspace/.camus"
for bad in '{' 'null' '[]'; do
  cd "$work/broken-workspace" || exit 1
  echo "$bad" > .camus/joined.json
  expect "failed switch with invalid workspace" 7 "Kept previous selection" scoped join demo --hub http://127.0.0.1 --rung missing
  cd "$original_dir" || exit 1
  check "quarantined invalid transaction" test -f "$CAMUS_HOME/unresolved-join.json"
  check "no pending global transaction" test ! -e "$CAMUS_HOME/pending-join.json"
  expect "healthy workspace can list" 0 "* demo 2026-01-01.1" scoped list
  check "healthy workspace can launch" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
done
expect "healthy workspace can rejoin" 0 "is active" scoped join demo

# Hold a second cache miss until the first install has completed. Its staged tree
# must not replace the first install or remove files in use by the first client.
mkdir "$work/shim"
cat > "$work/shim/curl" <<'EOF'
#!/bin/sh
touch "$TEST_ROOT/waiting"
i=0
while [ "$i" -lt 200 ]; do
  i=$((i + 1))
  if [ -f "$TEST_ROOT/go" ]; then exec "$REAL_CURL" "$@"; fi
  sleep 0.1
done
exit 1
EOF
chmod +x "$work/shim/curl"
export CAMUS_HOME="$work/cold"
REAL_CURL=$(command -v curl)
export REAL_CURL
TEST_ROOT="$work" PATH="$work/shim:$PATH" CAMUSUP_MANIFEST="$work/scoped.json" "$SHELL_UNDER_TEST" "$CAMUSUP" join demo > "$work/slow" 2>&1 &
slow=$!
i=0
while [ "$i" -lt 200 ]; do
  i=$((i + 1))
  [ ! -f "$work/waiting" ] || break
  sleep 0.05
done
check "two cold downloads overlap" test -f "$work/waiting"
expect "first cold join" 0 "is active" scoped join demo
dest="$CAMUS_HOME/versions/demo/2026-01-04.1"
touch "$dest/in-use"
touch "$work/go"
check "second cold join" wait "$slow"
check "existing installation preserved" test -f "$dest/in-use"

echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
