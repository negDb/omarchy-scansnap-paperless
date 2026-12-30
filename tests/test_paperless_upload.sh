#!/usr/bin/env bash
# Integration tests for paperless-upload against tests/mock_paperless.py.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
UPLOADER="$ROOT/paperless-upload"
PASS=0
FAIL=0
WORKDIR=""
MOCK_PID=""

cleanup() {
  if [[ -n "${MOCK_PID}" ]] && kill -0 "$MOCK_PID" 2>/dev/null; then
    kill "$MOCK_PID" 2>/dev/null || true
    wait "$MOCK_PID" 2>/dev/null || true
  fi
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

assert_file() {
  local path="$1" msg="$2"
  if [[ -f "$path" ]]; then pass "$msg"
  else fail "$msg (missing $path)"
  fi
}

assert_missing() {
  local path="$1" msg="$2"
  if [[ ! -e "$path" ]]; then pass "$msg"
  else fail "$msg (still exists $path)"
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" == *"$needle"* ]]; then pass "$msg"
  else fail "$msg (did not find '$needle')"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  if [[ "$haystack" != *"$needle"* ]]; then pass "$msg"
  else fail "$msg (found secret or unexpected text)"
  fi
}

make_pdf() {
  local path="$1"
  printf '%%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%%%EOF\n' >"$path"
  chmod 600 "$path"
}

start_mock() {
  local extra_env=("$@")
  local port_file="$WORKDIR/mock.port"
  rm -f "$port_file"
  env MOCK_PORT=0 MOCK_PORT_FILE="$port_file" MOCK_TOKEN="$TOKEN" "${extra_env[@]}" \
    python3 "$ROOT/tests/mock_paperless.py" >"$WORKDIR/mock.out" 2>"$WORKDIR/mock.err" &
  MOCK_PID=$!
  for _ in $(seq 1 50); do
    [[ -s "$port_file" ]] && break
    sleep 0.05
  done
  [[ -s "$port_file" ]] || { echo "mock server failed to start" >&2; cat "$WORKDIR/mock.err" >&2; exit 1; }
  MOCK_PORT="$(cat "$port_file")"
  PAPERLESS_URL="http://127.0.0.1:${MOCK_PORT}"
}

stop_mock() {
  if [[ -n "${MOCK_PID}" ]] && kill -0 "$MOCK_PID" 2>/dev/null; then
    kill "$MOCK_PID" 2>/dev/null || true
    wait "$MOCK_PID" 2>/dev/null || true
  fi
  MOCK_PID=""
}

run_uploader() {
  local rc=0
  env \
    HOME="$HOME_DIR" \
    PAPERLESS_URL="$PAPERLESS_URL" \
    PAPERLESS_TOKEN_FILE="$TOKEN_FILE" \
    SCAN_OUTPUT_DIR="$OUT_DIR" \
    STATE_DIR="$STATE_DIR" \
    WAIT_FOR_TASK="${WAIT_FOR_TASK:-5}" \
    SETTLE_SECONDS="${SETTLE_SECONDS:-0}" \
    LOCK_WAIT="${LOCK_WAIT:-5}" \
    UPLOAD_TAGS="${UPLOAD_TAGS:-}" \
    UPLOAD_CORRESPONDENT="${UPLOAD_CORRESPONDENT:-}" \
    UPLOAD_DOCUMENT_TYPE="${UPLOAD_DOCUMENT_TYPE:-}" \
    AFTER_UPLOAD="${AFTER_UPLOAD:-archive}" \
    PAPERLESS_AUTO_DELETE="${PAPERLESS_AUTO_DELETE:-Off}" \
    PAPERLESS_AUTO_CLEAR="${PAPERLESS_AUTO_CLEAR:-Off}" \
    PAPERLESS_CLEAR_RETENTION="${PAPERLESS_CLEAR_RETENTION:-7 days}" \
    PAPERLESS_CLEAR_DUPLICATES="${PAPERLESS_CLEAR_DUPLICATES:-Off}" \
    "$UPLOADER" "$@" >"$WORKDIR/stdout" 2>"$WORKDIR/stderr" || rc=$?
  echo "$rc"
}

if [[ ! -x "$UPLOADER" ]]; then
  echo "FAIL: $UPLOADER is missing or not executable" >&2
  exit 1
fi

WORKDIR="$(mktemp -d)"
HOME_DIR="$WORKDIR/home"
OUT_DIR="$WORKDIR/scans"
STATE_DIR="$WORKDIR/state"
TOKEN="supersecrettokenvalue"
TOKEN_FILE="$WORKDIR/token"
mkdir -p "$HOME_DIR" "$OUT_DIR" "$STATE_DIR"
printf '%s\n' "$TOKEN" >"$TOKEN_FILE"
chmod 600 "$TOKEN_FILE"

# --- missing tools ----------------------------------------------------------
toolbin="$WORKDIR/toolbin"
mkdir -p "$toolbin"
# Keep core utilities, hide curl and jq.
for t in bash env date mkdir touch stat chmod tr cat rm mv mktemp flock find sort \
         awk sed grep head tail wc dirname basename pwd sleep python3; do
  src="$(command -v "$t" || true)"
  [[ -n "$src" ]] && ln -sf "$src" "$toolbin/$t"
done
rc=0
env PATH="$toolbin" HOME="$HOME_DIR" PAPERLESS_URL="http://127.0.0.1:9" \
  PAPERLESS_TOKEN_FILE="$TOKEN_FILE" SCAN_OUTPUT_DIR="$OUT_DIR" STATE_DIR="$STATE_DIR" \
  "$UPLOADER" --check >"$WORKDIR/stdout" 2>"$WORKDIR/stderr" || rc=$?
out="$(cat "$WORKDIR/stdout" "$WORKDIR/stderr")"
if [[ "$rc" -eq 1 ]] && grep -qi 'curl' <<<"$out" && grep -qi 'jq' <<<"$out"; then
  pass "missing curl and jq are reported clearly"
else
  fail "missing tools check (rc=$rc, out=$out)"
fi

# --- token file mode --------------------------------------------------------
chmod 644 "$TOKEN_FILE"
start_mock
make_pdf "$OUT_DIR/mode.pdf"
rc="$(run_uploader --file "$OUT_DIR/mode.pdf")"
assert_eq "$rc" "1" "token file mode 644 is a configuration error"
assert_file "$OUT_DIR/mode.pdf" "bad token mode leaves the PDF in place"
chmod 600 "$TOKEN_FILE"
rm -f "$OUT_DIR/mode.pdf"

# --- successful --file upload archives --------------------------------------
UPLOAD_TAGS="Inbox,Scan"
UPLOAD_CORRESPONDENT="Fujitsu"
UPLOAD_DOCUMENT_TYPE="Letter"
AFTER_UPLOAD="archive"
make_pdf "$OUT_DIR/ok.pdf"
rc="$(run_uploader --file "$OUT_DIR/ok.pdf")"
assert_eq "$rc" "0" "successful --file upload exits 0"
assert_missing "$OUT_DIR/ok.pdf" "successful upload moves the PDF out of the top folder"
assert_file "$OUT_DIR/sent/ok.pdf" "successful upload archives to sent/"
log="$(cat "$STATE_DIR/upload.log" 2>/dev/null || true)"
err="$(cat "$WORKDIR/stderr")"
assert_not_contains "$log$err$(cat "$WORKDIR/stdout")" "$TOKEN" "token is never logged or echoed"
unset UPLOAD_TAGS UPLOAD_CORRESPONDENT UPLOAD_DOCUMENT_TYPE

# --- delete only after accept ----------------------------------------------
AFTER_UPLOAD="delete"
make_pdf "$OUT_DIR/del.pdf"
rc="$(run_uploader --file "$OUT_DIR/del.pdf")"
assert_eq "$rc" "0" "delete-after-upload success exits 0"
assert_missing "$OUT_DIR/del.pdf" "delete-after-upload removes the local copy after accept"
AFTER_UPLOAD="archive"

# --- Paperless 3.x lowercase task status ------------------------------------
stop_mock
start_mock MOCK_API_SHAPE=3 MOCK_TASK_STATUS=success
AFTER_UPLOAD="delete"
make_pdf "$OUT_DIR/v3.pdf"
rc="$(run_uploader --file "$OUT_DIR/v3.pdf")"
assert_eq "$rc" "0" "Paperless 3.x success status confirms the upload"
assert_missing "$OUT_DIR/v3.pdf" "Paperless 3.x success deletes the local copy when auto-delete is on"
assert_missing "$OUT_DIR/sent/v3.pdf" "Paperless 3.x success does not fall back to sent/"
log="$(cat "$STATE_DIR/upload.log" 2>/dev/null || true)"
assert_contains "$log" "document id 4058" "Paperless 3.x document id is read from result_data/related_document_ids"

stop_mock
start_mock MOCK_API_SHAPE=3 MOCK_TASK_STATUS=failure MOCK_TASK_RESULT="duplicate document detected"
AFTER_UPLOAD="archive"
make_pdf "$OUT_DIR/v3dup.pdf"
rc="$(run_uploader --file "$OUT_DIR/v3dup.pdf")"
assert_eq "$rc" "0" "Paperless 3.x duplicate failure is treated as handled"
assert_file "$OUT_DIR/duplicates/v3dup.pdf" "Paperless 3.x duplicate moves the file to duplicates/"

stop_mock
start_mock MOCK_API_SHAPE=3 MOCK_TASK_STATUS=failure MOCK_TASK_RESULT="OCR failed"
make_pdf "$OUT_DIR/v3fail.pdf"
rc="$(run_uploader --file "$OUT_DIR/v3fail.pdf")"
assert_eq "$rc" "3" "Paperless 3.x failure exits 3"
assert_file "$OUT_DIR/v3fail.pdf" "Paperless 3.x failure leaves the PDF in place"
AFTER_UPLOAD="archive"

# --- HTTP 500 leaves the file ----------------------------------------------
stop_mock
start_mock MOCK_POST_STATUS=500 MOCK_POST_BODY='{"detail":"boom"}'
make_pdf "$OUT_DIR/fail.pdf"
rc="$(run_uploader --file "$OUT_DIR/fail.pdf")"
assert_eq "$rc" "3" "failed upload exits 3"
assert_file "$OUT_DIR/fail.pdf" "failed upload leaves the PDF in the output folder"
assert_missing "$OUT_DIR/sent/fail.pdf" "failed upload does not archive"

AFTER_UPLOAD="delete"
make_pdf "$OUT_DIR/fail-del.pdf"
rc="$(run_uploader --file "$OUT_DIR/fail-del.pdf")"
assert_eq "$rc" "3" "delete-after-upload still exits 3 when Paperless rejects the file"
assert_file "$OUT_DIR/fail-del.pdf" "delete-after-upload leaves the file when upload fails"
AFTER_UPLOAD="archive"

# --- 401 --------------------------------------------------------------------
stop_mock
start_mock
printf '%s\n' "wrongtoken" >"$TOKEN_FILE"
chmod 600 "$TOKEN_FILE"
make_pdf "$OUT_DIR/auth.pdf"
rc="$(run_uploader --file "$OUT_DIR/auth.pdf")"
assert_eq "$rc" "3" "401 exits 3"
assert_file "$OUT_DIR/auth.pdf" "401 leaves the PDF in place"
err="$(cat "$WORKDIR/stderr" "$STATE_DIR/upload.log")"
assert_contains "$err" "401" "401 is mentioned in the error output"
printf '%s\n' "$TOKEN" >"$TOKEN_FILE"
chmod 600 "$TOKEN_FILE"

# --- 413 --------------------------------------------------------------------
stop_mock
start_mock MOCK_POST_STATUS=413 MOCK_POST_BODY='too large'
make_pdf "$OUT_DIR/big.pdf"
rc="$(run_uploader --file "$OUT_DIR/big.pdf")"
assert_eq "$rc" "3" "413 exits 3"
assert_file "$OUT_DIR/big.pdf" "413 leaves the PDF in place"
err="$(cat "$WORKDIR/stderr" "$STATE_DIR/upload.log")"
assert_contains "$err" "client_max_body_size" "413 troubleshooting mentions client_max_body_size"

# --- duplicate --------------------------------------------------------------
stop_mock
start_mock MOCK_POST_STATUS=400 MOCK_POST_BODY='{"document":["duplicate"]}'
make_pdf "$OUT_DIR/dup.pdf"
rc="$(run_uploader --file "$OUT_DIR/dup.pdf")"
assert_eq "$rc" "0" "duplicate is treated as handled (exit 0)"
assert_missing "$OUT_DIR/dup.pdf" "duplicate leaves the top folder"
assert_file "$OUT_DIR/duplicates/dup.pdf" "duplicate is moved to duplicates/"

# --- unreachable server -----------------------------------------------------
stop_mock
PAPERLESS_URL="http://127.0.0.1:1"
make_pdf "$OUT_DIR/down.pdf"
rc="$(run_uploader --file "$OUT_DIR/down.pdf")"
assert_eq "$rc" "3" "unreachable server exits 3"
assert_file "$OUT_DIR/down.pdf" "unreachable server leaves the PDF in place"

# --- folder mode ignores subfolders and uploads top-level PDFs --------------
start_mock
mkdir -p "$OUT_DIR/sent" "$OUT_DIR/duplicates"
make_pdf "$OUT_DIR/folder.pdf"
make_pdf "$OUT_DIR/sent/already.pdf"
SETTLE_SECONDS=0
rc="$(run_uploader)"
assert_eq "$rc" "0" "folder mode exits 0 after uploading new PDFs"
assert_file "$OUT_DIR/sent/folder.pdf" "folder mode archives uploaded PDFs"
assert_file "$OUT_DIR/sent/already.pdf" "folder mode does not re-upload sent/"
assert_missing "$OUT_DIR/down.pdf" "folder mode retries a PDF left in the output folder"
assert_file "$OUT_DIR/sent/down.pdf" "retried leftover is archived"

# --- lock busy --------------------------------------------------------------
make_pdf "$OUT_DIR/busy.pdf"
# Hold the lock
mkdir -p "$STATE_DIR"
exec 8>"$STATE_DIR/upload.lock"
flock -n 8
LOCK_WAIT=1
rc="$(run_uploader --file "$OUT_DIR/busy.pdf")"
assert_eq "$rc" "4" "busy lock exits 4"
assert_file "$OUT_DIR/busy.pdf" "busy lock leaves the PDF in place"
flock -u 8
exec 8>&-
LOCK_WAIT=5

# --- --check ----------------------------------------------------------------
rc="$(run_uploader --check)"
assert_eq "$rc" "0" "--check succeeds against the mock server"

# --- delete waits for SUCCESS; timeout archives instead ---------------------
stop_mock
start_mock MOCK_TASK_STATUS=PENDING
AFTER_UPLOAD="delete"
WAIT_FOR_TASK=2
make_pdf "$OUT_DIR/timeout.pdf"
rc="$(run_uploader --file "$OUT_DIR/timeout.pdf")"
assert_eq "$rc" "0" "unconfirmed delete still exits 0 after archive fallback"
assert_missing "$OUT_DIR/timeout.pdf" "unconfirmed delete does not leave the file in the top folder"
assert_file "$OUT_DIR/sent/timeout.pdf" "unconfirmed delete archives to sent/ instead of deleting"
out="$(cat "$WORKDIR/stdout")"
assert_contains "$out" "archived-unconfirmed" "unconfirmed delete reports the archive fallback"
AFTER_UPLOAD="archive"
WAIT_FOR_TASK=5

# WAIT_FOR_TASK=0 must not delete
stop_mock
start_mock
AFTER_UPLOAD="delete"
WAIT_FOR_TASK=0
make_pdf "$OUT_DIR/nowait.pdf"
rc="$(run_uploader --file "$OUT_DIR/nowait.pdf")"
assert_eq "$rc" "0" "delete with no task wait exits 0"
assert_file "$OUT_DIR/sent/nowait.pdf" "delete with no task wait archives instead of deleting"
AFTER_UPLOAD="archive"
WAIT_FOR_TASK=5

# --- auto-clear retention ---------------------------------------------------
mkdir -p "$OUT_DIR/sent" "$OUT_DIR/duplicates"
make_pdf "$OUT_DIR/keep-unsent.pdf"
make_pdf "$OUT_DIR/sent/old.pdf"
make_pdf "$OUT_DIR/sent/fresh.pdf"
make_pdf "$OUT_DIR/duplicates/old-dup.pdf"
touch -d '10 days ago' "$OUT_DIR/sent/old.pdf" "$OUT_DIR/duplicates/old-dup.pdf"
PAPERLESS_AUTO_CLEAR=On
PAPERLESS_CLEAR_RETENTION="7 days"
PAPERLESS_CLEAR_DUPLICATES=Off
rc="$(run_uploader --clear-sent)"
assert_eq "$rc" "0" "--clear-sent exits 0"
assert_missing "$OUT_DIR/sent/old.pdf" "auto-clear removes sent files older than the retention"
assert_file "$OUT_DIR/sent/fresh.pdf" "auto-clear keeps recent sent files"
assert_file "$OUT_DIR/keep-unsent.pdf" "auto-clear never touches unsent files in the output folder"
assert_file "$OUT_DIR/duplicates/old-dup.pdf" "auto-clear leaves duplicates/ unless that option is on"

PAPERLESS_CLEAR_DUPLICATES=On
rc="$(run_uploader --clear-sent)"
assert_eq "$rc" "0" "--clear-sent with duplicates exits 0"
assert_missing "$OUT_DIR/duplicates/old-dup.pdf" "auto-clear can purge aged files in duplicates/"
assert_file "$OUT_DIR/keep-unsent.pdf" "clearing duplicates still leaves the top-level output folder alone"

PAPERLESS_AUTO_CLEAR=Off
PAPERLESS_CLEAR_DUPLICATES=Off
make_pdf "$OUT_DIR/sent/stay.pdf"
touch -d '40 days ago' "$OUT_DIR/sent/stay.pdf"
rc="$(run_uploader --clear-sent)"
assert_file "$OUT_DIR/sent/stay.pdf" "auto-clear Off leaves sent files in place"

echo
echo "$PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
