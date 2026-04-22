#!/usr/bin/env bash

# to enable make sure the script is executable:
#
# chmod 0700 statusline.sh
#
# then add something like the following to your ~/.claude/settings.json
# replacing /PATH/TO with where you put the script, e.g. ~/.claude,
# ${HOME}/bin, /usr/local/bin, etc.
#
# {
#   "statusLine": {
#     "type": "command",
#     "command": "/PATH/TO/statusline.sh"
#   }
# }
#
# based on: https://code.claude.com/docs/en/statusline

# --- input ---
input=$(cat)

# --- colors ---
CYAN='\033[36m'
GREEN='\033[32m'
RED='\033[31m'
RESET='\033[0m'
YELLOW='\033[33m'

# --- functions ---
limit_color() {
  local pct

  pct=$(printf '%.0f' "$1")

  if [ "$pct" -ge 90 ]; then
    echo "$RED"
  elif [ "$pct" -ge 70 ]; then
    echo "$YELLOW"
  else
    echo "$GREEN"
  fi
}

# --- raw data ---
# rate limit fields use "" as the absent sentinel
IFS=$'\t' read -r COST CTX_MAX DURATION_MS FIVE_H MODEL PCT WEEK < <(
  echo "$input" | jq -r '[
    (.cost.total_cost_usd // 0),
    (.context_window.context_window_size // 0),
    (.cost.total_duration_ms // 0),
    (.rate_limits.five_hour.used_percentage // ""),
    .model.display_name,
    (.context_window.used_percentage // 0 | floor),
    (.rate_limits.seven_day.used_percentage // "")
  ] | @tsv'
)

# --- derived ---
# context bar
BAR_COLOR=$(limit_color "$PCT")
FILLED=$((PCT / 10)); EMPTY=$((10 - FILLED))
printf -v FILL "%${FILLED}s"
printf -v PAD "%${EMPTY}s"
BAR="${FILL// /█}${PAD// /░}"

# cost
COST_FMT=$(printf '$%.2f' "$COST")

# tokens
CTX_USED_K="$((PCT * CTX_MAX / 100 / 1000))k/$((CTX_MAX / 1000))k"

# duration
MINS=$((DURATION_MS / 60000))
SECS=$(((DURATION_MS % 60000) / 1000))

# rate limits
LIMITS=""
if [ -n "$FIVE_H" ]; then
  C=$(limit_color "$FIVE_H")
  PCT5=$(printf '%.0f' "$FIVE_H")
  LIMITS="${C}5h: ${PCT5}%${RESET}"
fi

if [ -n "$WEEK" ]; then
  C=$(limit_color "$WEEK")
  PCTW=$(printf '%.0f' "$WEEK")
  LIMITS="${LIMITS:+$LIMITS }${C}7d: ${PCTW}%${RESET}"
fi

# --- output ---
LINE1="${CYAN}[$MODEL]${RESET}${LIMITS:+ | $LIMITS}"
LINE2="${BAR_COLOR}${BAR}${RESET} ${PCT}% | ${BAR_COLOR}${CTX_USED_K}${RESET} | ${YELLOW}${COST_FMT}${RESET} | ⏱️ ${MINS}m ${SECS}s"
# strip ansi escape sequences to get real length for width comparison
STRIPPED=$(echo -e "$LINE1 | $LINE2" | sed $'s/\033\[[0-9;]*m//g')
TERMINAL_COLUMNS=$(tput cols 2>/dev/null || echo 80)

if [ "${#STRIPPED}" -le "$TERMINAL_COLUMNS" ]; then
  echo -e "$LINE1 | $LINE2"
else
  echo -e "$LINE1"
  echo -e "$LINE2"
fi
