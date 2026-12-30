#!/usr/bin/env bash
# Tests for paper-size, multifeed and blank-skip scanimage arguments.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scansnap"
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

assert_has() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ " $haystack " == *" $needle "* ]]; then pass "$msg"
  else fail "$msg (missing '$needle' in: $haystack)"
  fi
}

assert_lacks() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ " $haystack " == *" $needle "* ]]; then fail "$msg (found '$needle' in: $haystack)"
  else pass "$msg"
  fi
}

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/scansnap-options.XXXXXX")"
MOCK_BIN="$WORKDIR/bin"
MOCK_LOG="$WORKDIR/scanimage.log"
CACHE="$WORKDIR/cache"
mkdir -p "$MOCK_BIN" "$CACHE"

cat >"$MOCK_BIN/scanimage" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"${MOCK_LOG:?}"
if [[ ${1:-} == "-L" ]]; then
  echo "device \`fujitsu:ScanSnap iX500:1298313' is a FUJITSU ScanSnap iX500 scanner"
  exit 0
fi
if [[ " $* " == *" -A "* || " $* " == *" --all-options "* ]]; then
  if [[ ${MOCK_PROFILE:-ix500} == "minimal" ]]; then
    cat <<'OPTS'
    --source ADF Front|ADF Back|ADF Duplex [ADF Duplex]
    --mode Lineart|Gray|Color [Color]
    --resolution 50..600dpi [300]
    --page-width 0..221.121mm [215.872]
    --page-height 0..876.695mm [279.364]
    -x 0..215.872mm [215.872]
    -y 0..279.364mm [279.364]
OPTS
    exit 0
  fi
  cat <<'OPTS'
    --source ADF Front|ADF Back|ADF Duplex [ADF Duplex]
    --mode Lineart|Gray|Color [Color]
    --resolution 50..600dpi [300]
    --page-width 0..221.121mm [215.872]
    --page-height 0..876.695mm [279.364]
    -x 0..215.872mm [215.872]
    -y 0..279.364mm [279.364]
    --ald[=(yes|no)] [no] [advanced]
    --df-action Default|Continue|Stop [Default]
    --df-skew[=(yes|no)] [inactive]
    --df-thickness[=(yes|no)] [inactive]
    --df-length[=(yes|no)] [inactive]
    --swcrop[=(yes|no)] [no] [advanced]
    --swdeskew[=(yes|no)] [no] [advanced]
    --swskip 0..100% [0]
    --swdespeck 0..9 [0]
OPTS
  exit 0
fi
echo "unexpected scanimage invocation: $*" >&2
exit 99
EOF
chmod +x "$MOCK_BIN/scanimage"
printf '#!/usr/bin/env bash\nexit 0\n' >"$MOCK_BIN/magick"
printf '#!/usr/bin/env bash\nexit 0\n' >"$MOCK_BIN/tesseract"
chmod +x "$MOCK_BIN/magick" "$MOCK_BIN/tesseract"

export PATH="$MOCK_BIN:$PATH"
export MOCK_LOG
export XDG_CACHE_HOME="$CACHE"
export SCANSNAP_DUMP_SCAN_ARGS=1
export MOCK_PROFILE=ix500

dump_args() {
  : >"$MOCK_LOG"
  SCANSNAP_DEVICE="fujitsu:ScanSnap iX500:1298313" "$SCRIPT" "$@" >"$WORKDIR/out" 2>"$WORKDIR/err"
  tr '\n' ' ' <"$WORKDIR/out" | sed 's/[[:space:]]*$//'
}

args="$(dump_args)"
assert_has "$args" "--page-width 215.872" "default keeps letter width"
assert_has "$args" "--page-height 876.695" "default Auto uses the device max page height"
assert_has "$args" "-y 876.695" "default Auto sets scan height to match"
assert_has "$args" "--ald=yes" "default Auto enables automatic length detection"
assert_has "$args" "--swcrop=yes" "default Auto keeps software crop as a fallback"
assert_lacks "$args" "--df-action" "default multifeed leaves the backend default (Stop behaviour)"
assert_lacks "$args" "--swskip=1" "default skip-blank Off does not pass --swskip=1"
if [[ $args == *"--swskip"* ]]; then fail "default skip-blank Off passes no --swskip (got: $args)"
else pass "default skip-blank Off passes no --swskip"
fi
assert_eq "$(grep -c -- ' -A' "$MOCK_LOG" || true)" "1" "probes device options once"

args="$(dump_args)"
assert_eq "$(grep -c -- ' -A' "$MOCK_LOG" || true)" "0" "second scan reuses the cached option list"

args="$(dump_args --paper letter)"
assert_has "$args" "--page-height 279.364" "Letter uses 279.364 mm"
assert_has "$args" "-y 279.364" "Letter sets scan height to match"
assert_lacks "$args" "--page-height 876.695" "Letter does not use the long-page height"

args="$(dump_args --paper legal)"
assert_has "$args" "--page-height 355.6" "Legal uses 355.6 mm"
assert_has "$args" "-y 355.6" "Legal sets scan height to match"

args="$(dump_args --multifeed continue)"
assert_has "$args" "--df-action Continue" "Continue sets df-action Continue"
assert_has "$args" "--df-thickness=yes" "Continue arms thickness detection"
assert_has "$args" "--df-length=yes" "Continue arms length detection"

args="$(dump_args --multifeed off)"
assert_has "$args" "--df-action Continue" "Off still sets Continue so a double feed does not abort"
assert_has "$args" "--df-thickness=no" "Off disables thickness detection"
assert_has "$args" "--df-length=no" "Off disables length detection"
assert_lacks "$args" "--df-thickness=yes" "Off does not arm thickness detection"

args="$(dump_args --multifeed stop)"
assert_lacks "$args" "--df-action" "Stop matches current behaviour and omits df-action"

args="$(dump_args --skip-blank on)"
assert_has "$args" "--swskip=5" "Skip blank pages On uses 5 percent"

export MOCK_PROFILE=minimal
rm -rf "$CACHE/scansnap"
args="$(dump_args --paper auto --multifeed continue --skip-blank on)"
assert_has "$args" "--page-height 876.695" "minimal device still gets Auto page height when reported"
assert_lacks "$args" "--ald=yes" "minimal device is not passed --ald"
assert_lacks "$args" "--df-action" "minimal device is not passed --df-action"
assert_lacks "$args" "--swcrop=yes" "minimal device is not passed --swcrop"
if [[ $args == *"--swskip"* ]]; then fail "minimal device is not passed --swskip (got: $args)"
else pass "minimal device is not passed --swskip"
fi

echo
echo "$PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
