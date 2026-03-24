#!/bin/bash
# Claude Code Statusline Hook
# Extracts rate_limits from statusline JSON and saves for UsageClaude menu bar app

INPUT=$(cat)
OUTFILE="$HOME/.claude/usage-tracker/rate_limits.json"
mkdir -p "$(dirname "$OUTFILE")"

if ! command -v jq &>/dev/null; then
    echo "ClaudeUsage"
    exit 0
fi

# Extract rate limit data
CS_PCT=$(echo "$INPUT" | jq -r '.rate_limits.five_hour.used_percentage // empty' 2>/dev/null)
ALL_PCT=$(echo "$INPUT" | jq -r '.rate_limits.seven_day.used_percentage // empty' 2>/dev/null)
SONNET_PCT=$(echo "$INPUT" | jq -r '.rate_limits.sonnet_only.used_percentage // empty' 2>/dev/null)
CS_RESET=$(echo "$INPUT" | jq -r '.rate_limits.five_hour.resets_at // empty' 2>/dev/null)
ALL_RESET=$(echo "$INPUT" | jq -r '.rate_limits.seven_day.resets_at // empty' 2>/dev/null)
SONNET_RESET=$(echo "$INPUT" | jq -r '.rate_limits.sonnet_only.resets_at // empty' 2>/dev/null)

if [ -n "$CS_PCT" ]; then
    NOW=$(date +%s)

    # Current session reset (relative)
    if [ -n "$CS_RESET" ]; then
        CS_EPOCH=$CS_RESET
        DIFF=$((CS_RESET - NOW))
        if [ "$DIFF" -lt 0 ]; then DIFF=0; fi
        HOURS=$((DIFF / 3600))
        MINS=$(((DIFF % 3600) / 60))
        CS_RESET_STR="in ${HOURS}h ${MINS}m"
    else
        CS_EPOCH=0
        CS_RESET_STR="unknown"
    fi

    # All models reset (absolute day/time)
    if [ -n "$ALL_RESET" ]; then
        ALL_EPOCH=$ALL_RESET
        ALL_RESET_STR=$(date -r "$ALL_RESET" "+%a %I:%M %p" 2>/dev/null || echo "unknown")
    else
        ALL_EPOCH=0
        ALL_RESET_STR="unknown"
    fi

    # Sonnet only reset — falls back to seven_day if not present
    if [ -z "$SONNET_PCT" ]; then
        SONNET_PCT=$ALL_PCT
    fi
    if [ -n "$SONNET_RESET" ]; then
        SONNET_EPOCH=$SONNET_RESET
        SONNET_RESET_STR=$(date -r "$SONNET_RESET" "+%a %I:%M %p" 2>/dev/null || echo "unknown")
    elif [ -n "$ALL_RESET" ]; then
        SONNET_EPOCH=$ALL_EPOCH
        SONNET_RESET_STR=$ALL_RESET_STR
    else
        SONNET_EPOCH=0
        SONNET_RESET_STR="unknown"
    fi

    cat > "$OUTFILE" << ENDJSON
{
  "current_session": {
    "used_percentage": $CS_PCT,
    "resets_at": "$CS_RESET_STR",
    "resets_at_epoch": $CS_EPOCH
  },
  "all_models": {
    "used_percentage": ${ALL_PCT:-0},
    "resets_at": "$ALL_RESET_STR",
    "resets_at_epoch": $ALL_EPOCH
  },
  "sonnet_only": {
    "used_percentage": ${SONNET_PCT:-0},
    "resets_at": "$SONNET_RESET_STR",
    "resets_at_epoch": ${SONNET_EPOCH:-0}
  },
  "updated_at": $NOW
}
ENDJSON
fi

# Output for terminal status line
MODEL=$(echo "$INPUT" | jq -r '.model.display_name // "Claude"' 2>/dev/null)
if [ -n "$CS_PCT" ]; then
    echo "$MODEL | ${CS_PCT}%"
else
    echo "$MODEL"
fi
