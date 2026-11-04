#!/bin/bash
# Claude Code statusLine - two rows of pastel pills, for light terminals
# Row 1: model | effort | cwd | branch +dirty
# Row 2: ctx bar% + tokens | cache expiry | cost (estimate) | duration + api | time + version

input=$(cat)

# Parse all fields via one jq call; numbers floored, missing fields defaulted
IFS=$'\t' read -r model git_dir ctx_pct in_tok ctx_size cost dur_ms api_ms thinking effort ver cache_warm cache_exp <<< "$(
  printf '%s' "$input" | jq -r '
    def num: if type == "number" then floor else 0 end;
    [
      ((.model.display_name // .model.id // "?") | sub("^Claude "; "") | sub(" \\(1[Mm] context\\)"; "[1M]") | sub(" \\(200k context\\)"; "[200k]")),
      (.workspace.current_dir // .cwd // "."),
      (.context_window.used_percentage // -1 | num),
      (.context_window.total_input_tokens | num),
      (.context_window.context_window_size | num),
      (.cost.total_cost_usd // 0),
      (.cost.total_duration_ms | num),
      (.cost.total_api_duration_ms | num),
      (if .thinking.enabled then 1 else 0 end),
      (.effort.level // "-"),
      (.version // "-"),
      (if .prompt_cache.warm then 1 else 0 end),
      (.prompt_cache.expires_at | num)
    ] | map(tostring | gsub("[\t\n\r]"; " ")) | join("\t")'
)"

# Defaults if parse/read failed
model=${model:-?}
git_dir=${git_dir:-.}
ctx_pct=${ctx_pct:--1}
in_tok=${in_tok:-0}
ctx_size=${ctx_size:-0}
cost=$(printf '%.2f' "${cost:-0}")
dur_ms=${dur_ms:-0}
api_ms=${api_ms:-0}
thinking=${thinking:-0}
effort=${effort:--}
ver=${ver:--}
cache_exp=${cache_exp:-0}

cwd=${git_dir%/}
cwd=${cwd##*/}
{ [ -n "$cwd" ] && [ "$cwd" != "." ]; } || cwd="~"

# Git branch (best-effort); fall back to short hash when detached HEAD
git_branch=""
if [ -n "$git_dir" ] && [ "$git_dir" != "." ] && [ -d "$git_dir" ]; then
  git_branch=$(GIT_OPTIONAL_LOCKS=0 git -C "$git_dir" branch --show-current 2>/dev/null || true)
  if [ -z "$git_branch" ]; then
    short=$(GIT_OPTIONAL_LOCKS=0 git -C "$git_dir" rev-parse --short HEAD 2>/dev/null || true)
    if [ -n "$short" ]; then
      git_branch="@$short"
    fi
  fi
fi

# Git dirty count
git_dirty=""
if [ -n "$git_branch" ]; then
  n=$(GIT_OPTIONAL_LOCKS=0 git -C "$git_dir" status --porcelain 2>/dev/null | grep -c . || true)
  n=${n// /}
  if [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null; then
    git_dirty="$n"
  fi
fi

# Duration formatter
fmt_duration() {
  local ms=${1:-0}
  case "$ms" in ''|*[!0-9]*) ms=0 ;; esac
  local s=$((ms / 1000))
  if [ "$s" -ge 3600 ]; then
    printf "%dh%dm" $((s / 3600)) $(((s % 3600) / 60))
  elif [ "$s" -ge 60 ]; then
    printf "%dm%ds" $((s / 60)) $((s % 60))
  else
    printf "%ds" "$s"
  fi
}
dur=$(fmt_duration "$dur_ms")

# API wait ratio
api_seg=""
case "$dur_ms" in ''|*[!0-9]*) dur_ms=0 ;; esac
case "$api_ms" in ''|*[!0-9]*) api_ms=0 ;; esac
if [ "$dur_ms" -gt 0 ] && [ "$api_ms" -gt 0 ]; then
  api_pct=$((api_ms * 100 / dur_ms))
  [ "$api_pct" -gt 100 ] && api_pct=100
  if [ "$api_pct" -ge 1 ]; then
    api_seg="api ${api_pct}%"
  fi
fi

# Token formatter: 1500 -> 1.5k, 1000000 -> 1M
fmt_tok() {
  local n=${1:-0}
  case "$n" in ''|*[!0-9]*) n=0 ;; esac
  if [ "$n" -ge 1000000 ]; then
    awk -v n="$n" 'BEGIN { v = n / 1000000; if (v < 10) { s = sprintf("%.1f", v); sub(/\.0$/, "", s); printf "%sM", s } else { printf "%dM", int(v) } }'
  elif [ "$n" -ge 1000 ]; then
    awk -v n="$n" 'BEGIN { v = n / 1000; if (v < 10) { s = sprintf("%.1f", v); sub(/\.0$/, "", s); printf "%sk", s } else { printf "%dk", int(v) } }'
  else
    printf "%d" "$n"
  fi
}
tok_seg=""
case "$in_tok" in ''|*[!0-9]*) in_tok=0 ;; esac
case "$ctx_size" in ''|*[!0-9]*) ctx_size=0 ;; esac
if [ "$in_tok" -gt 0 ] && [ "$ctx_size" -gt 0 ]; then
  tok_seg=" $(fmt_tok "$in_tok")/$(fmt_tok "$ctx_size")"
fi

# ---- Style: macOS light pastel pills (after coralline), two rows (after claude-hud) ----
printf -v CAP_L '\xee\x82\xb6'   # U+E0B6, drawn by Ghostty itself, no font needed
printf -v CAP_R '\xee\x82\xb4'   # U+E0B4
printf -v SEP '\xee\x82\xb0'     # U+E0B0
printf -v GIT '\xee\x82\xa0'     # U+E0A0
RESET=$'\033[0m'
BOLD=$'\033[1m'

fg() { printf '\033[38;2;%sm' "${1//,/;}"; }
bg() { printf '\033[48;2;%sm' "${1//,/;}"; }

INK="29,29,31"        # dark text on pastel pills
TEXT="60,60,67"       # labels on row-two pills
DIM="134,134,139"     # labels and separators
C_MODEL="228,220,250" # pale purple
C_EFFORT="238,233,252" # paler purple
C_DIR="219,234,254"   # pale blue
C_GIT="220,243,226"   # pale green
C_DIRTY="255,236,214" # pale orange
OK="36,138,61"        # darkened system colors, readable on white
WARN="178,80,0"
HOT="215,0,21"

# Pill row: args are bg/text pairs; segments joined by arrows, rounded caps at both ends
pills() {
  local out="" prev=""
  while [ $# -gt 1 ]; do
    if [ -z "$prev" ]; then out+="${RESET}$(fg "$1")${CAP_L}"; else out+="$(fg "$prev")$(bg "$1")${SEP}"; fi
    out+="$(bg "$1")$(fg "$INK")$2"
    prev=$1
    shift 2
  done
  out+="${RESET}$(fg "$prev")${CAP_R}${RESET}"
  printf '%s' "$out"
}

# Context gauge: 10 cells, color by usage (thresholds as claude-hud)
case "$ctx_pct" in ''|*[!0-9-]* ) ctx_pct=-1 ;; esac
if [ "$ctx_pct" -lt 0 ]; then
  C_CTX=$DIM; filled=0; ctx_pct_disp="—"
else
  if [ "$ctx_pct" -lt 60 ]; then C_CTX=$OK; elif [ "$ctx_pct" -lt 80 ]; then C_CTX=$WARN; else C_CTX=$HOT; fi
  filled=$(( (ctx_pct + 5) / 10 )); [ "$filled" -gt 10 ] && filled=10
  ctx_pct_disp="${ctx_pct}%"
fi
on="" off=""
for ((i = 0; i < 10; i++)); do
  [ "$i" -lt "$filled" ] && on+="━" || off+="━"
done
pct_style=""; [ "$ctx_pct" -ge 80 ] && pct_style=$BOLD

effort_txt=""
case "$effort" in
  -|"") [ "$thinking" = "1" ] && effort_txt=" think " ;;
  *)    effort_txt=" ${effort} " ;;
esac

time=$(date +"%H:%M")

# Prompt cache: show expiry clock time (stays correct between refreshes), color by time left
cache_bg="" cache_seg=""
case "$cache_exp" in ''|*[!0-9]*) cache_exp=0 ;; esac
if [ "$cache_exp" -gt 0 ]; then
  left=$((cache_exp - $(date +%s)))
  if [ "$cache_warm" = "1" ] && [ "$left" -gt 0 ]; then
    [ "$left" -ge 60 ] && c=$INK || c=$WARN
    cache_bg="222,240,247"; cache_seg=" $(fg "$TEXT")cache $(fg "$c")$(date -r "$cache_exp" +%H:%M) "
  else
    cache_bg="253,226,226"; cache_seg=" $(fg "$TEXT")cache $(fg "$HOT")cold "
  fi
fi

# ---- Render ----
l1_args=("$C_MODEL" " ${BOLD}${model}${RESET}$(bg "$C_MODEL") ")
[ -n "$effort_txt" ] && l1_args+=("$C_EFFORT" "$effort_txt")
l1_args+=("$C_DIR" " ${cwd} ")
if [ -n "$git_branch" ]; then
  if [ -n "$git_dirty" ]; then l1_args+=("$C_DIRTY" " ${GIT} ${git_branch} +${git_dirty} ")
  else l1_args+=("$C_GIT" " ${GIT} ${git_branch} "); fi
fi

# Row two: one pastel pill per module like row one; ctx pill tinted by usage
NOBOLD=$'\033[22m'
case "$C_CTX" in
  "$OK")   P_CTX="226,244,231"; T_CTX="190,222,198" ;;
  "$WARN") P_CTX="255,240,214"; T_CTX="236,212,170" ;;
  "$HOT")  P_CTX="253,226,226"; T_CTX="240,190,190" ;;
  *)       P_CTX="236,236,240"; T_CTX="209,209,214" ;;
esac
l2_args=("$P_CTX" " $(fg "$TEXT")ctx $(fg "$C_CTX")${on}$(fg "$T_CTX")${off} ${pct_style}$(fg "$C_CTX")${ctx_pct_disp}${NOBOLD}$(fg "$DIM")${tok_seg} ")
[ -n "$cache_seg" ] && l2_args+=("$cache_bg" "$cache_seg")
# Estimate at Anthropic list price, not what the gateway bills
l2_args+=("255,245,214" " ≈\$${cost} ")
t=" ${dur} "; [ -n "$api_seg" ] && t=" ${dur} $(fg "$DIM")${api_seg} "
l2_args+=("232,236,246" "$t")
t=" ${time} "; [ -n "$ver" ] && [ "$ver" != "-" ] && [ "$ver" != "?" ] && t=" ${time} $(fg "$DIM")v${ver} "
l2_args+=("238,233,252" "$t")

# %s not %b — strings already contain real ESC bytes
printf '%s\n%s' "$(pills "${l1_args[@]}")" "$(pills "${l2_args[@]}")"
