# For tests/run.sh and tests/host.sh: how a check is written, and a terminal for commands that ask questions. $W is the folder of the run.
ok() {   # ok <name> <command...>: the command must succeed
  local n=$1 out; shift; if out=$("$@" 2>&1); then echo "PASS  $n  (at ${SECONDS}s)"; else echo "FAIL  $n  (at ${SECONDS}s)"; echo "$out" | tail -8 | sed 's/^/      /'; touch "$W/failed"; fi; }
no() { ! "$@"; }
has() { local want=$1 out; shift; out=$("$@" 2>&1); [[ "$out" == *"$want"* ]] || { echo "wanted: $want; got: $out"; return 1; }; }
if [ "$(uname)" = Darwin ]; then
  terminal() { exec script -q /dev/null "$@"; }      # runs a command in a terminal; call it in ( ) or with &
else
  terminal() { exec script -qec "trap : INT; $(printf '%q ' "$@"); echo \$? > ${RC:-$W/rc}" /dev/null; }      # script itself can lose the exit code
fi
typed() {   # typed <file> <text to wait for> <answer> ... -- <command>: a person answers the questions; the file gets what the terminal shows
  local shown=$1 i asks=(); shift; while [ "$1" != -- ]; do asks+=("$1"); shift; done; shift; : > "$shown"
  (RC=$shown.rc terminal "$@") < <(set -- ${asks[@]+"${asks[@]}"}; while [ $# -gt 0 ]; do for i in $(seq 100); do ! grep -qF -- "$1" "$shown" || break; sleep 0.1; done; sleep 0.3; printf '%b\n' "$2"; shift 2; done; sleep 1.5) > "$shown" 2>&1
  cat "$shown"; }
