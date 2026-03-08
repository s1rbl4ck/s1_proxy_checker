#!/bin/bash

# Check if the user provided the target URL
if [ -z "$1" ]; then
    echo "Usage: ./proxy_checker.sh <target_url> [proxy_file]"
    echo "Example: ./proxy_checker.sh https://google.com proxies.txt"
    exit 1
fi

TARGET="$1"
# Default to proxies.txt if no file is specified
PROXY_FILE="${2:-proxies.txt}"
OUTPUT_FILE="working_proxies.txt"
THREADS=20
USER_AGENT="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/119.0.0.0 Safari/537.36"

# Ensure proxy file exists
if [ ! -f "$PROXY_FILE" ]; then
    echo "Error: File $PROXY_FILE not found!"
    exit 1
fi

# Count total proxies and setup progress tracking
TOTAL=$(grep -c . "$PROXY_FILE")
SCANNED_FILE=$(mktemp)
export TOTAL SCANNED_FILE

# Hide cursor and cleanup on exit
tput civis
trap "rm -f $SCANNED_FILE; tput cnorm; echo; exit" INT TERM EXIT

> "$OUTPUT_FILE"

echo "🚀 Target: $TARGET"
echo "📂 File:   $PROXY_FILE"
echo "🧵 Threads: $THREADS"
echo "----------------------------------------------------------"

# Internal check function
check_proxy() {
    local PROXY=$1
    local TARGET=$2
    local UA=$3
    local OUT=$4
    local TOTAL=$5
    local SCANNED_FILE=$6

    # The magic: -w gives us status and time
    RESULT=$(curl -L -s -o /dev/null -w "%{http_code} %{time_total}" \
        -x "$PROXY" "$TARGET" \
        -A "$UA" \
        --connect-timeout 5 --max-time 10)

    STATUS=$(echo $RESULT | cut -d' ' -f1)
    LATENCY=$(echo $RESULT | cut -d' ' -f2)

    # Print result line (use \r and \e[K to clear footer residuals if any)
    if [ "$STATUS" -eq 200 ]; then
        printf "\r\e[32m[ WORKING ]\e[0m %-25s | Latency: %s s\e[K\n" "$PROXY" "$LATENCY"
        echo "$PROXY" >> "$OUT"
    else
        printf "\r\e[31m[ FAILED  ]\e[0m %-25s | Status: %s\e[K\n" "$PROXY" "$STATUS"
    fi

    # Update Scanned count
    echo "1" >> "$SCANNED_FILE"
    local SCANNED=$(wc -l < "$SCANNED_FILE")
    local PERCENT=$(( SCANNED * 100 / TOTAL ))
    local TERM_LINES=$(tput lines)

    # Update Sticky Footer
    # \e[s - Save cursor
    # \e[<L>;<C>H - Move to line/col
    # \e[48;5;238m - Dark grey background
    # \e[38;5;15m - White text
    # \e[K - Clear line
    # \e[u - Restore cursor
    printf "\e[s\e[${TERM_LINES};1H\e[48;5;238m\e[38;5;15m 📊 Checked: $SCANNED / $TOTAL ($PERCENT%%) \e[0m\e[K\e[u"
}

export -f check_proxy

# Launching threads
cat "$PROXY_FILE" | xargs -I {} -P "$THREADS" bash -c "check_proxy '{}' '$TARGET' '$USER_AGENT' '$OUTPUT_FILE' '$TOTAL' '$SCANNED_FILE'"

echo "----------------------------------------------------------"
echo "✅ Check complete. Results saved to: $OUTPUT_FILE"
