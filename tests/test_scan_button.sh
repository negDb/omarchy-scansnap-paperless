#!/usr/bin/env bash
# Tests for the scan-button helper against a mock scanimage.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HELPER="$ROOT/scan-button"
PASS=0
FAIL=0
WORKDIR=""

cleanup() {
  [[ -n "${WORKDIR}" && -d "${WORKDIR}" ]] && rm -rf "$WORKDIR"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; FAIL=$((FAIL + 1)); }
pass() { echo "PASS: $*"; PASS=$((PASS + 1)); }

assert_eq() {
  local got="$1" want="$2" msg="$3"
  if [[ "$got" == "$want" ]]; then pass "$msg"
  else fail "$msg (got '$got', want '$want')"
  fi
}

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/scan-button-test.XXXXXX")"
MOCK_BIN="$WORKDIR/bin"
MOCK_LOG="$WORKDIR/scanimage.log"
mkdir -p "$MOCK_BIN"

cat >"$MOCK_BIN/scanimage" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"${MOCK_LOG:?}"
if [[ ${1:-} == "-L" ]]; then
  if [[ ${MOCK_LIST_FAIL:-} == 1 ]]; then exit 1; fi
  if [[ ${MOCK_GONE:-} == 1 ]]; then
    echo "No scanners were identified."
    exit 0
  fi
  echo "device \`fujitsu:ScanSnap iX500:3871' is a FUJITSU ScanSnap iX500 scanner"
  exit 0
fi
if [[ " $* " == *" -A "* || " $* " == *" --all-options "* ]]; then
  if [[ ${MOCK_READ_SLEEP:-} != "" ]]; then sleep "$MOCK_READ_SLEEP"; fi
  if [[ ${MOCK_READ_FAIL:-} == 1 ]]; then exit 1; fi
  if [[ ${MOCK_NO_SENSOR:-} == 1 ]]; then
    echo "    --page-loaded[=(yes|no)] [yes] [hardware]"
    exit 0
  fi
  state=${MOCK_SCAN:-no}
  echo "    --scan[=(yes|no)] [$state] [hardware]"
  echo "        Scan button"
  exit 0
fi
echo "unexpected scanimage invocation: $*" >&2
exit 99
EOF
chmod +x "$MOCK_BIN/scanimage"

export PATH="$MOCK_BIN:$PATH"
export MOCK_LOG
export SCAN_BUTTON_LIST_SECONDS=2
export SCAN_BUTTON_READ_SECONDS=2
export MOCK_SCAN=no
export MOCK_GONE=0
export MOCK_LIST_FAIL=0
export MOCK_READ_FAIL=0
export MOCK_NO_SENSOR=0
export MOCK_READ_SLEEP=""

run_helper() {
  local rc=0
  : >"$MOCK_LOG"
  set +e
  "$HELPER" "$@" >"$WORKDIR/out" 2>"$WORKDIR/err"
  rc=$?
  set -e
  printf '%s' "$rc"
}

# --- idle / pressed ---------------------------------------------------------
export MOCK_SCAN=no
rc="$(run_helper)"
assert_eq "$rc" "0" "idle sensor exits 0"
assert_eq "$(cat "$WORKDIR/out")" "idle" "idle sensor prints idle"
assert_eq "$(grep -c -- '-L' "$MOCK_LOG" || true)" "1" "discovers the device with scanimage -L"
assert_eq "$(grep -c -- '-A' "$MOCK_LOG" || true)" "1" "reads sensors with scanimage -A"
assert_eq "$(grep -cE -- '--format|--batch|scanimage fujitsu' "$MOCK_LOG" || true)" "0" "never starts a scan"

export MOCK_SCAN=yes
rc="$(run_helper "fujitsu:ScanSnap iX500:3871")"
assert_eq "$rc" "0" "pressed sensor exits 0"
assert_eq "$(cat "$WORKDIR/out")" "pressed" "pressed sensor prints pressed"
assert_eq "$(grep -c -- '-L' "$MOCK_LOG" || true)" "0" "cached device skips scanimage -L"
assert_eq "$(grep -F -- "-d fujitsu:ScanSnap iX500:3871 -A" "$MOCK_LOG" || true)" "-d fujitsu:ScanSnap iX500:3871 -A" "opens the given device only to list options"

# --- gone / errors ----------------------------------------------------------
export MOCK_SCAN=no
export MOCK_GONE=1
rc="$(run_helper)"
assert_eq "$rc" "2" "missing scanner exits 2"
assert_eq "$(cat "$WORKDIR/out")" "gone" "missing scanner prints gone"
export MOCK_GONE=0

export MOCK_LIST_FAIL=1
rc="$(run_helper)"
assert_eq "$rc" "2" "scanimage -L failure exits 2"
assert_eq "$(cat "$WORKDIR/out")" "gone" "scanimage -L failure prints gone"
export MOCK_LIST_FAIL=0

export MOCK_READ_FAIL=1
rc="$(run_helper "fujitsu:ScanSnap iX500:3871")"
assert_eq "$rc" "2" "scanimage -A failure exits 2"
assert_eq "$(cat "$WORKDIR/out")" "gone" "scanimage -A failure prints gone"
export MOCK_READ_FAIL=0

export MOCK_NO_SENSOR=1
rc="$(run_helper "fujitsu:ScanSnap iX500:3871")"
assert_eq "$rc" "3" "missing --scan option exits 3"
assert_eq "$(cat "$WORKDIR/out")" "unsupported" "missing --scan option prints unsupported"
export MOCK_NO_SENSOR=0

# --- safety -----------------------------------------------------------------
rc="$(run_helper "fujitsu:ScanSnap iX500:3871; rm -rf /")"
assert_eq "$rc" "1" "rejects a device string with shell metacharacters"
assert_eq "$(cat "$MOCK_LOG")" "" "invalid device never runs scanimage"

rc="$(run_helper "epson:foo")"
assert_eq "$rc" "1" "rejects a non-fujitsu device"

export MOCK_READ_SLEEP=3
rc="$(run_helper "fujitsu:ScanSnap iX500:3871")"
assert_eq "$rc" "2" "slow sensor read times out as gone"
assert_eq "$(cat "$WORKDIR/out")" "gone" "slow sensor read prints gone"
export MOCK_READ_SLEEP=""

echo
echo "$PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
