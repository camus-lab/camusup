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

cat > "$work/server.py" <<'PYSERVER'
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import sys

class Handler(SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/api/v1/join-targets/" + "2" * 64 + ".json":
            self.send_error(410, "run unavailable")
            return
        super().do_GET()

    def log_message(self, *_args):
        pass

ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
PYSERVER
(cd "$work/web" && exec python3 "$work/server.py" "$PORT" >/dev/null 2>&1) &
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
expect "directory cannot join a workspace" 1 "exact immutable Hub join URL" good join demo
expect "join rejects selector flags" 2 "camusup join" good join demo --rung low
expect "wrong Alpen origin" 1 "exact immutable Hub join URL" good join https://example.org/alpen-v2/v2.2/join
expect "unknown Alpen run" 1 "exact immutable Hub join URL" good join https://camushub.onrender.com/alpen-v2/v2.3/join
expect "Alpen selects the manifest client" 1 "no release for campaign 'alpen-statediff'" good join https://camushub.onrender.com/alpen-v2/v2.2/join
expect "reinstall" 0 "is active" good demo
check "reinstall downloads nothing" sh -c "! CAMUSUP_MANIFEST='$work/good.json' '$SHELL_UNDER_TEST' '$CAMUSUP' demo | grep -q downloading"
expect "same version with another sha256" 1 "different archive sha256" changed demo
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
revision=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
printf '%s\n' demo > "$work/release/JOIN_V1"
printf '%s\n' "$revision" > "$work/release/REVISION"
cat > "$work/release/camus" <<'EOF'
#!/bin/sh
[ "$CAMUSUP_ARCHIVE_SHA256" = "$EXPECTED_ARCHIVE_SHA256" ] || exit 8
echo "$*"
case "$*" in *'--rung missing '*) exit 7 ;; *'--rung uncommitted '*) exit 0 ;; esac
mkdir -p .camus
printf '{"activationId":"%s"}\n' "$CAMUSUP_ACTIVATION_ID" > .camus/joined.json
EOF
tar -czf "$work/web/join.tar.gz" -C "$work/release" camus JOIN_V1 REVISION
if command -v sha256sum >/dev/null 2>&1; then sum=$(sha256sum "$work/web/join.tar.gz"); else sum=$(shasum -a 256 "$work/web/join.tar.gz"); fi
sum=${sum%% *}
export EXPECTED_ARCHIVE_SHA256="$sum"
mkdir -p "$work/web/contributor"
cp "$work/web/join.tar.gz" "$work/web/contributor/$revision-$sum.tar.gz"
# Each fixture uses the same archive with a different immutable campaign target.
join_target() {
  python3 - "$work/web" "$PORT" "$revision" "$sum" "$1" "${2:-$sum}" "${3:-}" "${4:-}" "${5:-v1.0}" "${6:-cccccccccccccccccccccccccccccccc}" <<'PYTARGET'
import hashlib, json, pathlib, sys
root, port, revision, actual_sha, rung, archive_sha, archive_url, hub, release, incarnation = sys.argv[1:]
origin = f"http://127.0.0.1:{port}"
data = dict(schemaVersion=1, hub=hub or origin, campaignId="demo", rung=rung,
            release=release, run="default", runIncarnation=incarnation, evaluationRevision="b"*64,
            archiveUrl=archive_url or f"{origin}/contributor/{revision}-{archive_sha}.tar.gz",
            archiveSha256=archive_sha, clientRevision=revision)
if incarnation == "omit":
    del data["runIncarnation"]
raw = json.dumps(data, separators=(",", ":")).encode()
digest = hashlib.sha256(raw).hexdigest()
path = pathlib.Path(root) / "api/v1/join-targets" / f"{digest}.json"
path.parent.mkdir(parents=True, exist_ok=True)
path.write_bytes(raw)
print(f"{origin}/api/v1/join-targets/{digest}.json")
PYTARGET
}
join_low=$(join_target low)
join_missing=$(join_target missing)
join_uncommitted=$(join_target uncommitted)
join_unversioned=$(join_target low "$sum" "" "" unversioned)
join_bad_incarnation=$(join_target low "$sum" "" "" v1.0 invalid)
join_missing_incarnation=$(join_target low "$sum" "" "" v1.0 omit)
join_other_hub=$(join_target low "$sum" "" https://other.example)
join_other_archive=$(join_target low "$sum" "https://other.example/contributor/$revision-$sum.tar.gz")
bad_sum=$(printf '%064d' 0)
cp "$work/web/join.tar.gz" "$work/web/contributor/$revision-$bad_sum.tar.gz"
join_bad_archive=$(join_target low "$bad_sum")
join_tampered=$(join_target tampered)
redirect_id=$(printf '%064d' 1)
retired_id=$(python3 -c "print('2'*64)")
mkdir "$work/web/api/v1/join-targets/$redirect_id.json"
printf ' ' >> "$work/web/api/v1/join-targets/${join_tampered##*/}"
expect "reject wrong archive digest" 1 "failed its sha256 check" good join "$join_bad_archive"
expect "reject invalid run incarnation" 1 "invalid join target field" good join "$join_bad_incarnation"
expect "reject missing run incarnation" 1 "unsupported join descriptor" good join "$join_missing_incarnation"
expect "reject tampered descriptor" 1 "descriptor digest mismatch" good join "$join_tampered"
CAMUS_SERVER=https://other.example expect "reject conflicting environment" 1 "CAMUS_SERVER conflicts" good join "$join_low"
unset CAMUS_SERVER
check "conflict keeps launcher" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
expect "reject another Hub in descriptor" 1 "another Hub" good join "$join_other_hub"
expect "reject another archive origin" 1 "another Hub" good join "$join_other_archive"
expect "reject redirect from join URL" 1 "returned HTTP 301" good join "http://127.0.0.1:$PORT/api/v1/join-targets/$redirect_id.json"
expect "reject any-campaign selector" 1 "exact immutable Hub join URL" good join --any-campaign
expect "retired run is unavailable" 1 "run unavailable" good join "http://127.0.0.1:$PORT/api/v1/join-targets/$retired_id.json"
expect "reject missing target" 1 "returned HTTP 404" good join "http://127.0.0.1:$PORT/api/v1/join-targets/$bad_sum.json"
expect "reject directory as join URL" 1 "exact immutable Hub join URL" good join "http://127.0.0.1:$PORT/join.txt"
expect "zero exit without workspace commit" 1 "did not commit" good join "$join_uncommitted"
check "missing commit preserves active version" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "missing commit clears pending transaction" test ! -e "$CAMUS_HOME/pending-join.json"
expect "join fails" 7 "" good join "$join_missing"
check "failed join preserves active version" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "failed join preserves launcher" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
join_id=${join_low##*/}
join_id=${join_id%.json}
CAMUS_SERVER="http://127.0.0.1:$PORT/" expect "join forwards target" 0 "join --init demo@v1.0 --hub http://127.0.0.1:$PORT --rung low --run default --target-id $join_id" good join "$join_low"
check "activate after join" grep -qx "demo $revision" "$CAMUS_HOME/active"
expect "unversioned join omits run flag" 0 "join --init demo --hub http://127.0.0.1:$PORT --rung low --target-id" good join "$join_unversioned"

# Exercise both sides of an interruption between workspace commit and marker replacement.
printf '{"id":"attempt","release":"demo 2026-01-01.1","workspace":"%s/joined.json"}\n' "$work" > "$work/pending"
echo '{"activationId":"earlier"}' > "$work/joined.json"
cp "$work/pending" "$CAMUS_HOME/pending-join.json"
expect "interruption before workspace commit keeps old version" 0 "* demo $revision" good list
check "pre-commit journal cleared" test ! -e "$CAMUS_HOME/pending-join.json"
echo '{"activationId":"attempt"}' > "$work/joined.json"
cp "$work/pending" "$CAMUS_HOME/pending-join.json"
check "launcher finishes interrupted workspace commit" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
check "launcher and marker agree after recovery" grep -qx "demo 2026-01-01.1" "$CAMUS_HOME/active"
check "post-commit journal cleared" test ! -e "$CAMUS_HOME/pending-join.json"
expect "recovered release remains active" 0 "* demo 2026-01-01.1" good list

unset CAMUS_SERVER
original_dir=$PWD
mkdir -p "$work/broken-workspace/.camus"
for bad in '{' 'null' '[]'; do
  cd "$work/broken-workspace" || exit 1
  echo "$bad" > .camus/joined.json
  expect "failed switch with invalid workspace" 7 "Kept previous selection" good join "$join_missing"
  cd "$original_dir" || exit 1
  check "quarantined invalid transaction" test -f "$CAMUS_HOME/unresolved-join.json"
  check "no pending global transaction" test ! -e "$CAMUS_HOME/pending-join.json"
  expect "healthy workspace can list" 0 "* demo 2026-01-01.1" good list
  check "healthy workspace can launch" sh -c "'$CAMUS_HOME/bin/camus' | grep -qx 'fake camus v24.19.0'"
done
expect "healthy workspace can rejoin" 0 "is active" good join "$join_low"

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
TEST_ROOT="$work" PATH="$work/shim:$PATH" CAMUSUP_MANIFEST="$work/good.json" "$SHELL_UNDER_TEST" "$CAMUSUP" join "$join_low" > "$work/slow" 2>&1 &
slow=$!
i=0
while [ "$i" -lt 200 ]; do
  i=$((i + 1))
  [ ! -f "$work/waiting" ] || break
  sleep 0.05
done
check "two cold downloads overlap" test -f "$work/waiting"
expect "first cold join" 0 "is active" good join "$join_low"
dest="$CAMUS_HOME/versions/demo/$revision"
touch "$dest/in-use"
touch "$work/go"
check "second cold join" wait "$slow"
check "existing installation preserved" test -f "$dest/in-use"

echo "$passed passed, $failed failed"
[ "$failed" = 0 ]
