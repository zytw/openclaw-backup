#!/bin/bash
# =============================================================================
# OpenClaw Gateway Watchdog - Cron-based Self-Healing
# =============================================================================
# Simple, reliable watchdog that monitors and recovers the gateway
# Run via: crontab -e (add: */5 * * * * /path/to/gateway-watchdog-cron.sh)
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------
GATEWAY_PORT="${OPENCLAW_GATEWAY_PORT:-18789}"
GATEWAY_URL="http://localhost:${GATEWAY_PORT}/health"
GATEWAY_TOKEN="${OPENCLAW_GATEWAY_TOKEN:-}"

# Paths
OPENCLAW_DIR="$HOME/.openclaw"
SCRIPTS_DIR="$OPENCLAW_DIR/scripts"
LOG_DIR="$OPENCLAW_DIR/logs"
STATE_DIR="$OPENCLAW_DIR/watchdog"
BACKUP_DIR="$OPENCLAW_DIR"

# Files
LOG_FILE="$LOG_DIR/watchdog-cron.log"
STATE_FILE="$STATE_DIR/last-check"
COUNTER_FILE="$STATE_DIR/retry-counter"
LAST_SUCCESS_FILE="$STATE_DIR/last-success"

# Settings
MAX_RETRIES=3
CHECK_INTERVAL=300        # 5 minutes
HEALTH_TIMEOUT=10
RESTART_WAIT=30
BACKOFF_BASE=60            # 1 minute base for backoff

# Discord webhook (optional)
DISCORD_WEBHOOK="https://discord.com/api/webhooks/1478003811980410893/-9md0-HNO-BUcWxrhFQ54Sp9o71Us4bMQiZ5_wFINzRR4-qu_HqdkCdCkFpb-j1DEm0M"

# -----------------------------------------------------------------------------
# Initialize
# -----------------------------------------------------------------------------
mkdir -p "$LOG_DIR" "$STATE_DIR"
touch "$LOG_FILE"

log() {
    local level="$1"
    local msg="$2"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $msg" | tee -a "$LOG_FILE"
}

# -----------------------------------------------------------------------------
# Helper Functions
# -----------------------------------------------------------------------------

get_retry_count() {
    if [[ -f "$COUNTER_FILE" ]]; then
        cat "$COUNTER_FILE"
    else
        echo "0"
    fi
}

increment_retry() {
    local count=$(get_retry_count)
    echo $((count + 1)) > "$COUNTER_FILE"
    date +%s > "$STATE_FILE"
}

reset_retry() {
    echo "0" > "$COUNTER_FILE"
    date +%s > "$LAST_SUCCESS_FILE"
}

is_in_backoff() {
    if [[ ! -f "$STATE_FILE" ]]; then
        return 1
    fi

    local last_check=$(cat "$STATE_FILE")
    local now=$(date +%s)
    local elapsed=$((now - last_check))
    local count=$(get_retry_count)
    local backoff=$((BACKOFF_BASE * (count + 1)))

    if [[ $elapsed -lt $backoff ]]; then
        return 0
    fi
    return 1
}

send_notification() {
    local title="$1"
    local message="$2"

    log "NOTIFY" "$title: $message"

    if [[ -n "$DISCORD_WEBHOOK" ]]; then
        curl -s -o /dev/null -w "%{http_code}" \
            -X POST "$DISCORD_WEBHOOK" \
            -H "Content-Type: application/json" \
            -d "{\"content\": \"**$title**\n\n$message\"}" \
            2>/dev/null || true
    fi
}

# -----------------------------------------------------------------------------
# Core Functions
# -----------------------------------------------------------------------------

check_gateway_health() {
    local http_code
    http_code=$(curl -s -o /dev/null -w "%{http_code}" \
        --max-time "$HEALTH_TIMEOUT" \
        "$GATEWAY_URL" 2>/dev/null || echo "000")

    if [[ "$http_code" == "200" ]]; then
        echo "OK"
        return 0
    else
        log "WARN" "Gateway health check failed: HTTP $http_code"
        echo "FAIL:$http_code"
        return 1
    fi
}

restart_gateway() {
    log "ACTION" "Attempting to restart gateway..."

    # Use the openclaw CLI if available
    if command -v openclaw &>/dev/null; then
        if openclaw gateway restart 2>&1 | tee -a "$LOG_FILE"; then
            log "INFO" "Gateway restart command succeeded"
            return 0
        fi
    fi

    # Fallback: use launchctl directly
    log "INFO" "Trying launchctl restart..."

    if launchctl kickstart -k "gui/$(id -u)/ai.openclaw.gateway" 2>>"$LOG_FILE"; then
        log "INFO" "Gateway restart via launchctl succeeded"
        return 0
    fi

    # Another fallback: stop then start
    log "INFO" "Trying launchctl stop/start..."
    launchctl stop ai.openclaw.gateway 2>>"$LOG_FILE" || true
    sleep 2
    launchctl start ai.openclaw.gateway 2>>"$LOG_FILE" || true

    return 0
}

fix_config() {
    log "ACTION" "Attempting config fix..."

    if ! command -v openclaw &>/dev/null; then
        log "WARN" "openclaw command not found, skipping config fix"
        return 1
    fi

    # Try openclaw doctor --fix
    if openclaw doctor --fix 2>&1 | tee -a "$LOG_FILE"; then
        log "INFO" "Config fix completed"
        return 0
    fi

    log "WARN" "Config fix returned non-zero, checking if it worked..."

    return 0
}

restore_backup() {
    log "ACTION" "Attempting to restore config backup..."

    local backup_files=(
        "$BACKUP_DIR/openclaw.json.bak"
        "$BACKUP_DIR/openclaw.json.bak.1"
        "$BACKUP_DIR/openclaw.json.bak.2"
    )

    for backup in "${backup_files[@]}"; do
        if [[ -f "$backup" ]]; then
            log "INFO" "Restoring from backup: $backup"

            # Backup current config first
            cp "$OPENCLAW_DIR/openclaw.json" "$OPENCLAW_DIR/openclaw.json.corrupted" 2>/dev/null || true

            # Restore backup
            cp "$backup" "$OPENCLAW_DIR/openclaw.json"
            log "INFO" "Config restored from $backup"

            return 0
        fi
    done

    log "ERROR" "No config backups found!"
    return 1
}

# -----------------------------------------------------------------------------
# Main Logic
# -----------------------------------------------------------------------------

main() {
    log "INFO" "========== Gateway Watchdog Check Started =========="

    # Check if already in backoff period
    if is_in_backoff; then
        local count=$(get_retry_count)
        log "INFO" "In backoff period (retry $count, max $MAX_RETRIES), skipping..."
        exit 0
    fi

    # Step 1: Check gateway health
    local health_result
    if health_result=$(check_gateway_health); then
        log "INFO" "Gateway is healthy"

        # Reset retry counter on success
        if [[ $(get_retry_count) -gt 0 ]]; then
            log "INFO" "Gateway recovered! Resetting retry counter."
            send_notification "Gateway Recovered" "Gateway is now healthy. Previous issues resolved."
        fi
        reset_retry
        exit 0
    fi

    # Step 2: Gateway is unhealthy - increment retry count
    increment_retry
    local count=$(get_retry_count)
    local http_code=${health_result#FAIL:}

    log "WARN" "Gateway unhealthy (attempt $count/$MAX_RETRIES)"

    # Step 3: Try to restart the gateway
    if restart_gateway; then
        log "INFO" "Restart command sent, waiting ${RESTART_WAIT}s..."
        sleep "$RESTART_WAIT"

        # Check if restart fixed the issue
        if check_gateway_health &>/dev/null; then
            log "INFO" "Gateway recovered after restart!"
            send_notification "Gateway Recovered" "Restart succeeded. Gateway is healthy again."
            reset_retry
            exit 0
        fi
    fi

    # Step 4: If restart didn't work and we've tried at least twice, try config fix
    if [[ $count -ge 2 ]]; then
        log "INFO" "Restart failed, attempting config fix..."
        fix_config

        # Restart after config fix
        sleep 5
        restart_gateway
        sleep "$RESTART_WAIT"

        if check_gateway_health &>/dev/null; then
            log "INFO" "Gateway recovered after config fix!"
            send_notification "Gateway Fixed" "Config fix succeeded. Gateway is healthy."
            reset_retry
            exit 0
        fi
    fi

    # Step 5: If still failing, try restoring backup
    if [[ $count -ge 3 ]]; then
        log "WARN" "Config fix failed, attempting backup restore..."

        if restore_backup; then
            # Restart after restore
            sleep 5
            restart_gateway
            sleep "$RESTART_WAIT"

            if check_gateway_health &>/dev/null; then
                log "INFO" "Gateway recovered after backup restore!"
                send_notification "Gateway Recovered" "Restored from backup. Gateway is healthy."
                reset_retry
                exit 0
            fi
        fi
    fi

    # Step 6: All attempts failed
    log "ERROR" "All recovery attempts failed (attempt $count/$MAX_RETRIES)"

    if [[ $count -ge $MAX_RETRIES ]]; then
        send_notification "🚨 Gateway Recovery Failed" "All $MAX_RETRIES recovery attempts failed. Manual intervention required.\n\nCheck logs: $LOG_FILE"
    fi

    log "INFO" "========== Watchdog Check Completed (failed) =========="
    exit 1
}

# Run main
main "$@"
