#!/bin/bash
set -eu
ROOT=$PWD
E=~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ
LAB=$ROOT/.test-phase/hold-home
bin/fm-lab-home.sh create "$LAB"
export FM_HOME=$LAB FM_ROOT_OVERRIDE=$ROOT FM_STATE_OVERRIDE=$LAB/state FM_CONFIG_OVERRIDE=$LAB/config FM_DATA_OVERRIDE=$LAB/data HOME=$LAB
unset TASKS_AXI_FILE TASKS_AXI_BACKEND
cat > "$LAB/.tasks.toml" <<'TOML'
backend = "markdown"
[markdown]
path = "data/backlog.md"
archive = "data/done-archive.md"
done_keep = 10
TOML
printf '## In flight\n\n## Queued\n\n## Done\n' > "$LAB/data/backlog.md"
touch "$LAB/config/hold-answer-words"
bin/fm-captain-hold.sh hold local-call --title 'Choose deployment timing' --reason 'A. Deploy tomorrow after review; B. Keep waiting' --repo sample
printf '(A)\n' > "$LAB/answer.txt"
if bin/fm-captain-hold.sh answer local-call --decision-file "$LAB/answer.txt"; then echo 'ERROR accepted bare selection'; exit 1; fi
bin/fm-captain-hold.sh open local-call
printf 'A. Deploy tomorrow after review\n' > "$LAB/answer.txt"
bin/fm-captain-hold.sh answer local-call --decision-file "$LAB/answer.txt"
bin/fm-captain-hold.sh answer local-call --decision-file "$LAB/answer.txt"
cp "$LAB/data/backlog.md" "$E/hold-backlog.md"
cat "$LAB/data/backlog.md"
