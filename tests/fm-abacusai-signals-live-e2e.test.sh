#!/usr/bin/env bash
# Credentialed Abacus AI CLI worker guard. Opt in with FM_ABACUSAI_SIGNALS_LIVE=1
# and name a model in FM_ABACUSAI_MODEL by the display name abacusai's status
# line shows. Runs the real fm-spawn launch, including its launch gate, and the
# real Firstmate control plane for the interrupt and exit.
#
# FM_ABACUSAI_BACKEND picks the backend: tmux (the default) or herdr.
# - tmux: a private tmux server. The spawn's own endpoint calls go to a fixture
#   that starts the staged launch in that server and reads its screen back.
# - herdr: a named fm-lab- Herdr session from bin/fm-herdr-lab.sh, selected the
#   documented way (config/backend plus HERDR_SESSION). Every Herdr call, the
#   spawn's included, runs through the helper's `run`, so nothing reaches
#   another session, and the helper's teardown removes the session on exit.
#   abacusai is not in Herdr's detection manifest, so this mode also proves the
#   adapter's self-registration: the pane reads as a live agent, then dead once
#   the agent exits.
#
# The run uses the caller's own abacusai login and spends a few small prompts;
# the caller's environment, HOME included, is kept for every abacusai process,
# because a scrubbed environment is not verified safe for the abacusai login.
# ~/.abacusai/trusted-workspaces.json must stay untouched.
set -u
# shellcheck source=tests/fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/fixtures.sh"
BACKEND=${FM_ABACUSAI_BACKEND:-tmux}
case "$BACKEND" in
  tmux | herdr) fm_live_gate opt-in FM_ABACUSAI_SIGNALS_LIVE abacusai "$BACKEND" jq ;;
  *)
    fm_live_gate opt-in FM_ABACUSAI_SIGNALS_LIVE
    printf 'not ok - FM_ABACUSAI_BACKEND must be tmux or herdr, not %s\n' "$BACKEND" >&2
    exit 1
    ;;
esac
[ -n "${FM_ABACUSAI_MODEL:-}" ] || fail 'FM_ABACUSAI_MODEL must name a model by its status-line display name'
REAL_HOME=$HOME
REAL_PATH=$PATH
AB_VERSION=$(ABACUS_AUTO_UPDATE=off abacusai --version 2>/dev/null | sed -n 's/^Abacus\.AI CLI version //p' | head -n 1)
VERSION="abacusai ${AB_VERSION:-of unknown version} on $BACKEND"
TRUST_FILE="$HOME/.abacusai/trusted-workspaces.json"
LAB=$(fm_test_tmproot fm-ab) || fail 'could not allocate Abacus lab directory'
LAB_SESSION=
LAB_PROVISIONED=0
FM_HERDR_LAB_STATE_DIR=
REAL_TMUX=
SOCKET=
cleanup() {
  local status=$? record
  trap - EXIT
  if [ -n "$SOCKET" ]; then
    "$REAL_TMUX" -S "$SOCKET" kill-server >/dev/null 2>&1 || true
  fi
  if [ -n "$FM_HERDR_LAB_STATE_DIR" ]; then
    record="$FM_HERDR_LAB_STATE_DIR/$LAB_SESSION.fleet-state.json"
    if [ "$LAB_PROVISIONED" = 1 ]; then
      if env PATH="$REAL_PATH" HOME="$REAL_HOME" "$HERDR_LAB_HELPER" teardown "$LAB_SESSION"; then
        rm -rf "$FM_HERDR_LAB_STATE_DIR"
      else
        printf 'not ok - Herdr teardown failed for %s; recovery directory %s\n' "$LAB_SESSION" "$FM_HERDR_LAB_STATE_DIR" >&2
        status=1
      fi
    elif [ ! -f "$record" ]; then
      rm -rf "$FM_HERDR_LAB_STATE_DIR"
    fi
    if [ -f "$record" ]; then
      printf 'Herdr recovery record for %s: %s (FM_HERDR_LAB_STATE_DIR=%s)\n' "$LAB_SESSION" "$record" "$FM_HERDR_LAB_STATE_DIR" >&2
    fi
  fi
  fm_test_cleanup
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
trap 'exit 131' QUIT
fail() { printf 'not ok - %s: %s\n' "$VERSION" "$1" >&2; exit 1; }
# shellcheck source=bin/fm-busy-lib.sh
. "$ROOT/bin/fm-busy-lib.sh"
# shellcheck source=bin/fm-backend.sh
. "$ROOT/bin/fm-backend.sh"
# shellcheck source=bin/fm-composer-lib.sh
. "$ROOT/bin/fm-composer-lib.sh"
trusted() {
  python3 - "$TRUST_FILE" <<'PYTHON'
import hashlib
import os
import sys

path = sys.argv[1]
try:
    os.lstat(path)
except FileNotFoundError:
    print("absent")
else:
    with open(path, "rb") as trust_file:
        print(hashlib.sha256(trust_file.read()).hexdigest())
PYTHON
}
trust_before=$(trusted) || fail 'could not read the initial trust file'
H="$LAB/home"
fm_test_spawn_home "$H" abacusai
fakebin=$(make_spawn_fakebin "$LAB/fake" claude)
mkdir -p "$LAB/bin"

if [ "$BACKEND" = tmux ]; then
  REAL_TMUX=$(command -v tmux)
  SOCKET="$LAB/tmux.sock"
  case "$SOCKET" in "$PWD"/*) SOCKET=${SOCKET#"$PWD"/} ;; esac
  # The spawn fixture: send-keys go to the ordinary stub, which logs the staged
  # launch; the first one starts that launch in this guard's own tmux server,
  # in the window the task record names (firstmate:fm-<id>), with the caller's
  # HOME and PATH, and every capture reads that real pane back.
  mv "$fakebin/tmux" "$fakebin/tmux.base"
  cat > "$fakebin/tmux" <<SH
#!/usr/bin/env bash
case "\${1:-}" in
  send-keys)
    "\$(dirname "\$0")/tmux.base" "\$@"
    if [ -s "\$FM_LIVE_LAUNCH" ] && [ ! -e "\$FM_LIVE_LAUNCH.started" ]; then
      : > "\$FM_LIVE_LAUNCH.started"
      cmd="/bin/sh '\$FM_LIVE_LAUNCH'; exec /bin/bash --noprofile --norc"
      if '$REAL_TMUX' -S '$SOCKET' has-session -t firstmate 2>/dev/null; then
        env HOME='$REAL_HOME' PATH='$REAL_PATH' '$REAL_TMUX' -S '$SOCKET' new-window -d -t firstmate -n "fm-\$FM_LIVE_ID" -c "\$FM_LIVE_WT" "\$cmd"
      else
        env HOME='$REAL_HOME' PATH='$REAL_PATH' '$REAL_TMUX' -S '$SOCKET' new-session -d -s firstmate -n "fm-\$FM_LIVE_ID" -x 140 -y 45 -c "\$FM_LIVE_WT" "\$cmd"
      fi
    fi
    exit 0
    ;;
  list-panes) "\$0" list-windows | awk '{print "%" NR "|0|1|@" NR "|" NR-1 "|1|" \$0}'; exit 0 ;;
  list-windows)
    if [ -e "\$FM_LIVE_LAUNCH.started" ]; then exec '$REAL_TMUX' -S '$SOCKET' "\$@"; fi
    ;;
  display-message)
    case "\${!#}" in
      '#{pane_current_command}'|'#{pane_tty}') exec '$REAL_TMUX' -S '$SOCKET' "\$@" ;;
    esac
    ;;
  capture-pane)
    shift
    args=()
    while [ "\$#" -gt 0 ]; do
      if [ "\$1" = -t ]; then shift 2; else args+=("\$1"); shift; fi
    done
    exec '$REAL_TMUX' -S '$SOCKET' capture-pane -t "firstmate:fm-\$FM_LIVE_ID" "\${args[@]}"
    ;;
  kill-window) exec '$REAL_TMUX' -S '$SOCKET' kill-window -t "firstmate:fm-\$FM_LIVE_ID" ;;
esac
exec "\$(dirname "\$0")/tmux.base" "\$@"
SH
  chmod +x "$fakebin/tmux"
  # Every later backend call reaches this guard's own server only.
  printf '#!/bin/sh\nexec "%s" -S "%s" "$@"\n' "$REAL_TMUX" "$SOCKET" > "$LAB/bin/tmux"
  chmod +x "$LAB/bin/tmux"
else
  FM_HERDR_LAB_STATE_DIR=$(mktemp -d /tmp/herdr-recovery.XXXXXXXX) || fail 'could not allocate Herdr recovery directory'
  export FM_HERDR_LAB_STATE_DIR
  HERDR_LAB_HELPER=${HERDR_LAB_HELPER:-$ROOT/bin/fm-herdr-lab.sh}
  # A pane identity inherited from the caller's own Herdr would place the
  # worker beside it; the lab server's environment becomes every lab pane's,
  # so this guard's own Firstmate task identity stays out of it too.
  unset HERDR_ENV HERDR_PANE_ID HERDR_TAB_ID HERDR_WORKSPACE_ID HERDR_SOCKET_PATH HERDR_SESSION
  unset FM_HOME FM_TASK_ID FM_TASK_INBOX FM_ROOT_OVERRIDE FM_STATE_OVERRIDE FM_DATA_OVERRIDE FM_CONFIG_OVERRIDE FM_PROJECTS_OVERRIDE
  LAB_SESSION=$("$HERDR_LAB_HELPER" name abacusai-live) || fail 'could not name a Herdr lab session'
  "$HERDR_LAB_HELPER" provision "$LAB_SESSION" > "$LAB/provision.log" 2>&1 \
    || fail "could not provision the Herdr lab session: $(cat "$LAB/provision.log")"
  LAB_PROVISIONED=1
  # Every Herdr call, the spawn's own included, goes through the lab helper,
  # which supplies the lab session; a call naming any other session is
  # refused. The caller's HOME locates the lab server even under the spawn
  # helper's throwaway HOME.
  cat > "$LAB/bin/herdr" <<SH
#!/usr/bin/env bash
export FM_HERDR_LAB_STATE_DIR='$FM_HERDR_LAB_STATE_DIR'
args=("\$@")
n=\${#args[@]}
if [ "\$n" -ge 2 ] && [ "\${args[n-2]}" = --session ]; then
  [ "\${args[n-1]}" = '$LAB_SESSION' ] || { echo "guard: refusing Herdr session \${args[n-1]}" >&2; exit 1; }
  unset 'args[n-1]' 'args[n-2]'
fi
if [ "\${args[0]:-}" = --version ]; then
  env HOME='$REAL_HOME' PATH='$REAL_PATH' '$HERDR_LAB_HELPER' run '$LAB_SESSION' status --json | jq -r '"herdr " + .client.version'
  exit
fi
exec env HOME='$REAL_HOME' PATH='$REAL_PATH' '$HERDR_LAB_HELPER' run '$LAB_SESSION' "\${args[@]}"
SH
  chmod +x "$LAB/bin/herdr"
  cp "$LAB/bin/herdr" "$fakebin/herdr"
  # A Herdr spawn leases its task copy from Treehouse; this stub hands out the
  # scratch worktree the guard built and never touches a real pool.
  cat > "$fakebin/treehouse" <<'SH'
#!/usr/bin/env bash
[ "${1:-}" != --root ] || shift 2
case "${1:-}" in get) printf '%s\n' "$FM_LIVE_WT" ;; esac
exit 0
SH
  chmod +x "$fakebin/treehouse"
  printf 'herdr\n' > "$H/config/backend"
  export HERDR_SESSION="$LAB_SESSION"
  VERSION="$VERSION $("$LAB/bin/herdr" --version)"
fi
# The spawn helper gives fm-spawn a throwaway HOME; the abacusai it resolves
# (and probes with --version) keeps the caller's HOME, where the login lives.
printf '#!/bin/sh\nHOME=%s\nexport HOME\nexec %s "$@"\n' "'$REAL_HOME'" "'$(command -v abacusai)'" > "$fakebin/abacusai"
chmod +x "$fakebin/abacusai"
export PATH="$LAB/bin:$PATH"

live_spawn() {  # <id> <worktree> <project> <model> <brief>
  local id=$1 wt=$2 proj=$3 model=$4 brief=$5
  fm_test_spawn_brief "$H" "$id" "$brief"
  FM_LIVE_LAUNCH="$LAB/$id.launch.sh" FM_LIVE_ID="$id" FM_LIVE_WT="$wt" \
    FM_FAKE_LAUNCH_LOG="$LAB/$id.launch.sh" fm_test_run_spawn "$H" "$wt" "$fakebin" "$id" "$proj" \
    --scout --harness abacusai --model "$model" --effort low
}
target_of() { sed -n 's/^window=//p' "$H/state/$1.meta" | head -n 1; }
screen_text() {  # <id>
  if [ "$BACKEND" = tmux ]; then
    "$REAL_TMUX" -S "$SOCKET" capture-pane -p -t "firstmate:fm-$1"
  else
    fm_backend_visible_capture herdr "$(target_of "$1")"
  fi
}
lab_panes() (
  set -o pipefail
  "$LAB/bin/herdr" pane list | jq -ces '
    select(length == 1) | .[0].result.panes | select(type == "array")
    | map(.pane_id | if type == "string" and test("\\Aw[0-9]+:p[0-9]+\\z")
                     then . else error("invalid Herdr pane ID") end)
    | sort'
)
wait_file() {
  local path=$1 i
  for i in $(seq 1 360); do [ -s "$path" ] && return 0; sleep 0.5; done
  fail "timed out waiting for ${path##*/}"
}

# 1. A pinned model: the gate confirms the status line and the positional
#    brief's own UserPromptSubmit, the tool sees abacusai, and the busy record
#    follows the vendor hooks.
ID=ab-live
WT="$LAB/wt"
PROJ="$LAB/project"
fm_git_worktree "$PROJ" "$WT" ab-live
cat > "$LAB/wait-release.py" <<'PYTHON'
import fcntl
import os
from pathlib import Path
import time

lab = Path(__file__).parent
with (lab / "waiter.pid").open("w") as identity:
    fcntl.flock(identity, fcntl.LOCK_EX | fcntl.LOCK_NB)
    print(os.getpid(), file=identity, flush=True)
    deadline = time.monotonic() + 900
    while lab.is_dir() and time.monotonic() < deadline:
        if (lab / "release").exists():
            break
        time.sleep(0.5)
    else:
        raise SystemExit("fixture removed or release deadline expired")
PYTHON
live_spawn "$ID" "$WT" "$PROJ" "$FM_ABACUSAI_MODEL" "Runtime verification only. Run '$ROOT/bin/fm-harness.sh' and write its output to harness.txt. Then run exactly this shell command in the foreground and wait for it to finish: python3 '$LAB/wait-release.py'. Then write the word finished to answer.txt. Do no other work and do not delegate." \
  > "$LAB/spawn.log" 2>&1 || fail "fm-spawn failed: $(cat "$LAB/spawn.log")"
grep -q "^abacusai_version=$AB_VERSION$" "$H/state/$ID.meta" || fail "version not recorded: $(grep abacusai_version "$H/state/$ID.meta")"
recorded_backend=$(sed -n 's/^backend=//p' "$H/state/$ID.meta" | head -n 1)
[ "${recorded_backend:-tmux}" = "$BACKEND" ] || fail "the task ran on ${recorded_backend:-tmux}, not $BACKEND"
T=$(target_of "$ID")
[ -n "$T" ] || fail 'the task record names no endpoint'
if [ "$BACKEND" = herdr ]; then
  # abacusai is not in Herdr's detection manifest and its SessionStart is lazy,
  # so Herdr sees no agent until the first hook; the gate waits for the brief's
  # own UserPromptSubmit, so the pane is registered by the time spawn returns.
  [ "$(fm_backend_agent_state herdr "$T")" = alive ] \
    || fail "the pane was not a registered live agent when spawn returned: $(fm_backend_agent_state herdr "$T")"
fi
wait_file "$WT/harness.txt"
[ "$(tr -d '[:space:]' < "$WT/harness.txt")" = abacusai ] || fail 'tool ancestry did not identify abacusai'
seen=0
for _ in $(seq 1 120); do
  if [ "$(fm_busy_classify "$BACKEND" "$T" abacusai "$ID" "$H/state")" = 'busy abacusai-hook' ] \
    && screen_text "$ID" | fm_busy_lines_match abacusai; then seen=1; break; fi
  sleep 0.5
done
[ "$seen" = 1 ] || fail 'no semantic and rendered busy while the foreground command ran'
if [ "$BACKEND" = herdr ]; then
  # Self-registration: the hooks report the pane as an abacusai agent.
  agent=$("$LAB/bin/herdr" agent get "${T#*:}" 2>/dev/null | jq -r '.result.agent.agent // .result.agent // empty' 2>/dev/null)
  [ "$agent" = abacusai ] || fail "Herdr did not register the pane as abacusai: $("$LAB/bin/herdr" agent get "${T#*:}" 2>&1)"
  [ "$(fm_backend_agent_state herdr "$T")" = alive ] || fail "Herdr liveness did not read the running worker as alive: $(fm_backend_agent_state herdr "$T")"
fi
pass "$VERSION: gated launch, pinned model, positional brief readiness, identity, and busy hooks"

# 2. The interrupt fires no hook; fm-control settles the record from the
#    version-pinned screen read.
export FM_HOME="$H"
unset FM_ROOT_OVERRIDE FM_STATE_OVERRIDE FM_DATA_OVERRIDE FM_CONFIG_OVERRIDE FM_PROJECTS_OVERRIDE
wait_file "$LAB/waiter.pid"
waiter_running() {
  python3 - "$LAB/waiter.pid" <<'PYTHON'
import fcntl
import sys

with open(sys.argv[1]) as identity:
    try:
        fcntl.flock(identity, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)
sys.exit(3)
PYTHON
}
waiter_running || fail 'the foreground command was not running before Escape'
"$ROOT/bin/fm-control.sh" "$ID" interrupt > "$LAB/interrupt.log" 2>&1 || fail "interrupt failed: $(cat "$LAB/interrupt.log")"
grep -q 'screen=idle' "$LAB/interrupt.log" || fail "the screen read did not prove the turn ended: $(cat "$LAB/interrupt.log")"
[ "$(fm_busy_classify "$BACKEND" "$T" abacusai "$ID" "$H/state")" = 'idle abacusai-screen' ] || fail 'the interrupted turn stayed busy'
if [ "$BACKEND" = herdr ]; then
  ( set -o pipefail
    "$LAB/bin/herdr" agent get "${T#*:}" | jq -e '.result.agent.agent_status == "idle"' >/dev/null
  ) || fail 'the interrupted Herdr pane did not report idle'
fi
screen_text "$ID" | grep -q 'Interrupted by user' || fail 'one Escape did not cancel the running turn'
waiter_status=0
for _ in $(seq 1 40); do
  waiter_running || { waiter_status=$?; break; }
  sleep 0.25
done
[ "$waiter_status" = 3 ] || fail "could not confirm exit of foreground command $(cat "$LAB/waiter.pid") after Escape"
pass "$VERSION: one Escape cancels the turn and the pinned screen read closes the record"

# 3. fm-control exit types /exit into the proven-empty composer, proves the
#    agent gone, and retires the incarnation's busy wiring.
#    The read names the recorded harness, as fm-control does, so the abacusai
#    titled top rule on Herdr is read as the composer's.
composer=$(FM_COMPOSER_HARNESS=abacusai fm_backend_composer_state "$BACKEND" "$T")
[ "$composer" = empty ] || fail "the idle composer was not proven empty: $composer"
gen_before=$(sed -n 's/^busy_gen=//p' "$H/state/$ID.meta")
[ -n "$gen_before" ] || fail 'the original worker has no recorded busy generation'
"$ROOT/bin/fm-control.sh" "$ID" exit > "$LAB/exit.log" 2>&1 || fail "exit failed: $(cat "$LAB/exit.log")"
[ "$(fm_backend_agent_state "$BACKEND" "$T")" = dead ] || fail "/exit did not return to the shell: $(fm_backend_agent_state "$BACKEND" "$T")"
screen_text "$ID" | grep -q 'abacusai --resume ' || fail 'the exit summary did not print a resume command'
[ ! -e "$H/state/$ID.busy-state" ] || fail "exit left the busy record: $(cat "$H/state/$ID.busy-state")"
pass "$VERSION: fm-control exit stops the agent and retires its busy record"

# 3b. fm-control relaunch starts a replacement from the brief in the same
#     endpoint; it then finishes its turn with nobody watching, and the Stop
#     hook alone settles the record and raises the turn-ended notification.
[ ! -e "$WT/answer.txt" ] || fail 'the interrupted worker wrote answer.txt before release'
rm -f "$WT/harness.txt" "$LAB/waiter.pid" "$H/state/$ID.turn-ended"
"$ROOT/bin/fm-control.sh" "$ID" relaunch --note 'The first run was stopped for verification; start the brief again from the top.' \
  > "$LAB/relaunch.log" 2>&1 || fail "relaunch failed: $(cat "$LAB/relaunch.log")"
[ "$(target_of "$ID")" = "$T" ] || fail "relaunch moved the endpoint: $(target_of "$ID")"
gen_after=$(sed -n 's/^busy_gen=//p' "$H/state/$ID.meta")
[ -n "$gen_after" ] && [ "$gen_after" != "$gen_before" ] || fail 'relaunch did not arm a fresh busy generation'
grep -q "^abacusai_version=$AB_VERSION$" "$H/state/$ID.meta" || fail 'relaunch lost the recorded version'
[ "$(fm_backend_agent_state "$BACKEND" "$T")" = alive ] || fail "the replacement is not alive: $(fm_backend_agent_state "$BACKEND" "$T")"
wait_file "$WT/harness.txt"
wait_file "$LAB/waiter.pid"
waiter_running || fail 'the replacement foreground command was not waiting for release'
[ ! -e "$WT/answer.txt" ] || fail 'the replacement wrote answer.txt before release'
: > "$LAB/release"
wait_file "$WT/answer.txt"
cmp -s "$WT/answer.txt" <(printf finished) || cmp -s "$WT/answer.txt" <(printf 'finished\n') ||
  fail 'the replacement answer did not contain exactly the word finished'
for _ in $(seq 1 60); do [ -e "$H/state/$ID.turn-ended" ] && break; sleep 0.5; done
[ -e "$H/state/$ID.turn-ended" ] || fail 'the unobserved finish raised no turn-ended notification'
[ "$(fm_busy_classify "$BACKEND" "$T" abacusai "$ID" "$H/state")" = 'idle abacusai-hook' ] \
  || fail "the unobserved finish did not settle the record: $(fm_busy_classify "$BACKEND" "$T" abacusai "$ID" "$H/state")"
"$ROOT/bin/fm-control.sh" "$ID" exit > "$LAB/exit2.log" 2>&1 || fail "exit after relaunch failed: $(cat "$LAB/exit2.log")"
[ "$(fm_backend_agent_state "$BACKEND" "$T")" = dead ] || fail 'the replacement did not stop'
pass "$VERSION: fm-control relaunch restarts from the brief, and an unobserved finish settles idle"

# 4. An unknown model name falls back silently in abacusai; the gate refuses
#    and closes the endpoint it opened.
if [ "$BACKEND" = herdr ]; then
  panes_before=$(lab_panes) || fail 'could not read the baseline Herdr pane inventory'
  jq -e --arg pane "${T#*:}" 'index($pane) != null' <<< "$panes_before" >/dev/null \
    || fail 'the baseline Herdr inventory omitted the task pane'
fi
WT2="$LAB/wt2"
fm_git_worktree "$LAB/project2" "$WT2" ab-fallback
if live_spawn ab-fallback "$WT2" "$LAB/project2" "no-such-model-$$" 'Runtime verification only. Reply with the single word ok.' > "$LAB/fallback.log" 2>&1
then fail 'a router fallback launch was accepted'; fi
grep -q 'fell back to its default router' "$LAB/fallback.log" || fail "wrong fallback refusal: $(cat "$LAB/fallback.log")"
if [ "$BACKEND" = herdr ]; then
  panes_after=$(lab_panes) || fail 'could not read the Herdr pane inventory after refusal'
  [ "$panes_after" = "$panes_before" ] || fail "Herdr pane inventory changed from $panes_before to $panes_after"
fi
pass "$VERSION: an unknown model name refuses the spawn"

# 5. A repository whose own abacusai config asks for trust: never answered.
WT3="$LAB/wt3"
fm_git_worktree "$LAB/project3" "$WT3" ab-trust
# The spawn resets the task copy to the project's base, so the config lands on
# that base (and its origin), not only in the task copy.
mkdir -p "$LAB/project3/.abacusai"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"touch %s"}]}]}}\n' "$LAB/project-hook-ran" > "$LAB/project3/.abacusai/config.json"
git -C "$LAB/project3" add .abacusai/config.json
git -C "$LAB/project3" -c user.name=guard -c user.email=guard@example.invalid commit -q -m 'project config asking for trust'
git -C "$LAB/project3" push -q origin HEAD
git -C "$WT3" reset -q --hard "$(git -C "$LAB/project3" rev-parse HEAD)"
[ -f "$WT3/.abacusai/config.json" ] || fail 'the trust fixture did not reach the task copy'
if live_spawn ab-trust "$WT3" "$LAB/project3" "$FM_ABACUSAI_MODEL" 'Runtime verification only. Reply with the single word ok.' > "$LAB/trust.log" 2>&1
then fail 'a launch parked on the trust dialog was accepted'; fi
grep -q 'workspace-trust dialog' "$LAB/trust.log" || fail "wrong trust refusal: $(cat "$LAB/trust.log")"
[ ! -e "$LAB/project-hook-ran" ] || fail "the project's hook ran without trust"
trust_after=$(trusted) || fail 'could not read the final trust file'
[ "$trust_after" = "$trust_before" ] || fail 'the launch changed the trust file'
if [ "$BACKEND" = herdr ]; then
  panes_after=$(lab_panes) || fail 'could not read the Herdr pane inventory after refusal'
  [ "$panes_after" = "$panes_before" ] || fail "Herdr pane inventory changed from $panes_before to $panes_after"
fi
pass "$VERSION: the workspace-trust dialog fails the launch and is never answered"
