#!/bin/bash
# Keeps every league in internal/leagues/leagues.json up
# to date from Cricsheet. Run daily by .github/workflows/cricsheet-update.yml.
#
#   cricsheet_update.sh          daily: load Cricsheet's "recently added" zip (all leagues, last 7 days)
#   cricsheet_update.sh full     weekly: re-download every league archive into its folder, then load new matches
#
# Both modes refresh people.csv first; the seeder then syncs player names to
# Cricsheet's unique_name and refreshes player slugs.
set -euo pipefail

MODE="${1:-daily}"
PARSER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="$PARSER_DIR/logs/cricsheet_update.log"
TMP_DIR=$(mktemp -d)

mkdir -p "$PARSER_DIR/logs"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

cd "$PARSER_DIR"

log "Starting Cricsheet update ($MODE)"

log "Downloading people register"
curl -sSfL -o "$TMP_DIR/people.csv" https://cricsheet.org/register/people.csv
mv "$TMP_DIR/people.csv" "$PARSER_DIR/people.csv"

case "$MODE" in
    daily)
        log "Downloading recently_added_7_csv2.zip"
        curl -sSfL -o "$TMP_DIR/recent.zip" https://cricsheet.org/downloads/recently_added_7_csv2.zip
        mkdir -p "$TMP_DIR/recent"
        unzip -q -o "$TMP_DIR/recent.zip" -d "$TMP_DIR/recent"

        log "Running seeder on recently added matches"
        go run ./cmd/seeder -dir "$TMP_DIR/recent" 2>&1 | tee -a "$LOG_FILE"
        ;;
    full)
        for source in $(go run ./cmd/seeder -list-sources); do
            log "Downloading $source.zip"
            curl -sSfL -o "$TMP_DIR/$source.zip" "https://cricsheet.org/downloads/$source.zip"
            mkdir -p "$PARSER_DIR/$source"
            unzip -q -o "$TMP_DIR/$source.zip" -d "$PARSER_DIR/$source"
        done

        log "Running seeder on all league folders"
        go run ./cmd/seeder 2>&1 | tee -a "$LOG_FILE"
        ;;
    *)
        echo "Usage: $0 [daily|full]" >&2
        exit 1
        ;;
esac

log "Cricsheet update complete"
