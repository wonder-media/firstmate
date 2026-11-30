#!/bin/bash
set -eu
ROOT=$PWD
export FM_HOME=$ROOT/.test-phase/hold-home FM_ROOT_OVERRIDE=$ROOT
export FM_STATE_OVERRIDE=$FM_HOME/state FM_CONFIG_OVERRIDE=$FM_HOME/config FM_DATA_OVERRIDE=$FM_HOME/data HOME=$FM_HOME
export FM_BACKEND=tmux FM_POLL=1 FM_CHECK_INTERVAL=999999 FM_HEARTBEAT=999999
unset TASKS_AXI_FILE TASKS_AXI_BACKEND
bin/fm-captain-hold.sh hold due-local --title 'Revisit deployment timing' --reason 'Review window arrived' --repo sample --until 2026-11-28
touch "$FM_HOME/config/open-decision-reminders"
python3 - <<'PY'
import subprocess, pathlib, os
p = subprocess.run(['bash','bin/fm-watch.sh'], capture_output=True, text=True, timeout=45)
print('watcher_exit=',p.returncode)
print(p.stdout,p.stderr)
assert p.returncode == 0
assert 'captain hold due-local recheck due 2026-11-28' in p.stdout
q = pathlib.Path(os.environ['FM_HOME'])/'state/.wake-queue'
print(q.read_text())
assert q.read_text().count('captain hold due-local recheck due 2026-11-28') == 1
PY
