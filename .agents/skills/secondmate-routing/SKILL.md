---
name: secondmate-routing
description: Load before routing a routine message to an already-registered secondmate.
user-invocable: false
metadata:
  internal: true
---

# secondmate-routing

Export `FM_HOME` with the sending home's absolute path before running the commands below.

1. Read the sending home's `data/secondmates.md` and choose the registered secondmate by its `scope:`, using the intake rules in `AGENTS.md` section 7.
2. Check the sending home's `state/<id>.dormant` before sending.
   If the marker exists, load [secondmate-provisioning](../secondmate-provisioning/SKILL.md), run `bin/fm-control.sh <id> wake`, and wait for verified success before sending.
   Use [fm-crew-state](../../../bin/fm-crew-state.sh) if the endpoint's current liveness is unclear, and use the provisioning skill to reconcile a dead or unverified endpoint before sending.
3. Send the text with `bin/fm-send.sh <id> "<message>"`, using the exact registered ID.
   If the message answers an open keyed decision, put `--resolve-key <key>` before the message.
4. Check the result from [fm-send](../../../bin/fm-send.sh).
   A successful return for ordinary text confirms that the message is durably recorded in the inbox.
   If a remote send is unconfirmed, use only the exact correlated retry printed by the command.
   Check for the marked reply through the secondmate's routed status or referenced document when a response is needed.

Use [secondmate-provisioning](../secondmate-provisioning/SKILL.md) for lifecycle operations, registry changes, backlog handoff, and inherited material.
For Relay-linked work, follow [fmx-respond](../fmx-respond/SKILL.md) for the promised-final commitment.
