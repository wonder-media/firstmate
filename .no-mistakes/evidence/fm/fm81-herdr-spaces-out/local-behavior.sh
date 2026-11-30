#!/bin/bash
set -eu
base="$PWD/.fm81-lab"
mkdir -p "$base/primary/config" "$base/child/config" "$base/primary/state"
printf 'on\n' > "$base/primary/config/herdr-project-spaces"
printf 'Ops task:deploy\nWeb repo:storefront\nOther *\n' > "$base/primary/config/herdr-project-groups"
printf 'off\n' > "$base/primary/config/herdr-presentation-spaces"
. bin/fm-config-inherit-lib.sh
propagate_inheritable_config "$base/primary/config" "$base/child/config"
test ! -e "$base/child/config/herdr-project-spaces"
cmp "$base/primary/config/herdr-project-groups" "$base/child/config/herdr-project-groups"
cmp "$base/primary/config/herdr-presentation-spaces" "$base/child/config/herdr-presentation-spaces"
printf 'Fresh child: groups inherited; presentation=off; retired project-spaces absent.\n'
printf 'legacy-local-value\n' > "$base/child/config/herdr-project-spaces"
propagate_inheritable_config "$base/primary/config" "$base/child/config"
test "$(cat "$base/child/config/herdr-project-spaces")" = legacy-local-value
printf 'Existing child: retired local setting preserved without propagation or cleanup.\n'
for id in deploy-one web-one; do
printf 'window=fm-lab-a:w1:p1\nproject=%s/storefront\nkind=ship\nbackend=herdr\nherdr_session=fm-lab-a\nherdr_workspace_id=w1\nherdr_tab_id=t1\nherdr_pane_id=p1\n' "$base" > "$base/primary/state/$id.meta"
done
printf 'blocked: awaiting dependency\n' > "$base/primary/state/deploy-one.status"
printf 'done: complete\n' > "$base/primary/state/web-one.status"
export FM_HOME="$base/primary" FM_CONFIG_OVERRIDE="$base/primary/config" FM_STATE_OVERRIDE="$base/primary/state"
unset FM_ROOT_OVERRIDE
printf '\nReal grouping CLI plan with synthetic task records:\n'
plan=$(bin/fm-herdr-groups.sh plan)
printf '%s\n' "$plan"
printf '%s\n' "$plan" | awk -F '\t' '$1=="deploy-one" && $2=="Ops" && $3=="problem" {a=1} $1=="web-one" && $2=="Web" && $3=="done" {b=1} END {exit !(a&&b)}'
printf 'off\n' > "$FM_CONFIG_OVERRIDE/herdr-project-groups"
test -z "$(bin/fm-herdr-groups.sh plan)"
test -z "$(bin/fm-herdr-groups.sh order-key deploy-one "$base/storefront")"
printf 'Groups off: plan and placement key empty despite legacy project-spaces=on.\n'
