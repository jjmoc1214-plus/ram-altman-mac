#!/usr/bin/env bash
#
# ram-altman.sh - track RAM usage and, at most once a day, tell Sam Altman
# when this Mac has RAM to spare.
#
# Requires: OS X 10.9 Mavericks or later (bash 3.2-compatible).
#
# Quick start:
#   ./ram-altman.sh --status
#   ./ram-altman.sh --dry-run
#   ./ram-altman.sh --setup
#
# available ≈ (free + inactive + speculative + purgeable) pages
# used = total - available

set -e
set -u
# pipefail is available on bash 3.2 (OS X 10.9+)
set -o pipefail

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ram-altman"
CONFIG_FILE="$CONFIG_DIR/config"
STATE_DIR="${RAM_ALTMAN_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/ram-altman}"
USAGE_LOG="$STATE_DIR/usage.csv"
LAST_SENT_FILE="$STATE_DIR/last_sent"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.ram-altman.plist"
MAX_LOG_BYTES=$((10 * 1024 * 1024))
LOG_LINES_TO_KEEP=50000

export PATH="$PATH:/usr/sbin:/sbin"

if [ -f "$CONFIG_FILE" ]; then
    # shellcheck disable=SC1090
    . "$CONFIG_FILE"
fi

RECIPIENT="${RAM_ALTMAN_TO:-}"
SENDER="${RAM_ALTMAN_FROM:-}"
SENDER_NAME="${RAM_ALTMAN_FROM_NAME:-}"
THRESHOLD_PCT="${RAM_ALTMAN_THRESHOLD:-10}"

die() {
    printf 'ram-altman: %s\n' "$*" >&2
    exit 1
}

# OS X 10.9+ check (Darwin 13 = Mavericks)
require_os() {
    [ "$(uname -s)" = "Darwin" ] || die "this is the macOS port. On Linux use: https://github.com/IainKay/ram-altman"
    local major
    major=$(uname -r | cut -d. -f1)
    # Darwin 13 == OS X 10.9
    if [ "$major" -lt 13 ] 2>/dev/null; then
        die "OS X 10.9 Mavericks or later required (this Mac reports Darwin $major)"
    fi
}

rand_index() {
    echo $(( RANDOM % $1 ))
}

# Strip trailing dot and spaces from vm_stat numbers (bash 3.2 safe)
page_count() {
    # $1 = full vm_stat line
    local n
    n=$(echo "$1" | awk -F: '{print $2}' | tr -d ' .')
    echo "${n:-0}"
}

read_memory() {
    require_os

    local total_bytes page_size
    total_bytes=$(sysctl -n hw.memsize 2>/dev/null) || die "cannot read hw.memsize"
    total_kb=$(( total_bytes / 1024 ))
    [ "$total_kb" -gt 0 ] || die "hw.memsize returned zero"

    page_size=$(pagesize 2>/dev/null || sysctl -n hw.pagesize)
    [ -n "$page_size" ] || page_size=4096

    # Avoid process substitution (< <(...)) for maximum 10.9 safety:
    # write vm_stat to a temp file, then read it.
    local tmp free_pages inactive_pages speculative_pages purgeable_pages line
    tmp=$(mktemp "${TMPDIR:-/tmp}/ram-altman.XXXXXX") || die "mktemp failed"
    vm_stat > "$tmp" || { rm -f "$tmp"; die "vm_stat failed"; }

    free_pages=0
    inactive_pages=0
    speculative_pages=0
    purgeable_pages=0

    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "Pages free:"*)
                free_pages=$(page_count "$line")
                ;;
            "Pages inactive:"*)
                inactive_pages=$(page_count "$line")
                ;;
            "Pages speculative:"*)
                speculative_pages=$(page_count "$line")
                ;;
            "Pages purgeable:"*)
                purgeable_pages=$(page_count "$line")
                ;;
        esac
    done < "$tmp"
    rm -f "$tmp"

    local available_pages
    available_pages=$(( free_pages + inactive_pages + speculative_pages + purgeable_pages ))
    available_kb=$(( available_pages * page_size / 1024 ))
    if [ "$available_kb" -gt "$total_kb" ]; then
        available_kb=$total_kb
    fi

    used_kb=$(( total_kb - available_kb ))
    free_kb=$(( free_pages * page_size / 1024 ))
    cache_kb=$(( (inactive_pages + speculative_pages + purgeable_pages) * page_size / 1024 ))
    available_pct=$(awk -v a="$available_kb" -v t="$total_kb" 'BEGIN { printf "%.1f", a * 100 / t }')
}

to_gib() {
    awk -v kb="$1" 'BEGIN { printf "%.1f GiB", kb / 1048576 }'
}

is_over_threshold() {
    [ $(( available_kb * 100 )) -gt $(( THRESHOLD_PCT * total_kb )) ]
}

print_status() {
    printf 'Total:         %s\n' "$(to_gib "$total_kb")"
    printf 'Used:          %s\n' "$(to_gib "$used_kb")"
    printf 'Available:     %s (%s%%)\n' "$(to_gib "$available_kb")" "$available_pct"
    printf '  Free:        %s\n' "$(to_gib "$free_kb")"
    printf '  Reclaimable: %s\n' "$(to_gib "$cache_kb")"
}

log_sample() {
    mkdir -p "$STATE_DIR"
    if [ ! -f "$USAGE_LOG" ]; then
        echo 'timestamp,total_kb,used_kb,available_kb,available_pct' > "$USAGE_LOG"
    fi
    printf '%s,%s,%s,%s,%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" \
        "$total_kb" "$used_kb" "$available_kb" "$available_pct" >> "$USAGE_LOG"

    if [ "$(wc -c < "$USAGE_LOG")" -gt "$MAX_LOG_BYTES" ]; then
        { head -n 1 "$USAGE_LOG"; tail -n "$LOG_LINES_TO_KEEP" "$USAGE_LOG"; } > "$USAGE_LOG.tmp"
        mv "$USAGE_LOG.tmp" "$USAGE_LOG"
    fi
}

pick() {
    local name=$1 count=$2 bag last next i j tmp
    if [ -n "${DRY_RUN:-}" ]; then
        rand_index "$count"
        return
    fi

    mkdir -p "$STATE_DIR"
    bag="$STATE_DIR/bag_$name"
    if [ ! -s "$bag" ]; then
        # Fisher-Yates with a plain list file (bash 3.2 friendly)
        : > "$bag.tmp"
        i=0
        while [ "$i" -lt "$count" ]; do
            echo "$i" >> "$bag.tmp"
            i=$(( i + 1 ))
        done
        # Shuffle by repeatedly picking a random remaining line
        : > "$bag"
        while [ -s "$bag.tmp" ]; do
            local lines pick_n
            lines=$(wc -l < "$bag.tmp" | tr -d ' ')
            pick_n=$(( RANDOM % lines + 1 ))
            next=$(sed -n "${pick_n}p" "$bag.tmp")
            echo "$next" >> "$bag"
            sed -i '' "${pick_n}d" "$bag.tmp" 2>/dev/null || sed -i "${pick_n}d" "$bag.tmp"
        done
        rm -f "$bag.tmp"

        last=$(cat "$bag.last" 2>/dev/null || true)
        if [ "$(head -n 1 "$bag")" = "$last" ] && [ "$count" -gt 1 ]; then
            { tail -n +2 "$bag"; head -n 1 "$bag"; } > "$bag.tmp"
            mv "$bag.tmp" "$bag"
        fi
    fi

    next=$(head -n 1 "$bag")
    tail -n +2 "$bag" > "$bag.tmp"
    mv "$bag.tmp" "$bag"
    echo "$next" > "$bag.last"
    if [ "$next" -ge "$count" ] 2>/dev/null; then
        next=$(rand_index "$count")
    fi
    echo "$next"
}

compose_email() {
    local total available pct
    total=$(to_gib "$total_kb")
    available=$(to_gib "$available_kb")
    pct=$available_pct

    # bash 3.2: arrays OK; avoid mapfile / declare -A
    local subjects_0 subjects_1 subjects_2 subjects_3 subjects_4 subjects_5 subjects_6 subjects_7
    subjects_0="Good news: we found some RAM"
    subjects_1="Unused RAM detected in the wild"
    subjects_2="RAM sighting on my Mac"
    subjects_3="$available of RAM, just sitting there"
    subjects_4="You missed a spot"
    subjects_5="Daily RAM census: some survived"
    subjects_6="$pct% of my RAM remains at large"
    subjects_7="Still not all of it, I'm afraid"

    local bodies_0 bodies_1 bodies_2 bodies_3 bodies_4 bodies_5 bodies_6 bodies_7 bodies_8 bodies_9
    bodies_0="I'm writing to report that you appear to have missed some. This Mac has $total of RAM and $available of it ($pct%) is currently available. I assume this is an oversight."
    bodies_1="A routine inspection of my Mac found $available of unclaimed RAM out of $total. That's $pct% of the machine doing absolutely nothing. I thought you'd want to know before someone tries to train something on it."
    bodies_2="Daily status report:

  Total RAM:     $total
  Available:     $available ($pct%)
  Threat level:  someone at OpenAI might notice"
    bodies_3="Even with every browser tab I own open, $available of my $total of RAM is still available. I'm as surprised as you are."
    bodies_4="Please don't be alarmed, but there is $available of RAM on my desk that isn't in a data centre. That's $pct% of what's installed here, and as far as I can tell it has no plans today."
    bodies_5="Before you ask: yes, I counted inactive and purgeable pages as available. The kernel gives them back the moment anyone asks, which leaves $available of $total up for grabs."
    bodies_6="Today's forecast for my Mac: clear skies, light workloads and $pct% available memory. Expect $available of the installed $total to stay idle through the evening."
    bodies_7="I hear RAM is hard to come by these days, so it feels a bit rude to be sitting on $available of it. Total installed: $total. It's not for sale, I just like knowing it's there."
    bodies_8="I have a confession. I have $available of RAM that I'm not using, which is $pct% of the $total in this Mac. I've told nobody but you and a launchd job."
    bodies_9="If $available of RAM sits idle in a Mac and nobody allocates it, does it still count as capacity? Asking on behalf of the $pct% of my memory with nothing to do."

    local signoffs_0 signoffs_1 signoffs_2 signoffs_3 signoffs_4 signoffs_5
    signoffs_0="Yours in abundance,"
    signoffs_1="Regards from the last free RAM in the county,"
    signoffs_2="Hoarding responsibly,"
    signoffs_3="Stay allocated,"
    signoffs_4="Yours, with memory to spare,"
    signoffs_5="Kind regards,"

    local subject_index body_index signoff_index
    subject_index=$(pick subject 8)
    body_index=$(pick body 10)
    signoff_index=$(pick signoff 6)

    eval "email_subject=\$subjects_$subject_index"
    eval "local body_text=\$bodies_$body_index"
    eval "local sign_text=\$signoffs_$signoff_index"

    email_body="Hi Sam,

${body_text}

${sign_text}
${SENDER_NAME:-A concerned RAM owner}

--
Sent automatically, at most once a day, by a small script on one Mac.
Reply if you'd like it to stop."
}

render_message() {
    local from=$SENDER
    if [ -n "$SENDER_NAME" ]; then
        from="$SENDER_NAME <$SENDER>"
    fi
    printf 'From: %s\n' "$from"
    printf 'To: %s\n' "$RECIPIENT"
    printf 'Subject: %s\n' "$email_subject"
    # date -R is not reliable on all 10.9 installs; always have a fallback
    printf 'Date: %s\n' "$(date '+%a, %d %b %Y %H:%M:%S %z' 2>/dev/null || date)"
    printf 'MIME-Version: 1.0\n'
    printf 'Content-Type: text/plain; charset=UTF-8\n'
    printf 'Auto-Submitted: auto-generated\n'
    printf '\n%s\n' "$email_body"
}

send_email() {
    if command -v sendmail >/dev/null 2>&1; then
        render_message | sendmail -t -i
    elif command -v msmtp >/dev/null 2>&1; then
        render_message | msmtp -t
    elif command -v mail >/dev/null 2>&1; then
        printf '%s\n' "$email_body" | mail -s "$email_subject" "$RECIPIENT"
    else
        echo 'ram-altman: no sendmail, msmtp or mail command found' >&2
        echo '  tip: brew install msmtp' >&2
        return 1
    fi
}

do_setup() {
    echo "Ram-Altman setup"
    echo "----------------"
    echo

    mkdir -p "$CONFIG_DIR"

    local to from name threshold answer
    printf "Email recipient (To): "
    read -r to
    printf "Your email (From): "
    read -r from
    printf "Your name (optional, Enter to skip): "
    read -r name
    printf "Threshold %% available before emailing [10]: "
    read -r threshold
    if [ -z "$threshold" ]; then
        threshold=10
    fi

    [ -n "$to" ] || die "recipient is required"
    [ -n "$from" ] || die "from address is required"

    cat > "$CONFIG_FILE" <<EOF
# Ram-Altman config
RAM_ALTMAN_TO="$to"
RAM_ALTMAN_FROM="$from"
RAM_ALTMAN_FROM_NAME="$name"
RAM_ALTMAN_THRESHOLD=$threshold
EOF

    echo
    echo "Saved config to $CONFIG_FILE"

    printf "Install a launchd job to run every 5 minutes? [y/N] "
    read -r answer
    case "$answer" in
        y|Y|yes|YES) install_agent ;;
        *)
            echo
            echo "Done. Try:"
            echo "  $SCRIPT_PATH --status"
            echo "  $SCRIPT_PATH --dry-run"
            echo "  $SCRIPT_PATH"
            ;;
    esac
}

install_agent() {
    [ -f "$CONFIG_FILE" ] || die "run --setup first (no config found)"

    mkdir -p "$HOME/Library/LaunchAgents"
    mkdir -p "$STATE_DIR"

    if [ -f "$LAUNCH_AGENT" ]; then
        launchctl unload "$LAUNCH_AGENT" 2>/dev/null || true
    fi

    cat > "$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.ram-altman</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SCRIPT_PATH</string>
    </array>
    <key>StartInterval</key>
    <integer>300</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$STATE_DIR/launchd.out</string>
    <key>StandardErrorPath</key>
    <string>$STATE_DIR/launchd.err</string>
</dict>
</plist>
EOF

    # 10.9-compatible load (bootstrap is newer)
    launchctl load "$LAUNCH_AGENT"

    echo "Installed launchd agent: $LAUNCH_AGENT"
    echo "Checks every 5 minutes; emails at most once per day."
}

uninstall_agent() {
    if [ -f "$LAUNCH_AGENT" ]; then
        launchctl unload "$LAUNCH_AGENT" 2>/dev/null || true
        rm -f "$LAUNCH_AGENT"
        echo "Removed launchd agent."
    else
        echo "No launchd agent found."
    fi
}

print_help() {
    cat <<EOF
ram-altman — report unused Mac RAM to Sam Altman (jokingly)

Requires OS X 10.9 Mavericks or later.

Usage:
  ram-altman.sh              Log sample; email if due (once/day max)
  ram-altman.sh --status     Show current RAM figures
  ram-altman.sh --dry-run    Preview the email without sending
  ram-altman.sh --setup      Interactive config + optional auto-run
  ram-altman.sh --install    Install launchd job (needs config)
  ram-altman.sh --uninstall  Remove launchd job
  ram-altman.sh --help       Show this help

Config file (optional): ~/.config/ram-altman/config
No config needed for --status or --dry-run.
EOF
}

main() {
    case "${1:-}" in
        --status)
            read_memory
            print_status
            exit 0
            ;;
        --dry-run)
            DRY_RUN=1
            read_memory
            print_status
            if ! is_over_threshold; then
                echo "No email: available RAM is not above ${THRESHOLD_PCT}%."
                exit 0
            fi
            compose_email
            RECIPIENT=${RECIPIENT:-recipient-not-set@example.com}
            SENDER=${SENDER:-sender-not-set@example.com}
            printf '\n'
            render_message
            exit 0
            ;;
        --setup)
            do_setup
            exit 0
            ;;
        --install)
            install_agent
            exit 0
            ;;
        --uninstall)
            uninstall_agent
            exit 0
            ;;
        -h|--help)
            print_help
            exit 0
            ;;
        "")
            ;;
        *)
            die "unknown option: $1 (try --help)"
            ;;
    esac

    [ -n "$RECIPIENT" ] || die "no recipient set — run: $0 --setup"
    [ -n "$SENDER" ] || die "no sender set — run: $0 --setup"

    mkdir -p "$STATE_DIR"

    if command -v flock >/dev/null 2>&1; then
        exec 9> "$STATE_DIR/lock"
        flock -n 9 || exit 0
    fi

    read_memory
    log_sample
    is_over_threshold || exit 0

    local today last_sent
    today=$(date +%Y-%m-%d)
    last_sent=$(cat "$LAST_SENT_FILE" 2>/dev/null || true)
    [ "$last_sent" != "$today" ] || exit 0

    compose_email
    send_email || die "email failed to send; will try again on the next run"
    echo "$today" > "$LAST_SENT_FILE"
}

main "$@"
