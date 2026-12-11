#!/usr/bin/env bash
# Ram-Altman CLI for macOS 11 Big Sur – 14 Sonoma
# Prefer launchctl bootstrap when available; fall back to load.
set -euo pipefail

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ram-altman"
CONFIG_FILE="$CONFIG_DIR/config"
STATE_DIR="${RAM_ALTMAN_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/ram-altman}"
USAGE_LOG="$STATE_DIR/usage.csv"
LAST_SENT_FILE="$STATE_DIR/last_sent"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.ram-altman.plist"

export PATH="$PATH:/usr/sbin:/sbin"
[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

RECIPIENT="${RAM_ALTMAN_TO:-}"
SENDER="${RAM_ALTMAN_FROM:-}"
SENDER_NAME="${RAM_ALTMAN_FROM_NAME:-}"
THRESHOLD_PCT="${RAM_ALTMAN_THRESHOLD:-10}"

die() { printf 'ram-altman: %s\n' "$*" >&2; exit 1; }
page_count() { echo "$1" | awk -F: '{print $2}' | tr -d ' .'; }

read_memory() {
  [ "$(uname -s)" = Darwin ] || die "macOS only"
  total_bytes=$(sysctl -n hw.memsize)
  total_kb=$(( total_bytes / 1024 ))
  page_size=$(pagesize 2>/dev/null || sysctl -n hw.pagesize)
  tmp=$(mktemp "${TMPDIR:-/tmp}/ram-altman.XXXXXX")
  vm_stat > "$tmp"
  free_pages=0; inactive_pages=0; speculative_pages=0; purgeable_pages=0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      "Pages free:"*) free_pages=$(page_count "$line") ;;
      "Pages inactive:"*) inactive_pages=$(page_count "$line") ;;
      "Pages speculative:"*) speculative_pages=$(page_count "$line") ;;
      "Pages purgeable:"*) purgeable_pages=$(page_count "$line") ;;
    esac
  done < "$tmp"; rm -f "$tmp"
  available_pages=$((free_pages+inactive_pages+speculative_pages+purgeable_pages))
  available_kb=$((available_pages*page_size/1024))
  [ "$available_kb" -gt "$total_kb" ] && available_kb=$total_kb
  used_kb=$((total_kb-available_kb))
  free_kb=$((free_pages*page_size/1024))
  cache_kb=$(((inactive_pages+speculative_pages+purgeable_pages)*page_size/1024))
  available_pct=$(awk -v a="$available_kb" -v t="$total_kb" 'BEGIN{printf "%.1f",a*100/t}')
}

to_gib(){ awk -v kb="$1" 'BEGIN{printf "%.1f GiB",kb/1048576}'; }
is_over_threshold(){ [ $((available_kb*100)) -gt $((THRESHOLD_PCT*total_kb)) ]; }
print_status(){
  printf 'Total:         %s\n' "$(to_gib "$total_kb")"
  printf 'Used:          %s\n' "$(to_gib "$used_kb")"
  printf 'Available:     %s (%s%%)\n' "$(to_gib "$available_kb")" "$available_pct"
  printf '  Free:        %s\n' "$(to_gib "$free_kb")"
  printf '  Reclaimable: %s\n' "$(to_gib "$cache_kb")"
}
rand_index(){ echo $((RANDOM%$1)); }
pick(){
  local name=$1 count=$2 bag next lines pick_n i
  [ -n "${DRY_RUN:-}" ] && { rand_index "$count"; return; }
  mkdir -p "$STATE_DIR"; bag="$STATE_DIR/bag_$name"
  if [ ! -s "$bag" ]; then
    : >"$bag.tmp"; i=0; while [ "$i" -lt "$count" ]; do echo "$i">>"$bag.tmp"; i=$((i+1)); done
    : >"$bag"
    while [ -s "$bag.tmp" ]; do
      lines=$(wc -l <"$bag.tmp"|tr -d ' '); pick_n=$((RANDOM%lines+1))
      next=$(sed -n "${pick_n}p" "$bag.tmp"); echo "$next">>"$bag"
      sed -i '' "${pick_n}d" "$bag.tmp" 2>/dev/null || true
    done; rm -f "$bag.tmp"
  fi
  next=$(head -n1 "$bag"); tail -n+2 "$bag">"$bag.tmp"; mv "$bag.tmp" "$bag"; echo "$next"
}
compose_email(){
  total=$(to_gib "$total_kb"); available=$(to_gib "$available_kb"); pct=$available_pct
  subjects_0="Good news: we found some RAM"; subjects_1="Unused RAM detected in the wild"
  subjects_2="RAM sighting on my Mac"; subjects_3="$available of RAM, just sitting there"
  subjects_4="You missed a spot"; subjects_5="Daily RAM census: some survived"
  subjects_6="$pct% of my RAM remains at large"; subjects_7="Still not all of it, I'm afraid"
  bodies_0="I'm writing to report that you appear to have missed some. This Mac has $total of RAM and $available of it ($pct%) is currently available. I assume this is an oversight."
  bodies_1="A routine inspection of my Mac found $available of unclaimed RAM out of $total. That's $pct% of the machine doing absolutely nothing."
  bodies_2="Daily status report:\n\n  Total RAM:     $total\n  Available:     $available ($pct%)\n  Threat level:  someone at OpenAI might notice"
  bodies_3="Even with every browser tab I own open, $available of my $total of RAM is still available."
  bodies_4="Please don't be alarmed, but there is $available of RAM on my desk that isn't in a data centre. That's $pct%."
  bodies_5="Inactive and purgeable pages count as available: $available of $total up for grabs."
  bodies_6="Forecast: $pct% available. Expect $available of $total idle this evening."
  bodies_7="Sitting on $available. Total: $total. Not for sale."
  bodies_8="Confession: $available unused ($pct% of $total). Told only you and launchd."
  bodies_9="If $available sits idle in a Mac, does it still count as capacity?"
  signoffs_0="Yours in abundance,"; signoffs_1="Hoarding responsibly,"; signoffs_2="Stay allocated,"
  signoffs_3="Yours, with memory to spare,"; signoffs_4="Kind regards,"; signoffs_5="Regards from the last free RAM,"
  si=$(pick subject 8); bi=$(pick body 10); oi=$(pick signoff 6)
  eval "email_subject=\$subjects_$si"; eval "bt=\$bodies_$bi"; eval "st=\$signoffs_$oi"
  email_body="Hi Sam,\n\n${bt}\n\n${st}\n${SENDER_NAME:-A concerned RAM owner}\n\n--\nSent automatically, at most once a day, by a small script on one Mac.\nReply if you'd like it to stop."
}
render_message(){
  from=$SENDER; [ -n "$SENDER_NAME" ] && from="$SENDER_NAME <$SENDER>"
  printf 'From: %s\nTo: %s\nSubject: %s\nDate: %s\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nAuto-Submitted: auto-generated\n\n%s\n' \
    "$from" "$RECIPIENT" "$email_subject" "$(date '+%a, %d %b %Y %H:%M:%S %z')" "$email_body"
}
send_email(){
  if command -v sendmail >/dev/null 2>&1; then render_message|sendmail -t -i
  elif command -v msmtp >/dev/null 2>&1; then render_message|msmtp -t
  elif command -v mail >/dev/null 2>&1; then printf '%s\n' "$email_body"|mail -s "$email_subject" "$RECIPIENT"
  else echo 'ram-altman: no mailer (try: brew install msmtp)' >&2; return 1; fi
}
do_setup(){
  mkdir -p "$CONFIG_DIR"
  printf "To: "; read -r to; printf "From: "; read -r from
  printf "Name (optional): "; read -r name; printf "Threshold %% [10]: "; read -r threshold
  threshold=${threshold:-10}
  [ -n "$to" ]&&[ -n "$from" ]||die "to/from required"
  printf '%s\n' "RAM_ALTMAN_TO=\"$to\"" "RAM_ALTMAN_FROM=\"$from\"" "RAM_ALTMAN_FROM_NAME=\"$name\"" "RAM_ALTMAN_THRESHOLD=$threshold" >"$CONFIG_FILE"
  echo "Saved $CONFIG_FILE"
  printf "Install launchd job? [y/N] "; read -r a
  case "$a" in y|Y) install_agent;; esac
}
install_agent(){
  [ -f "$CONFIG_FILE" ]||die "run --setup first"
  mkdir -p "$HOME/Library/LaunchAgents" "$STATE_DIR"
  launchctl bootout "gui/$(id -u)/com.ram-altman" 2>/dev/null||true
  launchctl unload "$LAUNCH_AGENT" 2>/dev/null||true
  cat >"$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.ram-altman</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$SCRIPT_PATH</string></array>
<key>StartInterval</key><integer>300</integer>
<key>RunAtLoad</key><true/>
</dict></plist>
EOF
  launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENT" 2>/dev/null||launchctl load "$LAUNCH_AGENT"
  echo "Installed $LAUNCH_AGENT"
}
uninstall_agent(){
  launchctl bootout "gui/$(id -u)/com.ram-altman" 2>/dev/null||true
  launchctl unload "$LAUNCH_AGENT" 2>/dev/null||true
  rm -f "$LAUNCH_AGENT"; echo "Removed (if present)."
}
main(){
  case "${1:-}" in
    --status) read_memory; print_status; exit 0;;
    --dry-run)
      DRY_RUN=1; read_memory; print_status
      is_over_threshold||{ echo "No email: under ${THRESHOLD_PCT}%"; exit 0; }
      compose_email; RECIPIENT=${RECIPIENT:-x@y.z}; SENDER=${SENDER:-x@y.z}
      printf '\n'; render_message; exit 0;;
    --setup) do_setup; exit 0;;
    --install) install_agent; exit 0;;
    --uninstall) uninstall_agent; exit 0;;
    -h|--help) echo "ram-altman (11-14): --status --dry-run --setup --install --uninstall"; exit 0;;
    "");;
    *) die "unknown option $1";;
  esac
  [ -n "$RECIPIENT" ]&&[ -n "$SENDER" ]||die "run --setup first"
  mkdir -p "$STATE_DIR"
  read_memory; is_over_threshold||exit 0
  today=$(date +%Y-%m-%d)
  [ "$(cat "$LAST_SENT_FILE" 2>/dev/null)" = "$today" ]&&exit 0
  compose_email; send_email||die "send failed"
  echo "$today">"$LAST_SENT_FILE"
}
main "$@"
