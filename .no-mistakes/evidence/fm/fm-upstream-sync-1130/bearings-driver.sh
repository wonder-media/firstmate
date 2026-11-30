#!/bin/bash
set -eu
ROOT=$PWD
export FM_HOME=$ROOT/.test-phase/hold-home FM_ROOT_OVERRIDE=$ROOT
export FM_STATE_OVERRIDE=$FM_HOME/state FM_CONFIG_OVERRIDE=$FM_HOME/config FM_DATA_OVERRIDE=$FM_HOME/data HOME=$FM_HOME
unset TASKS_AXI_FILE TASKS_AXI_BACKEND
bin/fm-captain-hold.sh hold full-gate --title 'A long deployment decision title that must remain complete in the visual review board despite compact chat limits' --reason 'Preserve every word of this deployment reason, including the final acceptance marker FULL_REASON_END, so the reviewer can make an informed decision' --repo sample --until 2099-01-01
bin/fm-bearings-snapshot.sh --json --fields gate-text > ~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ/bearings.json
jq -e '.gates[] | select(.id=="full-gate") | .title_full == "A long deployment decision title that must remain complete in the visual review board despite compact chat limits" and (.reason_full | contains("FULL_REASON_END"))' ~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ/bearings.json
jq '.gates[] | select(.id=="full-gate")' ~/.no-mistakes/evidence/01M8N9H4YECJRK6N2V0CDDFJNQ/bearings.json
