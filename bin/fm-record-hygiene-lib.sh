# shellcheck shell=bash

# Open, unheld rows of one backlog that say they wait on a person or name a
# promised date that has passed. A plain text rule over each row's title and
# body, so it can miss a wait worded another way; it only lists, never changes.
record_hygiene_waiting_rows() {  # <data-dir> <label-prefix> <read-timeout>
  local output
  output=$(FM_TASKS_AXI_TIMEOUT="$3" fm_backlog_row_list "$1" --fields hold_kind,held,body --limit 10000 2>/dev/null) || {
    echo "RECORD_HYGIENE: waiting-row backlog read failed: ${2:-this home}"
    return 0
  }
  printf '%s\n' "$output" | python3 -I -c '
import calendar, datetime, hashlib, json, re, sys
prefix, today = sys.argv[1], datetime.date.fromisoformat(sys.argv[2])
RESOLUTION = re.compile(r"^Resolution recorded by fm-(?:captain|decision)-hold\.\nDecision digest: (\w+)\n"
                        r"(?:[^\n]+\n)*\n(?:Captain decision|Reconciliation evidence):\n", re.M)

def current_body(body):
    for record in reversed(list(RESOLUTION.finditer(body))):
        tail = body[record.end():]
        for end in re.finditer(r"\n(?:Selected answer: [^\n]*\n?)?(?=\n|\Z)|\Z", tail):
            if hashlib.sha256(tail[:end.start()].encode()).hexdigest() == record[1]:
                body = body[:record.start()] + tail[end.end():]
                break
    return body

WAIT = re.compile(r"\b(?:waits?|waiting|awaits?|awaiting|pending)\b[^.\n]{0,40}\b(?:captain|owner|his|her|their)\b"
                  r"|\bcaptain[- ](?:call|decision|word|go|ok)\b|\bdecision for (?:the )?captain\b", re.I)
NAMED = re.compile(r"\b(?:[Ww]aits?|[Ww]aiting|[Aa]waits?|[Aa]waiting) (?:(?:on|for) )?"
                   r"(?!(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|Vault|Slack|Gitlab|Jira|Github|"
                   r"January|February|March|April|May|June|July|August|September|October|November|December)\b)"
                   r"[A-Z][a-z]+ (?:before\b|to (?:approve|answer|reply|confirm|review|decide)\b)")
MONTHS = "jan feb mar apr may jun jul aug sep oct nov dec".split()
DATE = r"(?:(\d{4}-\d\d-\d\d)|\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* (\d{1,2})(?:,?\s+(\d{4}))?)\b"
PROMISE = re.compile(r"\b(?:(?:ETA|promised|due|deadline)\b[^.\n]{0,30}?"
                     r"|by\s+(?:(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*,?\s+)?)" + DATE, re.I)

def promised(m):
    try:
        if m[1]:
            return datetime.date.fromisoformat(m[1])
        # A month and day with no year means the nearest such date.
        month, day = MONTHS.index(m[2].lower()) + 1, int(m[3])
        if m[4]:
            return datetime.date(int(m[4]), month, day)
        return min((datetime.date(year, month, day)
                    for year in range(today.year - 1, today.year + 2)
                    if day <= calendar.monthrange(year, month)[1]),
                   key=lambda d: abs((d - today).days))
    except ValueError:
        return today

names = []
for line in sys.stdin.read().splitlines():
    header = re.match(r"tasks\[\d+\]\{(.*)\}:", line)
    if header:
        names = header[1].split(",")
        continue
    if not line.startswith("  ") or "body" not in names:
        continue
    values = []
    for raw in re.findall(r"(?:^|,)(\x22(?:[^\x22\\]|\\.)*\x22|[^,]*)", line[2:]):
        try:
            values.append(json.loads(raw) if raw.startswith("\x22") else raw)
        except ValueError:
            values.append(raw)
    row = dict(zip(names, values))
    if row.get("state") == "done" or row.get("held") == "yes" or row.get("hold_kind") not in ("-", ""):
        continue
    text = row.get("title", "") + "\n" + current_body(row.get("body", ""))
    why = ["waits on someone"] if WAIT.search(text) or NAMED.search(text) else []
    late = [d for d in map(promised, PROMISE.finditer(text)) if d < today]
    if late:
        why.append("promised %s" % max(late))
    if why:
        print("RECORD_HYGIENE: open, not held: %s%s (%s)" % (prefix, row["id"], "; ".join(why)))
' "$2" "${FM_RECORD_HYGIENE_TODAY:-$(date +%F)}"
}

record_hygiene_report() {
  local file id output now cutoff archive dir pr seen_prs prior n file_mtime read_timeout read_status exclude
  read_timeout=${FM_RECORD_HYGIENE_READ_TIMEOUT:-10}
  case "$read_timeout" in ''|*[!0-9]*|0) read_timeout=10 ;; esac
  seen_prs=
  now=$(date +%s)
  cutoff=$((now - 86400))
  [ -d "$STATE" ] || return 0
  exclude=$(status_scan_parent_channel_exclude "$STATE")

  for file in "$STATE"/*.status; do
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    [ "$file" = "$exclude" ] && continue
    id=${file##*/}
    id=${id%.status}
    if [ ! -e "$STATE/$id.meta" ]; then
      file_mtime=$(_fm_status_file_mtime "$file" 2>/dev/null) || file_mtime=
      case "$file_mtime" in ''|*[!0-9]*) continue ;; esac
      if [ "$file_mtime" -lt "$cutoff" ]; then
        echo "RECORD_HYGIENE: status log without metadata older than 24 hours: $id"
        # Archive only in the locked, mutating bootstrap pass. Detect-only startup
        # must remain read-only.
        if [ "${FM_BOOTSTRAP_DETECT_ONLY:-0}" != 1 ]; then
          case "$id" in ''|.*|*[!A-Za-z0-9._-]*) continue ;; esac
          # shellcheck source=bin/fm-wake-lib.sh
          command -v fm_meta_lock_path >/dev/null 2>&1 || . "$SCRIPT_DIR/fm-wake-lib.sh"
          lock=$(fm_meta_lock_path "$STATE/$id.meta") || continue
          fm_lock_try_acquire "$lock" || continue
          if { [ ! -e "$STATE/$id.meta" ] && [ ! -L "$STATE/$id.meta" ]; } \
            && [ -f "$file" ] && [ ! -L "$file" ]; then
            file_mtime=$(_fm_status_file_mtime "$file" 2>/dev/null) || file_mtime=
            case "$file_mtime" in ''|*[!0-9]*) file_mtime= ;; esac
            if [ -n "$file_mtime" ] && [ "$file_mtime" -lt "$cutoff" ]; then
              # shellcheck disable=SC2153 # DATA is set by the sourcing script (fm-bootstrap.sh).
              mkdir -p -- "$DATA" || { fm_lock_release "$lock"; continue; }
              dir=$(CDPATH='' cd -- "$DATA" && pwd -P) || { fm_lock_release "$lock"; continue; }
              dir="$dir/$id"
              if { [ ! -e "$dir" ] && [ ! -L "$dir" ]; } || { [ -d "$dir" ] && [ ! -L "$dir" ]; }; then
                mkdir -p -- "$dir" || { fm_lock_release "$lock"; continue; }
                archive="$dir/status.log"
                n=0
                while [ -e "$archive" ] || [ -L "$archive" ]; do
                  n=$((n + 1))
                  archive="$dir/status.$n.log"
                done
                if mv -- "$file" "$archive"; then
                  # Start status-archive retention at archive time, not at the
                  # orphan's last write, so teardown's 30-day prune keeps it.
                  touch -- "$archive" || echo "RECORD_HYGIENE: could not refresh archived status log time: $id" >&2
                else
                  echo "RECORD_HYGIENE: could not archive orphan status log: $id" >&2
                fi
              fi
            fi
          fi
          fm_lock_release "$lock"
        fi
      fi
    fi
  done

  for file in "$STATE"/*.meta; do
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    id=${file##*/}
    id=${id%.meta}
    [ "$(fm_meta_get "$file" kind)" = secondmate ] && continue
    [ -n "$(fm_meta_get "$file" remote_host)" ] && continue
    if [ -z "$(fm_meta_get "$file" window)" ]; then
      echo "RECORD_HYGIENE: metadata has no tab: $id"
    fi
    pr=$(sed -n 's/^pr=//p' "$file" | head -1)
    [ -n "$pr" ] || continue
    prior=$(printf '%s' "$seen_prs" | awk -F '\t' -v pr="$pr" '$1 == pr { print $2; exit }')
    if [ -n "$prior" ]; then
      echo "RECORD_HYGIENE: duplicate PR $pr in records: $prior, $id"
    else
      seen_prs="$(printf '%s\t%s' "$pr" "$id")"$'\n'"$seen_prs"
    fi
  done

  # This home's backlog, then each local second mate's, read-only.
  if command -v tasks-axi >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    [ ! -d "$DATA" ] || record_hygiene_waiting_rows "$DATA" '' "$read_timeout"
    for file in "$STATE"/*.meta; do
      [ -f "$file" ] && [ ! -L "$file" ] || continue
      [ "$(fm_meta_get "$file" kind)" = secondmate ] && [ -z "$(fm_meta_get "$file" remote_host)" ] || continue
      dir=$(fm_meta_get "$file" home)
      [ -n "$dir" ] && [ -d "$dir/data" ] || continue
      id=${file##*/}
      record_hygiene_waiting_rows "$dir/data" "${id%.meta}/" "$read_timeout"
    done
  fi

  if command -v tasks-axi >/dev/null 2>&1 && [ -d "$DATA" ]; then
    output=$(FM_TASKS_AXI_TIMEOUT="$read_timeout" fm_backlog_row_list "$DATA" --state in_flight 2>&1)
    read_status=$?
    if fm_timed_out "$read_status"; then
      echo "RECORD_HYGIENE: In-flight backlog read timed out after ${read_timeout}s"
      return 0
    elif [ "$read_status" -ne 0 ]; then
      echo "RECORD_HYGIENE: In-flight backlog read failed (exit=$read_status): $(printf '%s' "$output" | head -1)"
      return 0
    fi
    while IFS= read -r id; do
      [ -n "$id" ] || continue
      case "$id" in
        */*) echo "RECORD_HYGIENE: In-flight backlog row without metadata: $id" ;;
        *) [ -f "$STATE/$id.meta" ] && [ ! -L "$STATE/$id.meta" ] || echo "RECORD_HYGIENE: In-flight backlog row without metadata: $id" ;;
      esac
    done < <(printf '%s\n' "$output" | awk '
      /^tasks\[[0-9][0-9]*\]\{/ { rows=1; next }
      rows && /^[[:space:]]/ {
        sub(/^[[:space:]]+/, "")
        if (substr($0, 1, 1) == "\"") {
          value = substr($0, 2)
          gsub(/""/, "\034", value)
          sub(/".*/, "", value)
          gsub(/\034/, "\"", value)
        } else {
          sub(/,.*/, "")
          value = $0
        }
        if (value != "") print value
        next
      }
      { rows=0 }
    ')
  fi
}
