#!/bin/sh
# Contract tests for the Koreograf Ansible execution environment image.
# Runs the image with Koreograf's container arguments and an immutable
# koreograf/koreograf wrapper and callback plugin.
set -u

SCRIPT_DIR=$(CDPATH='' cd "$(dirname "$0")" && pwd) || {
  printf '%s\n' "run.sh: cannot locate script directory" >&2
  exit 1
}
FIXTURES=$SCRIPT_DIR/fixtures

if [ -z "${IMAGE:-}" ]; then
  printf '%s\n' "run.sh: IMAGE is not set" >&2
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  printf '%s\n' "run.sh: docker is not on PATH" >&2
  exit 1
fi

if [ ! -f "$SCRIPT_DIR/koreograf.ref" ]; then
  printf '%s\n' "run.sh: missing koreograf.ref" >&2
  exit 1
fi
KOREOGRAF_REF=$(tr -d '[:space:]' < "$SCRIPT_DIR/koreograf.ref") || exit 1
if [ -z "$KOREOGRAF_REF" ]; then
  printf '%s\n' "run.sh: koreograf.ref is empty" >&2
  exit 1
fi

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/koreograf-contract.XXXXXX") || {
  printf '%s\n' "run.sh: cannot create temporary directory" >&2
  exit 1
}
trap 'rm -rf "$TMP_ROOT"' 0

HOST_UID=$(id -u) || exit 1
HOST_GID=$(id -g) || exit 1

DL_DIR=$TMP_ROOT/download
mkdir -p "$DL_DIR" || exit 1

SOURCE_BASE="https://raw.githubusercontent.com/koreograf/koreograf/$KOREOGRAF_REF/src"
fetch_file() {
  fetch_url=$1
  fetch_dest=$2
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$fetch_url" -o "$fetch_dest"
  elif command -v wget >/dev/null 2>&1; then
    wget -q "$fetch_url" -O "$fetch_dest"
  else
    printf '%s\n' "run.sh: curl or wget is required" >&2
    return 1
  fi
}

if ! fetch_file "$SOURCE_BASE/wrapper.sh" "$DL_DIR/wrapper.sh"; then
  printf '%s\n' "run.sh: failed to download wrapper.sh at $KOREOGRAF_REF" >&2
  exit 1
fi
if ! fetch_file "$SOURCE_BASE/ansible_events.py" "$DL_DIR/ansible_events.py"; then
  printf '%s\n' "run.sh: failed to download ansible_events.py at $KOREOGRAF_REF" >&2
  exit 1
fi

if ! command -v sha256sum >/dev/null 2>&1; then
  printf '%s\n' "run.sh: sha256sum is not on PATH" >&2
  exit 1
fi
if ! (cd "$DL_DIR" && sha256sum -c "$SCRIPT_DIR/wrapper.sh.sha256" \
  && sha256sum -c "$SCRIPT_DIR/ansible_events.py.sha256") > "$TMP_ROOT/checksums.log" 2>&1; then
  cat "$TMP_ROOT/checksums.log" >&2
  printf '%s\n' "run.sh: downloaded koreograf sources do not match checksums" >&2
  exit 1
fi

prepare_work() {
  pw_work=$1
  pw_fixture=$2
  mkdir -p "$pw_work/callback_plugins" || return 1
  cp "$DL_DIR/wrapper.sh" "$pw_work/wrapper.sh" || return 1
  cp "$DL_DIR/ansible_events.py" "$pw_work/callback_plugins/koreograf_events.py" || return 1
  cp "$pw_fixture/hosts.ini" "$pw_work/hosts.ini" || return 1
  cp "$pw_fixture/extra.yml" "$pw_work/extra.yml" || return 1
  chmod 0644 "$pw_work/wrapper.sh" \
    "$pw_work/callback_plugins/koreograf_events.py" \
    "$pw_work/hosts.ini" \
    "$pw_work/extra.yml" || return 1
}

run_wrapper() {
  rw_project=$1
  rw_work=$2
  rw_cache=$3
  shift 3
  docker run \
    --rm \
    --entrypoint sh \
    --user "$HOST_UID:$HOST_GID" \
    --security-opt no-new-privileges \
    --cap-drop ALL \
    --network none \
    -w /runner/project \
    -v "$rw_project:/runner/project:ro" \
    -v "$rw_work:/runner/work:rw" \
    -v "$rw_cache:/cache:rw" \
    -e LANG=C.UTF-8 \
    -e HOME=/runner/work \
    -e KOREOGRAF_TOOL=ansible \
    -e KOREOGRAF_PROJECT=/runner/project \
    -e KOREOGRAF_WORK=/runner/work \
    -e KOREOGRAF_COLLECTIONS=/cache/collections \
    -e KOREOGRAF_ROLES=/cache/roles \
    -e KOREOGRAF_TOFU=/cache/tofu \
    -e KOREOGRAF_INVENTORY=/runner/work/hosts.ini \
    -e KOREOGRAF_EXTRA=/runner/work/extra.yml \
    -e KOREOGRAF_ENTRYPOINT=site.yml \
    "$@" \
    "$IMAGE" /runner/work/wrapper.sh
}

test_a() {
  a_case=$TMP_ROOT/a
  a_project=$FIXTURES/project-a
  mkdir -p "$a_case/cache" || return 1
  prepare_work "$a_case/work" "$a_project" || return 1
  if ! run_wrapper "$a_project" "$a_case/work" "$a_case/cache" \
      -e KOREOGRAF_CHECK=1 \
      -e KOREOGRAF_VERBOSITY=3 \
      > "$a_case/run.log" 2>&1; then
    printf '%s\n' "A: wrapper play exited nonzero" >&2
    return 1
  fi
  if ! grep -Fq "KOREOGRAF No requirements.yml, Galaxy step skipped." "$a_case/run.log"; then
    printf '%s\n' "A: wrapper did not skip Galaxy for a project without requirements.yml" >&2
    return 1
  fi
  if ! grep -Fq "KOREOGRAF Starting: ansible-playbook" "$a_case/run.log" \
      || ! grep -Fq -- "--check" "$a_case/run.log"; then
    printf '%s\n' "A: wrapper did not run ansible-playbook in check mode" >&2
    return 1
  fi
  if ! grep -Fq "/usr/share/ansible/collections" "$a_case/run.log"; then
    printf '%s\n' "A: wrapper log does not show the image collection path" >&2
    return 1
  fi
  if ! grep -Fq "Using module file /usr/share/ansible/collections/ansible_collections/ansible/posix/plugins/modules/sysctl.py" "$a_case/run.log"; then
    printf '%s\n' "A: sysctl was not loaded from the image collection" >&2
    return 1
  fi
  return 0
}

test_b() {
  b_case=$TMP_ROOT/b
  b_project=$FIXTURES/project-b
  mkdir -p "$b_case/cache" || return 1
  prepare_work "$b_case/work" "$b_project" || return 1
  if ! run_wrapper "$b_project" "$b_case/work" "$b_case/cache" \
      -e KOREOGRAF_VERBOSITY=1 \
      > "$b_case/run.log" 2>&1; then
    printf '%s\n' "B: wrapper play exited nonzero" >&2
    return 1
  fi
  b_collection=$b_case/cache/collections/ansible_collections/ansible/posix
  if [ ! -f "$b_collection/MANIFEST.json" ] \
      || [ ! -f "$b_collection/plugins/modules/local_marker.py" ]; then
    printf '%s\n' "B: local collection was not installed into /cache" >&2
    return 1
  fi
  if ! grep -Fq '"version": "0.0.1"' "$b_collection/MANIFEST.json"; then
    printf '%s\n' "B: cached collection is not version 0.0.1" >&2
    return 1
  fi
  if ! grep -Fq '"marker": "cache-wins"' "$b_case/run.log"; then
    printf '%s\n' "B: play did not use the cache collection module" >&2
    return 1
  fi
  if ! docker run \
      --rm \
      --network none \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --user "$HOST_UID:$HOST_GID" \
      --read-only \
      --tmpfs /tmp \
      --entrypoint sh \
      "$IMAGE" -c \
      'test -f /usr/share/ansible/collections/ansible_collections/ansible/posix/MANIFEST.json && ! grep -Fq "\"version\": \"0.0.1\"" /usr/share/ansible/collections/ansible_collections/ansible/posix/MANIFEST.json && test ! -e /usr/share/ansible/collections/ansible_collections/ansible/posix/plugins/modules/local_marker.py' \
      > "$b_case/image.log" 2>&1; then
    printf '%s\n' "B: image collection copy changed" >&2
    return 1
  fi
  return 0
}

test_c() {
  c_case=$TMP_ROOT/c
  mkdir -p "$c_case" || return 1
  if ! docker run \
      --rm \
      --network none \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --user 12345:12345 \
      --read-only \
      --tmpfs /tmp \
      --entrypoint sh \
      "$IMAGE" -c 'ansible-config dump' \
      > "$c_case/dump.txt" 2> "$c_case/dump.err"; then
    printf '%s\n' "C: ansible-config dump failed" >&2
    return 1
  fi
  if ! grep -Eq '^COLLECTIONS_PATHS\([^)]*\) = \[.*\]$' "$c_case/dump.txt"; then
    printf '%s\n' "C: COLLECTIONS_PATHS line is missing or malformed" >&2
    return 1
  fi
  if ! grep -Eq '^DEFAULT_CALLBACK_PLUGIN_PATH\([^)]*\) = \[.*\]$' "$c_case/dump.txt"; then
    printf '%s\n' "C: DEFAULT_CALLBACK_PLUGIN_PATH line is missing or malformed" >&2
    return 1
  fi
  c_collections=$(sed -n 's/^COLLECTIONS_PATHS([^)]*) = \[\(.*\)\]$/\1/p' "$c_case/dump.txt" \
    | head -n 1 \
    | sed -e "s/'//g" -e 's/"//g' -e 's/, /:/g')
  if [ -z "$c_collections" ]; then
    printf '%s\n' "C: COLLECTIONS_PATHS extraction is empty" >&2
    return 1
  fi
  case ":$c_collections:" in
    *:/usr/share/ansible/collections:*) ;;
    *)
      printf '%s\n' "C: COLLECTIONS_PATHS does not include /usr/share/ansible/collections" >&2
      return 1
      ;;
  esac
  c_callbacks=$(sed -n 's/^DEFAULT_CALLBACK_PLUGIN_PATH([^)]*) = \[\(.*\)\]$/\1/p' "$c_case/dump.txt" \
    | head -n 1 \
    | sed -e "s/'//g" -e 's/"//g' -e 's/, /:/g')
  if [ -z "$c_callbacks" ]; then
    printf '%s\n' "C: DEFAULT_CALLBACK_PLUGIN_PATH extraction is empty" >&2
    return 1
  fi
  return 0
}

test_d() {
  d_case=$TMP_ROOT/d
  d_project=$FIXTURES/project-d
  mkdir -p "$d_case/cache" || return 1
  prepare_work "$d_case/work" "$d_project" || return 1
  if ! run_wrapper "$d_project" "$d_case/work" "$d_case/cache" \
      > "$d_case/run.log" 2>&1; then
    printf '%s\n' "D: wrapper play exited nonzero" >&2
    return 1
  fi
  d_events=$d_case/work/ansible-events.jsonl
  if [ ! -s "$d_events" ]; then
    printf '%s\n' "D: ansible-events.jsonl is missing or empty" >&2
    return 1
  fi
  cat > "$d_case/validate_events.py" <<'PY'
import json
import sys

path = sys.argv[1]
count = 0
with open(path, encoding="utf-8") as handle:
    for number, line in enumerate(handle, 1):
        text = line.rstrip("\n")
        if not text:
            raise SystemExit(f"line {number}: empty")
        try:
            json.loads(text)
        except ValueError as error:
            raise SystemExit(f"line {number}: {error}") from error
        count += 1
if count < 1:
    raise SystemExit("no events")
PY
  if ! python3 "$d_case/validate_events.py" "$d_events" > "$d_case/json.log" 2>&1; then
    cat "$d_case/json.log" >&2
    printf '%s\n' "D: ansible-events.jsonl contains invalid JSON" >&2
    return 1
  fi
  return 0
}

test_e() {
  e_case=$TMP_ROOT/e
  mkdir -p "$e_case" || return 1
  if ! docker run \
      --rm \
      --network none \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --read-only \
      --tmpfs /tmp \
      --entrypoint cat \
      "$IMAGE" /etc/passwd \
      > "$e_case/passwd" 2> "$e_case/passwd.err"; then
    printf '%s\n' "E: could not read /etc/passwd from the image" >&2
    return 1
  fi
  if [ -n "$(tail -c 1 "$e_case/passwd")" ]; then
    printf '\n' >> "$e_case/passwd"
  fi
  printf '%s\n' '12345:x:12345:12345:contract test:/runner/work:/bin/sh' >> "$e_case/passwd"
  chmod 0644 "$e_case/passwd" || return 1
  if ! docker run \
      --rm \
      --network none \
      --user 12345:12345 \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --read-only \
      --tmpfs /tmp \
      -v "$e_case/passwd:/etc/passwd:ro" \
      --entrypoint sh \
      "$IMAGE" \
      -c 'ansible --version && ansible-config dump >/dev/null && ssh -V' \
      > "$e_case/uid12345.log" 2>&1; then
    printf '%s\n' "E: reproduction command failed with uid 12345" >&2
    return 1
  fi
  if ! grep -Fq "ansible [core" "$e_case/uid12345.log" \
      || ! grep -Fq "OpenSSH" "$e_case/uid12345.log"; then
    printf '%s\n' "E: uid 12345 output does not show Ansible and OpenSSH" >&2
    return 1
  fi
  if ! docker run \
      --rm \
      --network none \
      --user 0:0 \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --read-only \
      --tmpfs /tmp \
      --entrypoint sh \
      "$IMAGE" \
      -c 'ansible --version && ansible-config dump >/dev/null && ssh -V' \
      > "$e_case/uid0.log" 2>&1; then
    printf '%s\n' "E: reproduction command failed with uid 0" >&2
    return 1
  fi
  if ! grep -Fq "ansible [core" "$e_case/uid0.log" \
      || ! grep -Fq "OpenSSH" "$e_case/uid0.log"; then
    printf '%s\n' "E: uid 0 output does not show Ansible and OpenSSH" >&2
    return 1
  fi
  return 0
}

test_f() {
  f_case=$TMP_ROOT/f
  mkdir -p "$f_case" || return 1
  {
    cat <<'CHECK'
#!/bin/sh
set -u
missing=""
while IFS= read -r tool; do
  case "$tool" in
    ""|\#*) continue ;;
  esac
  if ! command -v "$tool" >/dev/null 2>&1; then
    missing="$missing $tool"
  fi
done <<'TOOLS'
CHECK
    cat "$SCRIPT_DIR/required-tools.txt"
    cat <<'CHECK'
TOOLS
if [ -n "$missing" ]; then
  printf 'missing required tools:%s\n' "$missing"
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  printf '%s\n' "python3 is missing"
  exit 1
fi
for tool in pip pip3 pip3.13 gcc g++ cc clang c++ apk apt apt-get dpkg dnf microdnf yum rpm ansible-runner receptor curl wget vi vim nano ed less more bash ash dash zsh ksh csh fish; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf 'forbidden tool present: %s\n' "$tool"
    exit 1
  fi
done
if python3 -c 'import ansible_runner' >/dev/null 2>&1; then
  printf '%s\n' "ansible_runner is importable"
  exit 1
fi
if python3 -c 'import pip' >/dev/null 2>&1; then
  printf '%s\n' "pip is importable"
  exit 1
fi
for path in /usr/bin/apk /sbin/apk /etc/apk /usr/share/apk /usr/lib/apk /var/lib/apk /var/cache/apk /usr/share/python-wheels /usr/lib/python3.13/ensurepip; do
  if [ -e "$path" ]; then
    printf 'forbidden path present: %s\n' "$path"
    exit 1
  fi
done
for path in /usr/lib/libapk.so*; do
  if [ -e "$path" ]; then
    printf 'forbidden path present: %s\n' "$path"
    exit 1
  fi
done
exit 0
CHECK
  } > "$f_case/check.sh" || return 1
  if ! docker run \
      --rm -i \
      --network none \
      --cap-drop ALL \
      --security-opt no-new-privileges \
      --user "$HOST_UID:$HOST_GID" \
      --read-only \
      --tmpfs /tmp \
      --entrypoint sh \
      "$IMAGE" -s < "$f_case/check.sh" \
      > "$f_case/check.log" 2>&1; then
    cat "$f_case/check.log" >&2
    printf '%s\n' "F: required tools or forbidden tools check failed" >&2
    return 1
  fi
  return 0
}

test_g() {
  g_case=$TMP_ROOT/g
  mkdir -p "$g_case" || return 1
  # DAC_OVERRIDE lets find traverse 0700 system directories without skipping.
  if ! docker run \
      --rm \
      --network none \
      --user 0:0 \
      --cap-drop ALL \
      --cap-add DAC_OVERRIDE \
      --security-opt no-new-privileges \
      --read-only \
      --tmpfs /tmp \
      --entrypoint sh \
      "$IMAGE" -c 'find / -xdev -perm /6000' \
      > "$g_case/find.out" 2> "$g_case/find.err"; then
    printf '%s\n' "G: find failed" >&2
    return 1
  fi
  if [ -s "$g_case/find.out" ]; then
    printf '%s\n' "G: setuid or setgid files are present" >&2
    return 1
  fi
  return 0
}

FAILURES=0
report_result() {
  rr_status=$1
  rr_label=$2
  if [ "$rr_status" -eq 0 ]; then
    printf 'ok %s\n' "$rr_label"
  else
    printf 'not ok %s\n' "$rr_label"
    FAILURES=$((FAILURES + 1))
  fi
}

if test_a; then
  report_result 0 "A: ansible.posix.sysctl check-mode play uses image collection path"
else
  report_result 1 "A: ansible.posix.sysctl check-mode play uses image collection path"
fi
if test_b; then
  report_result 0 "B: local requirements.yml installs and overrides cache collection"
else
  report_result 1 "B: local requirements.yml installs and overrides cache collection"
fi
if test_c; then
  report_result 0 "C: ansible-config dump paths match wrapper format"
else
  report_result 1 "C: ansible-config dump paths match wrapper format"
fi
if test_d; then
  report_result 0 "D: callback plugin writes valid JSONL events"
else
  report_result 1 "D: callback plugin writes valid JSONL events"
fi
if test_e; then
  report_result 0 "E: reproduction commands work as uid 12345 and uid 0"
else
  report_result 1 "E: reproduction commands work as uid 12345 and uid 0"
fi
if test_f; then
  report_result 0 "F: required tools exist and forbidden tools are absent"
else
  report_result 1 "F: required tools exist and forbidden tools are absent"
fi
if test_g; then
  report_result 0 "G: image has no setuid or setgid files"
else
  report_result 1 "G: image has no setuid or setgid files"
fi

if [ "$FAILURES" -eq 0 ]; then
  exit 0
fi
exit 1
