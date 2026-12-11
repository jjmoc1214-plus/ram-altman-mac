#!/usr/bin/env bash
#
# ram-altman.sh - track RAM usage and, at most once a day, tell Sam Altman
# when this Mac has RAM to spare.
#
# Quick start:
#   ./ram-altman.sh --status
#   ./ram-altman.sh --dry-run
#   ./ram-altman.sh --setup          # interactive config + optional launchd
#
# How "used" is worked out on macOS:
#   available ≈ (free + inactive + speculative + purgeable) pages
#   used = total - available

set -euo pipefail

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

# Load config file if present (env vars still win)
if [[ -f "$CONFIG_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
fi

RECIPIENT="${RAM_ALTMAN_TO:-}"
SENDER="${RAM_ALTMAN_FROM:-}"
SENDER_NAME="${RAM_ALTMAN_FROM_NAME:-}"
THRESHOLD_PCT="${RAM_ALTMAN_THRESHOLD:-10}"

die() {
    printf 'ram-altman: %s\n' "$*" >&2
    exit 1
}

rand_index() {
    echo $(( RANDOM % $1 ))
}

read_memory() {
    if [[ "$(uname -s)" != "Darwin" ]]; then
        die "this is the macOS port. On Linux use: https://github.com/IainKay/ram-altman"
    fi

    local total_bytes
    total_bytes=$(sysctl -n hw.memsize 2>/dev/null) || die "cannot read hw.memsize"
    total_kb=$(( total_bytes / 1024 ))
    (( total_kb > 0 )) || die "hw.memsize returned zero"

    local page_size
    page_size=$(pagesize 2>/dev/null || sysctl -n hw.pagesize)

    local free_pages=0 inactive_pages=0 speculative_pages=0 purgeable_pages=0

    while IFS= read -r line; do
        case "$line" in
            "Pages free:"*)
                free_pages=${line##*: }; free_pages=${free_pages%.}; free_pages=${free_pages// /} ;;
            "Pages inactive:"*)
                inactive_pages=${line##*: }; inactive_pages=${inactive_pages%.}; inactive_pages=${inactive_pages// /} ;;
            "Pages speculative:"*)
                speculative_pages=${line##*: }; speculative_pages=${speculative_pages%.}; speculative_pages=${speculative_pages// /} ;;
            "Pages purgeable:"*)
                purgeable_pages=${line##*: }; purgeable_pages=${purgeable_pages%.}; purgeable_pages=${purgeable_pages// /} ;;
        esac
    done < <(vm_stat)

    local available_pages=$(( free_pages + inactive_pages + speculative_pages + purgeable_pages ))
    available_kb=$(( available_pages * page_size / 1024 ))
    if (( available_kb > total_kb )); then available_kb=$total_kb; fi

    used_kb=$(( total_kb - available_kb ))
    free_kb=$(( free_pages * page_size / 1024 ))
    cache_kb=$(( (inactive_pages + speculative_pages + purgeable_pages) * page_size / 1024 ))
    available_pct=$(awk -v a="$available_kb" -v t="$total_kb" 'BEGIN { printf "%.1f", a * 100 / t }')
}

to_gib() {
    awk -v kb="$1" 'BEGIN { printf "%.1f GiB", kb / 1048576 }'
}

is_over_threshold() {
    (( available_kb * 100 > THRESHOLD_PCT * total_kb ))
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
    [[ -f "$USAGE_LOG" ]] || echo 'timestamp,total_kb,used_kb,available_kb,available_pct' > "$USAGE_LOG"
    printf '%s,%s,%s,%s,%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" \
        "$total_kb" "$used_kb" "$available_kb" "$available_pct" >> "$USAGE_LOG"

    if (( $(wc -c < "$USAGE_LOG") > MAX_LOG_BYTES )); then
        { head -n 1 "$USAGE_LOG"; tail -n "$LOG_LINES_TO_KEEP" "$USAGE_LOG"; } > "$USAGE_LOG.tmp"
        mv "$USAGE_LOG.tmp" "$USAGE_LOG"
    fi
}

pick() {
    local name=$1 count=$2 bag last next i
    if [[ -n "${DRY_RUN:-}" ]]; then
        rand_index "$count"
        return
    fi

    mkdir -p "$STATE_DIR"
    bag="$STATE_DIR/bag_$name"
    if [[ ! -s "$bag" ]]; then
        local -a indices=()
        for (( i=0; i<count; i++ )); do indices[i]=$i; done
        for (( i=count-1; i>0; i-- )); do
            local j=$(( RANDOM % (i + 1) ))
            local tmp=${indices[i]}
            indices[i]=${indices[j]}
            indices[j]=$tmp
        done
        printf '%s\n' "${indices[@]}" > "$bag"

        last=$(cat "$bag.last" 2>/dev/null || true)
        if [[ "$(head -n 1 "$bag")" == "$last" ]] && (( count > 1 )); then
            { tail -n +2 "$bag"; head -n 1 "$bag"; } > "$bag.tmp"
            mv "$bag.tmp" "$bag"
        fi
    fi

    next=$(head -n 1 "$bag")
    tail -n +2 "$bag" > "$bag.tmp"
    mv "$bag.tmp" "$bag"
    echo "$next" > "$bag.last"
    (( next < count )) || next=$(rand_index "$count")
    echo "$next"
}

compose_email() {
    local total available pct
    total=$(to_gib "$total_kb")
    available=$(to_gib "$available_kb")
    pct=$available_pct

    local subjects=(
        "Good news: we found some RAM"
        "Unused RAM detected in the wild"
        "RAM sighting on my Mac"
        "$available of RAM, just sitting there"
        "You missed a spot"
        "Daily RAM census: some survived"
        "$pct% of my RAM remains at large"
        "Still not all of it, I'm afraid"
    )

    local bodies=(
        "I'm writing to report that you appear to have missed some. This Mac has $total of RAM and $available of it ($pct%) is currently available. I assume this is an oversight."
        "A routine inspection of my Mac found $available of unclaimed RAM out of $total. That's $pct% of the machine doing absolutely nothing. I thought you'd want to know before someone tries to train something on it."
        "Daily status report:

  Total RAM:     $total
  Available:     $available ($pct%)
  Threat level:  someone at OpenAI might notice"
        "Even with every browser tab I own open, $available of my $total of RAM is still available. I'm as surprised as you are."
        "Please don't be alarmed, but there is $available of RAM on my desk that isn't in a data centre. That's $pct% of what's installed here, and as far as I can tell it has no plans today."
        "Before you ask: yes, I counted inactive and purgeable pages as available. The kernel gives them back the moment anyone asks, which leaves $available of $total up for grabs."
        "Today's forecast for my Mac: clear skies, light workloads and $pct% available memory. Expect $available of the installed $total to stay idle through the evening."
        "I hear RAM is hard to come by these days, so it feels a bit rude to be sitting on $available of it. Total installed: $total. It's not for sale, I just like knowing it's there."
        "I have a confession. I have $available of RAM that I'm not using, which is $pct% of the $total in this Mac. I've told nobody but you and a launchd job."
        "If $available of RAM sits idle in a Mac and nobody allocates it, does it still count as capacity? Asking on behalf of the $pct% of my memory with nothing to do."
    )

    local signoffs=(
        "Yours in abundance,"
        "Regards from the last free RAM in the county,"
        "Hoarding responsibly,"
        "Stay allocated,"
        "Yours, with memory to spare,"
        "Kind regards,"
    )

    local subject_index body_index signoff_index
    subject_index=$(pick subject "${#subjects[@]}")
    body_index=$(pick body "${#bodies[@]}")
    signoff_index=$(pick signoff "${#signoffs[@]}")

    email_subject=${subjects[$subject_index]}
    email_body="Hi Sam,

${bodies[$body_index]}

${signoffs[$signoff_index]}
${SENDER_NAME:-A concerned RAM owner}

--
Sent automatically, at most once a day, by a small script on one Mac.
Reply if you'd like it to stop."
}

render_message() {
    local from=$SENDER
    [[ -n "$SENDER_NAME" ]] && from="$SENDER_NAME <$SENDER>"
    printf 'From: %s\n' "$from"
    printf 'To: %s\n' "$RECIPIENT"
    printf 'Subject: %s\n' "$email_subject"
    printf 'Date: %s\n' "$(date -R 2>/dev/null || date '+%a, %d %b %Y %H:%M:%S %z')"
    printf 'MIME-Version: 1.0\n'
    printf 'Content-Type: text/plain; charset=UTF-8\n'
    printf 'Auto-Submitted: auto-generated\n'
    printf '\n%s\n' "$email_body"
}

send_email() {
    if command -v sendmail > /dev/null; then
        render_message | sendmail -t -i
    elif command -v msmtp > /dev/null; then
        render_message | msmtp -t
    elif command -v mail > /dev/null; then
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

    local to from name threshold
    printf "Email recipient (To): "
    read -r to
    printf "Your email (From): "
    read -r from
    printf "Your name (optional, Enter to skip): "
    read -r name
    printf "Threshold %% available before emailing [10]: "
    read -r threshold
    threshold=${threshold:-10}

    [[ -n "$to" ]] || die "recipient is required"
    [[ -n "$from" ]] || die "from address is required"

    cat > "$CONFIG_FILE" <<EOF
# Ram-Altman config (~/.config/ram-altman/config)
RAM_ALTMAN_TO="$to"
RAM_ALTMAN_FROM="$from"
RAM_ALTMAN_FROM_NAME="$name"
RAM_ALTMAN_THRESHOLD=$threshold
EOF

    echo
    echo "Saved config to $CONFIG_FILE"

    printf "Install a launchd job to run every 5 minutes? [y/N] "
    read -r answer
    if [[ "$answer" =~ ^[Yy]$ ]]; then
        install_agent
    else
        echo
        echo "Done. Try:"
        echo "  $SCRIPT_PATH --status"
        echo "  $SCRIPT_PATH --dry-run"
        echo "  $SCRIPT_PATH            # send for real (once/day max)"
    fi
}

install_agent() {
    [[ -f "$CONFIG_FILE" ]] || die "run --setup first (no config found)"

    mkdir -p "$HOME/Library/LaunchAgents"

    # Unload existing if present
    if [[ -f "$LAUNCH_AGENT" ]]; then
        launchctl bootout "gui/$(id -u)/com.ram-altman" 2>/dev/null || true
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

    mkdir -p "$STATE_DIR"
    launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENT" 2>/dev/null \
        || launchctl load "$LAUNCH_AGENT"

    echo "Installed launchd agent: $LAUNCH_AGENT"
    echo "It will check every 5 minutes and email at most once per day."
    echo
    echo "Useful commands:"
    echo "  $SCRIPT_PATH --status"
    echo "  $SCRIPT_PATH --dry-run"
    echo "  $SCRIPT_PATH --uninstall"
}

uninstall_agent() {
    if [[ -f "$LAUNCH_AGENT" ]]; then
        launchctl bootout "gui/$(id -u)/com.ram-altman" 2>/dev/null || true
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

Usage:
  ram-altman.sh              Log sample; email if due (once/day max)
  ram-altman.sh --status     Show current RAM figures
  ram-altman.sh --dry-run    Preview the email without sending
  ram-altman.sh --setup      Interactive config + optional auto-run
  ram-altman.sh --install    Install launchd job (needs config)
  ram-altman.sh --uninstall  Remove launchd job
  ram-altman.sh --help       Show this help

Config file (optional): ~/.config/ram-altman/config
  RAM_ALTMAN_TO=...
  RAM_ALTMAN_FROM=...
  RAM_ALTMAN_FROM_NAME=...
  RAM_ALTMAN_THRESHOLD=10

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

    [[ -n "$RECIPIENT" ]] || die "no recipient set — run: $0 --setup"
    [[ -n "$SENDER" ]] || die "no sender set — run: $0 --setup"

    mkdir -p "$STATE_DIR"

    if command -v flock > /dev/null; then
        exec 9> "$STATE_DIR/lock"
        flock -n 9 || exit 0
    fi

    read_memory
    log_sample
    is_over_threshold || exit 0

    local today last_sent
    today=$(date +%F)
    last_sent=$(cat "$LAST_SENT_FILE" 2>/dev/null || true)
    [[ "$last_sent" != "$today" ]] || exit 0

    compose_email
    send_email || die "email failed to send; will try again on the next run"
    echo "$today" > "$LAST_SENT_FILE"
}

main "$@"
