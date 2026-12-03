#!/usr/bin/env sh
# A Rex terminal is /usr/bin/login -flp into fish, which reads fish/config.fish.
# EDITOR and VISUAL must each be one executable that runs Sublime's subl --wait.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
WRAPPER=$ROOT/bin/subl-wait
SUBL=/opt/homebrew/bin/subl
USER_NAME=$(id -un)
HOME_DIR=$HOME

if [ ! -x "$WRAPPER" ]; then
  echo "missing wrapper: $WRAPPER" >&2
  exit 1
fi
if [ ! -x "$SUBL" ]; then
  echo "missing Sublime CLI: $SUBL" >&2
  exit 1
fi

FISH_PROGRAM=$(
  cat <<'EOF'
echo REX_EDITOR_BEGIN
echo "EDITOR_count="(count $EDITOR)
for part in $EDITOR
    echo "EDITOR_argv=$part"
end
echo "VISUAL_count="(count $VISUAL)
for part in $VISUAL
    echo "VISUAL_argv=$part"
end
if command -v "subl --wait" >/dev/null 2>&1
    echo "subl_wait_argv0=present"
else
    echo "subl_wait_argv0=absent"
end
echo REX_EDITOR_TRACE
/bin/sh -x $EDITOR --version
echo REX_EDITOR_SUBL
/opt/homebrew/bin/subl --version
echo REX_EDITOR_EXEC
/usr/bin/python3 -u -c 'import os; e=os.environ["EDITOR"]; print("py_editor="+e); os.execv(e, [e, "--version"])'
EOF
)

run_login() {
  env -i \
    HOME="$HOME_DIR" \
    USER="$USER_NAME" \
    LOGNAME="$USER_NAME" \
    TERM=xterm-256color \
    PATH=/usr/bin:/bin:/opt/homebrew/bin \
    SHELL=/opt/homebrew/bin/fish \
    LANG=en_US.UTF-8 \
    /usr/bin/login -flp "$USER_NAME" /opt/homebrew/bin/fish -c "$FISH_PROGRAM"
}

field() {
  # $1 output, $2 key. Prints every value for that key.
  printf '%s\n' "$1" | sed -n "s/^$2=//p"
}

one_field() {
  values=$(field "$1" "$2")
  n=$(printf '%s\n' "$values" | grep -c . || true)
  if [ "$n" -ne 1 ]; then
    echo "run $3: expected one $2, got ${n:-0}" >&2
    printf '%s\n' "$1" >&2
    return 1
  fi
  printf '%s\n' "$values"
}

assert_run() {
  output=$1
  label=$2

  editor_count=$(one_field "$output" EDITOR_count "$label") || exit 1
  visual_count=$(one_field "$output" VISUAL_count "$label") || exit 1
  editor_argv=$(one_field "$output" EDITOR_argv "$label") || exit 1
  visual_argv=$(one_field "$output" VISUAL_argv "$label") || exit 1
  argv0=$(one_field "$output" subl_wait_argv0 "$label") || exit 1
  py_editor=$(one_field "$output" py_editor "$label") || exit 1

  if [ "$editor_count" != 1 ] || [ "$visual_count" != 1 ]; then
    echo "run $label: EDITOR and VISUAL must each be one element" >&2
    exit 1
  fi
  if [ "$editor_argv" != "$visual_argv" ] || [ "$editor_argv" != "$py_editor" ]; then
    echo "run $label: EDITOR, VISUAL, and the exec'd string differ" >&2
    exit 1
  fi
  if [ "$editor_argv" = "subl --wait" ] || [ "$argv0" != absent ]; then
    echo "run $label: fish is treating subl --wait as a command name" >&2
    exit 1
  fi
  case $editor_argv in
  *" "*)
    echo "run $label: EDITOR contains a space: $editor_argv" >&2
    exit 1
    ;;
  esac
  if [ ! -x "$editor_argv" ]; then
    echo "run $label: EDITOR is not executable: $editor_argv" >&2
    exit 1
  fi
  if [ "$(stat -f '%d:%i' "$editor_argv")" != "$(stat -f '%d:%i' "$WRAPPER")" ]; then
    echo "run $label: EDITOR is not bin/subl-wait ($editor_argv)" >&2
    exit 1
  fi

  trace=$(printf '%s\n' "$output" | sed -n '/^REX_EDITOR_TRACE$/,/^REX_EDITOR_SUBL$/p')
  exec_line=$(printf '%s\n' "$trace" | grep -F "exec $SUBL --wait" || true)
  if [ -z "$exec_line" ]; then
    echo "run $label: wrapper did not exec $SUBL --wait" >&2
    printf '%s\n' "$trace" >&2
    exit 1
  fi

  build=$(printf '%s\n' "$output" | sed -n 's/.*Sublime Text Build \([0-9][0-9]*\).*/\1/p' | head -n 1)
  if [ -z "$build" ] || [ "$build" -lt 4215 ]; then
    echo "run $label: expected Sublime Text Build 4215 or later, got '${build:-none}'" >&2
    exit 1
  fi

  # Non-shell exec of the single EDITOR string is the python os.execv at the end.
  exec_out=$(printf '%s\n' "$output" | sed -n '/^REX_EDITOR_EXEC$/,$p')
  if ! printf '%s\n' "$exec_out" | grep -q "Sublime Text Build $build"; then
    echo "run $label: exec of EDITOR did not run Sublime Text" >&2
    printf '%s\n' "$exec_out" >&2
    exit 1
  fi

  EDITOR_RESULT=$editor_argv
}

echo "=== run 1 ==="
set +e
run1=$(run_login 2>&1)
status1=$?
set -e
printf '%s\n' "$run1"
if [ "$status1" -ne 0 ]; then
  echo "run 1: login fish exited $status1" >&2
  exit "$status1"
fi
assert_run "$run1" 1
editor1=$EDITOR_RESULT

echo "=== run 2 ==="
set +e
run2=$(run_login 2>&1)
status2=$?
set -e
printf '%s\n' "$run2"
if [ "$status2" -ne 0 ]; then
  echo "run 2: login fish exited $status2" >&2
  exit "$status2"
fi
assert_run "$run2" 2
editor2=$EDITOR_RESULT

if [ "$editor1" != "$editor2" ]; then
  echo "runs disagree: '$editor1' vs '$editor2'" >&2
  exit 1
fi

resolved=$(/usr/bin/python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$SUBL")
case $resolved in
*"/Sublime Text.app/Contents/SharedSupport/bin/subl") ;;
*)
  echo "subl does not resolve to Sublime Text: $resolved" >&2
  exit 1
  ;;
esac

echo "PASS editor=$editor1 subl=$resolved"
