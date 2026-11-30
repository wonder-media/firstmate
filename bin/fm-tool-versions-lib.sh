# shellcheck shell=bash
# shellcheck disable=SC2034 # every constant here is read by sourcing callers.
# Shared Firstmate tool support baselines, release-channel identities, and
# intentionally pinned CI versions.
# Usage: . bin/fm-tool-versions-lib.sh
#
# Each *_MIN constant is a verified support baseline: the oldest version of that
# tool Firstmate behavior has actually been verified against, not the version
# that first introduced a depended-on feature and not the newest published
# release. A baseline moves only when a newer version is verified and an older
# one is no longer, never merely because a newer stable version exists.
# bin/fm-version-inventory.sh separately performs an explicit, bounded,
# read-only freshness check against the release channels named here.
#
# Exact CI pins remain fixed until their owning real-tool matrix is re-verified.
# They are intentionally distinct from both compatibility floors and the latest
# stable release.

FM_NO_MISTAKES_MIN=1.46.0
FM_GH_AXI_MIN=0.1.29
FM_LAVISH_AXI_MIN=0.1.77
FM_LAVISH_AXI_REPLY_MIN=0.1.80
FM_TASKS_AXI_MIN=0.2.6
FM_QUOTA_AXI_MIN=0.1.51

FM_NO_MISTAKES_RELEASE_REPO=kunchenguid/no-mistakes
FM_TREEHOUSE_MIN=3.0.1
FM_TREEHOUSE_CI_VERSION=3.1.8
FM_TREEHOUSE_CI_REPO=kunchenguid/treehouse
FM_HERDR_CI_VERSION=0.7.4
FM_HERDR_CI_REPO=herdrdev/herdr

# In addition to the version floor, Treehouse must support durable leases and
# clone-scoped pools. Callers run the probe and pass its output here.
fm_treehouse_help_declares_required_flags() {  # <treehouse get --help output>
  printf '%s\n' "$1" | grep -Eq '(^|[^[:alnum:]_-])--lease([^[:alnum:]_-]|$)' \
    && printf '%s\n' "$1" | grep -Eq '(^|[^[:alnum:]_-])--root([^[:alnum:]_-]|$)'
}

# Herdr compatibility is protocol-based. Version freshness alone cannot prove
# this floor, so the maintenance inventory reports the floor but never starts or
# queries a live Herdr server to claim compatibility.
FM_BACKEND_HERDR_MIN_PROTOCOL=14
