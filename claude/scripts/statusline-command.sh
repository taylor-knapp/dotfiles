#!/bin/bash
#
# Claude Code Statusline Command
# ===============================
#
# OUTPUT FORMAT:
#   Line 1: Model (CtxSize) | repo (branch) | ctx [bar] X% | $ [bar] Y% [reset hint]
#   Line 2: Costs: $A session | $B day | $C mo | $D Mtok
#
# COMPONENTS:
#   - Model:     Current Claude model (e.g., "Opus 4.6")
#   - CtxSize:   Context window size (e.g., "200K")
#   - effort:    Reasoning effort level from .effort.level (e.g. "high"); omitted if unsupported
#   - repo:      Git repository name
#   - branch:    Current git branch
#   - ctx [bar]: Context window usage relative to autocompact threshold
#                Calculated as: used_tokens / compact_window * 100
#                Where compact_window = CLAUDE_CODE_AUTO_COMPACT_WINDOW (default: ctx_window)
#                Color based on effective percentage (green <70%, yellow 70-89%, red >=90%)
#   - $ [bar] Y%: Monthly oktapus budget used. Omitted when the budget cache has no data.
#                Used % = spent / (spent + remaining) * 100 (shown as the fill and the text)
#                Color based on pace (see COLOR THRESHOLDS), not on the used %
#                Over 90%, the reset hint follows: "♻️ oktapus budget reset" while the
#                self reset is available. Once the self reset is used, "🙅‍♂️♻️" always shows.
#   - $A session: Cost of this conversation
#   - $B day:    Cost of the current local day (from ccusage daily data)
#   - $C mo:     Cost over last 30 days (from ccusage)
#   - $D Mtok:   Base input price per million tokens for the current model
#                Opus $4, Sonnet $2, Haiku $0.10 (green) up to 100K used tokens, $0.50 (red) above
#
# COLOR THRESHOLDS:
#   ctx bar: Green <70%, Yellow 70-89%, Red >=90% (effective ctx %)
#   $ bar:   Green pace <90%, Yellow pace 90-100%, Red pace >100%
#            Pace = projected month-end spend as a % of the budget:
#            used % / share of the month elapsed (UTC, the budget resets 00:00 UTC on the 1st)
#
# DATA SOURCES:
#   - oktapus budget --json: spent, remaining, selfResetAvailable, selfResetUsedAt
#   - ccusage (local JSONL logs): monthly cost
#   - Statusline JSON input: model, context %, session cost, cwd
#   - CLAUDE_CODE_AUTO_COMPACT_WINDOW env var: compact window in tokens (default: ctx window)
#
# CACHING:
#   - ccusage cache: /tmp/claude/statusline-ccusage-cache.json (300s TTL)
#   - budget cache: /tmp/claude/statusline-budget-cache.json (300s TTL)
#   - All refresh in background to avoid blocking statusline
#   - Stale cache is preserved; atomic writes prevent corruption
#   - Staleness indicator (Xm) shown when cache exceeds TTL
#

# Without oktapus, render the legacy layout (5-hour block, weekly bar, ccusage block cost).
# Check before reading stdin so the legacy script receives the same JSON.
if ! command -v oktapus >/dev/null 2>&1; then
    exec bash "${0%/*}/statusline-command-legacy.sh"
fi

input=$(cat)

# ==== Color definitions ====
GREEN=$'\033[38;2;43;147;72m'     # #2b9348
YELLOW=$'\033[38;2;254;228;64m'   # #fee440
RED=$'\033[38;2;255;89;94m'       # #ff595e
LIGHT=$'\033[38;2;248;249;250m'   # #f8f9fa
DIM=$'\033[38;2;73;80;87m'        # #212529 lightened
RESET=$'\033[0m'

# ==== Progress bar function ====
# Args: $1=fill_pct (0-100), $2=color_pct (determines color threshold, 0-100),
#       $3=color (optional; when set, it replaces the threshold color)
make_bar() {
    local fill_pct=${1:-0}
    local color_pct=${2:-$fill_pct}
    local color=${3:-}
    local width=5

    local filled=$(( fill_pct * width / 100 ))
    [[ $fill_pct -gt 0 && $filled -eq 0 ]] && filled=1
    [[ $filled -gt $width ]] && filled=$width
    local empty=$(( width - filled ))

    if [[ -z "$color" ]]; then
        if [[ $color_pct -ge 90 ]]; then
            color="$RED"
        elif [[ $color_pct -ge 70 ]]; then
            color="$YELLOW"
        else
            color="$GREEN"
        fi
    fi

    local bar="" empty_bar="" i
    for ((i=0; i<filled; i++)); do bar+="█"; done
    for ((i=0; i<empty; i++)); do empty_bar+="░"; done

    printf '%s' "${color}${bar}${DIM}${empty_bar}${RESET}"
}

# ==== Extract values from JSON ====
# Single jq pass — one value per line so we fork once instead of six times.
# Do NOT switch this to @tsv + `IFS=$'\t' read`: tab is an IFS whitespace
# character, so empty fields collapse and every later value shifts left.
{
    read -r model
    read -r effort
    read -r context_used
    read -r context_total
    read -r session_cost
    read -r cwd
} <<<"$(
    echo "$input" | jq -r '
        .model.display_name // "Claude",
        .effort.level // "",
        (.context_window.used_percentage // 0 | round),
        (.context_window.context_window_size // 0 | round),
        .cost.total_cost_usd // 0,
        .cwd // ""
    '
)"

# ==== Calculate effective ctx percentage ====
# compact_window: token budget for compaction (defaults to full context window)
# Effective % = used_tokens / compact_window * 100
compact_window="${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-$context_total}"
# Cap at actual context window
if [[ "$compact_window" -gt "$context_total" ]] 2>/dev/null; then
    compact_window="$context_total"
fi

# ==== Format model with effort and context window size ====
# Format: "Model: effort (CtxSizeK)" — e.g. "Opus 4.8: high (200K)"
# Shows the compact window when set (what the ctx bar measures against),
# otherwise the full context window.
# Effort level (/effort low|medium|high|xhigh|max) comes from .effort.level in the
# statusline JSON input. It is only present when the current model supports
# reasoning effort, so it is omitted when absent.
model_display="$model"
[[ -n "$effort" ]] && model_display="$model: $effort"
if [[ "$compact_window" -gt 0 ]] 2>/dev/null; then
    ctx_size_k=$(( compact_window / 1000 ))
    model_display="$model_display (${ctx_size_k}K)"
fi
if [[ $compact_window -gt 0 ]] 2>/dev/null; then
    ctx_effective_pct=$(awk "BEGIN {
        used_tokens = $context_used * $context_total / 100
        v = used_tokens / $compact_window * 100
        printf \"%.0f\", (v > 100 ? 100 : v)
    }")
else
    ctx_effective_pct=$context_used
fi

# ==== Base token price (per million input tokens) ====
# Opus and Sonnet have fixed prices. Haiku is tiered on used context tokens:
# green $0.10 at or below 100K, red $0.50 above 100K.
used_tokens=$(( context_used * context_total / 100 ))
base_token_segment=""
case "$model" in
    *Opus*)   base_token_segment=" | \$4 Mtok" ;;
    *Sonnet*) base_token_segment=" | \$2 Mtok" ;;
    *Haiku*)
        if [[ $used_tokens -le 100000 ]]; then
            base_token_segment=" | ${GREEN}\$0.10 Mtok${RESET}"
        else
            base_token_segment=" | ${RED}\$0.50 Mtok${RESET}"
        fi
        ;;
esac

# ==== Get repo name, branch, and worktree info ====
# One rev-parse for all four values; --path-format applies to the options after it,
# so reset it to default before --abbrev-ref. Output order matches the flag order.
# The subshell cd replaces `git -C`, which the nono sandbox denies.
{
    read -r git_common_dir
    read -r git_dir
    read -r git_toplevel
    read -r branch
} <<<"$(cd "$cwd" && git rev-parse \
    --path-format=absolute --git-common-dir --git-dir --show-toplevel \
    --path-format=relative --abbrev-ref HEAD 2>/dev/null)"

# Outside a repo, rev-parse writes only to stderr and these stay empty. The
# leading-slash test also rejects any git version that prints a bare `.git`.
if [[ "$git_common_dir" == /* ]]; then
    repo="${git_common_dir%/*}"
    repo="${repo##*/}"
else
    git_common_dir=""
    git_dir=""
    repo="${cwd##*/}"
    [[ -z "$repo" ]] && repo="unknown"
fi
[[ -z "$branch" ]] && branch="unknown"

is_worktree=false
worktree_name=""
if [[ -n "$git_dir" && -n "$git_common_dir" && "$git_dir" != "$git_common_dir" ]]; then
    is_worktree=true
    worktree_name="${git_toplevel%/}"
    worktree_name="${worktree_name##*/}"
fi

if [[ "$is_worktree" == "true" ]]; then
    location="$repo ($worktree_name: $branch)"
else
    location="$repo ($branch)"
fi

# ==== Cache files (budget, monthly cost) ====
ccusage_cache_file="/tmp/claude/statusline-ccusage-cache.json"
budget_cache_file="/tmp/claude/statusline-budget-cache.json"
cache_max_age=300

# One `date` and one `stat` for all caches instead of one of each per cache.
# stat silently skips missing files, so the mtimes are keyed by filename rather
# than by output position — position would shift when only one cache exists.
now_epoch=$(date +%s)

cc_cache_mtime=0
budget_cache_mtime=0
while read -r _mtime _name; do
    case "$_name" in
        "$ccusage_cache_file") cc_cache_mtime="$_mtime" ;;
        "$budget_cache_file")  budget_cache_mtime="$_mtime" ;;
    esac
done <<<"$(stat -f '%m %N' "$ccusage_cache_file" "$budget_cache_file" 2>/dev/null)"

if [[ "$cc_cache_mtime" != 0 ]]; then
    cc_age=$((now_epoch - cc_cache_mtime))
else
    cc_age=999999
fi
if [[ "$budget_cache_mtime" != 0 ]]; then
    budget_age=$((now_epoch - budget_cache_mtime))
else
    budget_age=999999
fi

# ==== ccusage cache (monthly cost) ====
# --offline can be added to speed up queries, but then often misses pricing data for the latest models
if [[ $cc_age -gt $cache_max_age ]]; then
    mkdir -p /tmp/claude
    (
        block_data=$(ccusage blocks --active --json --token-limit max 2>/dev/null)
        daily_data=$(ccusage --json 2>/dev/null)
        if [[ -n "$block_data" && -n "$daily_data" ]]; then
            combined="{\"block\": $block_data, \"daily\": $daily_data}"
            if echo "$combined" | jq -e . >/dev/null 2>&1; then
                echo "$combined" > "${ccusage_cache_file}.tmp" && mv "${ccusage_cache_file}.tmp" "$ccusage_cache_file"
            fi
        fi
    ) &
fi

# ==== oktapus budget cache (monthly $ usage, self reset state) ====
# Keep the cache only when the output has a spent value, so a failed run never
# replaces good data with an error message.
if [[ $budget_age -gt $cache_max_age ]]; then
    mkdir -p /tmp/claude
    (
        budget_data=$(oktapus budget --json 2>/dev/null)
        if echo "$budget_data" | jq -e '.spent' >/dev/null 2>&1; then
            echo "$budget_data" > "${budget_cache_file}.tmp" && mv "${budget_cache_file}.tmp" "$budget_cache_file"
        fi
    ) &
fi

# ==== Read oktapus budget ====
# Used % = spent / (spent + remaining). The budget limit includes grants and
# boosts, so this ratio holds without reading those fields.
budget_available=false
budget_percent=0
budget_color=""
budget_marker=""
if [[ -f "$budget_cache_file" ]]; then
    {
        read -r budget_spent
        read -r budget_remaining
        read -r self_reset_available
        read -r self_reset_used_at
    } <<<"$(
        jq -r '
            .spent // "",
            .remaining // "",
            (.selfResetAvailable == true),
            .selfResetUsedAt // ""
        ' < "$budget_cache_file" 2>/dev/null
    )"

    if [[ -n "$budget_spent" && -n "$budget_remaining" ]]; then
        budget_available=true
        budget_percent=$(awk "BEGIN {
            total = $budget_spent + $budget_remaining
            if (total <= 0) { print 0; exit }
            v = $budget_spent * 100 / total
            printf \"%.0f\", (v > 100 ? 100 : v)
        }")

        # Pace check: projected month-end spend as a % of the budget, where
        # projected = used % / share of the month elapsed. The month runs from
        # 00:00 UTC on the 1st to 00:00 UTC on the next 1st, the same reset time.
        month_start_epoch=$(date -u -v1d -v0H -v0M -v0S +%s)
        next_month_start_epoch=$(date -u -v1d -v0H -v0M -v0S -v+1m +%s)
        budget_pace_band=$(awk "BEGIN {
            total = $budget_spent + $budget_remaining
            elapsed = ($now_epoch - $month_start_epoch) / ($next_month_start_epoch - $month_start_epoch)
            if (total <= 0 || elapsed <= 0) { print \"green\"; exit }
            projected = $budget_spent * 100 / total / elapsed
            if (projected > 100) print \"red\"; else if (projected >= 90) print \"yellow\"; else print \"green\"
        }")
        case "$budget_pace_band" in
            red)    budget_color="$RED" ;;
            yellow) budget_color="$YELLOW" ;;
            *)      budget_color="$GREEN" ;;
        esac

        if [[ -n "$self_reset_used_at" ]]; then
            budget_marker=" 🙅‍♂️♻️"
        elif [[ $budget_percent -ge 90 && "$self_reset_available" == "true" ]]; then
            budget_marker=" ♻️ oktapus budget reset"
        fi
    fi
fi

# ==== Read ccusage data (day and monthly cost) ====
# One jq pass returns both values, one per line. The day is the local date, the same
# clock ccusage uses for its daily periods.
month_cost="0"
day_cost="0"
if [[ -f "$ccusage_cache_file" ]]; then
    {
        read -r month_cost
        read -r day_cost
    } <<<"$(jq -r '
        (now - 30 * 86400 | strftime("%Y-%m-%d")) as $d |
        (now | localtime | strftime("%Y-%m-%d")) as $today |
        ([.daily.daily[] | select(.period >= $d) | .totalCost] | add // 0),
        ([.daily.daily[] | select(.period == $today) | .totalCost] | add // 0)
    ' < "$ccusage_cache_file" 2>/dev/null)"
    month_cost="${month_cost:-0}"
    day_cost="${day_cost:-0}"
fi

# ==== Staleness indicator ====
cc_stale=""
if [[ -f "$ccusage_cache_file" && $cc_age -gt $cache_max_age ]]; then
    cc_stale=" ($(( cc_age / 60 ))m)"
fi

# ==== Output ====
ctx_bar=$(make_bar "$ctx_effective_pct" "$ctx_effective_pct")
session_cost_display=$(printf "\$%.2f" "$session_cost")
day_cost_display=$(printf "\$%.2f" "$day_cost")
month_cost_display=$(printf "\$%.0f" "$month_cost")

line1="${RESET}${model_display} | ${location} | ctx [${ctx_bar}${RESET}] ${ctx_effective_pct}%"
if [[ "$budget_available" == "true" ]]; then
    blk_bar=$(make_bar "$budget_percent" "$budget_percent" "$budget_color")
    line1+=" | \$ [${blk_bar}${RESET}] ${budget_percent}%${budget_marker}"
fi

line2="Costs: ${session_cost_display} session | ${day_cost_display} day | ${month_cost_display} mo${cc_stale}${base_token_segment}${RESET}"

printf '%s\n%s' "$line1" "$line2"
