#!/bin/bash
R=$'\033[0m'; BOLD=$'\033[1m'
# Truecolor so the line matches ~/.claude/themes/claude-rose-dawn.json whatever the terminal's ANSI palette is
TEXT=$'\033[38;2;87;82;121m'; SUBTLE=$'\033[38;2;121;117;147m'; MUTED=$'\033[38;2;152;147;165m'
CLAUDE=$'\033[38;2;193;95;60m'; PINE=$'\033[38;2;40;105;131m'; IRIS=$'\033[38;2;144;122;169m'
GREEN=$'\033[38;2;46;124;76m'; YELLOW=$'\033[38;2;154;106;18m'; RED=$'\033[38;2;168;75;58m'
US=$'\037'; CSI=$'\033['

CACHE_DIR="$HOME/.claude/statusline/.cache"
[ -d "$CACHE_DIR" ] || mkdir -p "$CACHE_DIR" 2>/dev/null

# This runs on every UI update of every session, and each $(...) or pipe forks a
# process. Helpers therefore return through globals (_k, _bar, _pc, ...) so only
# jq, stty and (on cache miss) git are ever spawned.

fmt_k() {
  local n="${1:-0}"
  if [ "$n" -ge 10000 ] 2>/dev/null; then
    _k="$(( n / 1000 ))k"
  elif [ "$n" -ge 1000 ] 2>/dev/null; then
    _k="$(( n / 1000 )).$(( (n % 1000) / 100 ))k"
  else
    printf -v _k "%d" "${n:-0}" 2>/dev/null
  fi
}

make_bar() {
  local pct="${1:-0}" width="${2:-12}" filled empty pad
  [ "$pct" -gt 100 ] 2>/dev/null && pct=100
  filled=$(( pct * width / 100 ))
  [ $filled -lt 0 ] && filled=0
  [ $filled -gt "$width" ] && filled=$width
  empty=$(( width - filled ))
  printf -v _bar '%*s' "$filled" ''; _bar="${_bar// /█}"
  printf -v pad '%*s' "$empty" ''; _bar="${_bar}${pad// /░}"
}

# Marks where usage would sit if the quota were spent evenly across the window:
# a fill reaching past the marker means the quota runs out before it resets.
pace_mark() {
  local rem pos w=${#_bar}
  case "$1" in ''|*[!0-9]*) return ;; esac
  rem=$(( $1 - NOW ))
  if [ "$rem" -le 0 ] || [ "$rem" -gt "$2" ]; then return; fi
  pos=$(( ($2 - rem) * w / $2 ))
  [ "$pos" -ge "$w" ] && pos=$(( w - 1 ))
  _bar="${_bar:0:pos}${TEXT}┃${3}${_bar:pos+1}"
}

fmt_reset() {
  _reset=""
  local epoch="${1:-0}"
  case "$epoch" in ''|*[!0-9]*) return ;; esac
  [ "$epoch" -le 0 ] && return
  if [ "$epoch" -le "$NOW" ]; then _reset="now"; else _reset="$2"; fi
}

pct_color() {
  if   [ "${1:-0}" -ge 80 ] 2>/dev/null; then _pc="$RED"
  elif [ "${1:-0}" -ge 50 ] 2>/dev/null; then _pc="$YELLOW"
  else _pc="$GREEN"
  fi
}

# ⚡ is the only double-width glyph the lines use; everything else is one column.
vis_width() {
  local s=$1 o="" t
  while [[ $s == *"$CSI"* ]]; do
    o=$o${s%%"$CSI"*}
    s=${s#*"$CSI"}; s=${s#*m}
  done
  s=$o$s
  t=${s//⚡/}
  _w=$(( ${#s} * 2 - ${#t} ))
}

# Glyphs are 3x5 pixel masks, one digit per pixel row (bits 4|2|1 = left|mid|right).
# Two pixel rows share a text row through half blocks, so 5 rows fit in 3 lines.
GLYPHS=(75557 62227 71747 71717 55711 74717 74757 71111 75757 75717)
glyph_row() {
  local t="${1:$(( $2 * 2 )):1}" b="${1:$(( $2 * 2 + 1 )):1}" bit
  b="${b:-0}"
  _g=""
  for bit in ${3:-4 2 1}; do
    case $(( (t & bit ? 1 : 0) + (b & bit ? 2 : 0) )) in
      3) _g="${_g}█" ;; 1) _g="${_g}▀" ;; 2) _g="${_g}▄" ;; *) _g="${_g} " ;;
    esac
  done
}

cache_get() {
  local ts
  _cv=""
  [ -f "$1" ] || return 1
  IFS="$US" read -r ts _cv < "$1" || [ -n "$ts" ] || return 1
  case "$ts" in ''|*[!0-9]*) return 1 ;; esac
  [ $(( NOW - ts )) -le "$2" ]
}

git_info() {
  local dir="$1" file st line head="" oid="" ab="" dirty="" ahead behind old_oid=""
  _git=""; _commit_at=0
  [ -z "$dir" ] && return
  file="$CACHE_DIR/git3-${dir//[^A-Za-z0-9._-]/_}"
  cache_get "$file" 5; st=$?
  IFS="$US" read -r _commit_at old_oid _git <<< "$_cv"
  [ "$st" = 0 ] && return
  _git=""
  st=$(git -C "$dir" --no-optional-locks status --porcelain=v2 --branch -uno 2>/dev/null)
  if [ -n "$st" ]; then
    while IFS= read -r line; do
      case "$line" in
        '# branch.head '*) head="${line:14}" ;;
        '# branch.oid '*)  oid="${line:13}" ;;
        '# branch.ab '*)   ab="${line:12}" ;;
        '#'*) ;;
        *) dirty="*"; break ;;
      esac
    done <<< "$st"
    if [ "$head" = "(detached)" ]; then _git="${oid:0:7}"; else _git="$head"; fi
    [ -n "$_git" ] && _git="${_git}${dirty}"
    if [ -n "$ab" ]; then
      ahead="${ab%% *}"; ahead="${ahead#+}"; behind="${ab##*-}"
      [ "$ahead" -gt 0 ] 2>/dev/null && _git="${_git} ↑${ahead}"
      [ "$behind" -gt 0 ] 2>/dev/null && _git="${_git} ↓${behind}"
    fi
  fi
  if [ -n "$oid" ] && [ "$oid" != "$old_oid" ]; then
    _commit_at=$(git -C "$dir" log -1 --format=%ct 2>/dev/null)
  fi
  printf '%s\037%s\037%s\037%s\n' "$NOW" "${_commit_at:=0}" "${oid:--}" "$_git" > "$file" 2>/dev/null
}

account_info() {
  local file="$CACHE_DIR/account2" ttl=3600
  # Pick up an account switch within a minute without re-parsing the large
  # ~/.claude.json on every render.
  [ "$HOME/.claude.json" -nt "$file" ] && ttl=60
  if cache_get "$file" "$ttl"; then _acct="$_cv"; return; fi
  _acct=$(jq -r '[.oauthAccount.displayName // "", .oauthAccount.emailAddress // ""] | join("\u001f")' \
    "$HOME/.claude.json" 2>/dev/null)
  printf '%s\037%s\n' "$NOW" "$_acct" > "$file" 2>/dev/null
}

# Clock formatting happens in jq because macOS /bin/bash 3.2 lacks printf %(...)T.
jqout=$(jq -r '
  def clock: if (type == "number") and . > 0 then (floor
    | if strflocaltime("%Y%m%d") == (now | strflocaltime("%Y%m%d"))
      then strflocaltime("%H:%M") else strflocaltime("%a %H:%M") end) else "" end;
  (.context_window.used_percentage // 0 | floor),
  (.context_window.context_window_size // 0),
  (if (.context_window.used_percentage != null) and (.context_window.context_window_size != null)
   then (.context_window.used_percentage * .context_window.context_window_size / 100 | floor)
   else 0 end),
  (.model.id // ""),
  (.model.display_name // ""),
  (.effort.level // ""),
  (.rate_limits.five_hour.used_percentage // 0 | floor),
  (.rate_limits.seven_day.used_percentage // 0 | floor),
  (.rate_limits.five_hour.resets_at // 0),
  (.rate_limits.seven_day.resets_at // 0),
  (.rate_limits.five_hour.resets_at | clock),
  (.rate_limits.seven_day.resets_at | clock),
  (.workspace.current_dir // .cwd // ""),
  (.cost.total_lines_added // 0),
  (.cost.total_lines_removed // 0),
  (.cost.total_cost_usd // 0),
  (.cost.total_duration_ms // 0 | floor),
  (.session_id // ""),
  (now | floor),
  (now | strflocaltime("%H%M")),
  (now | strflocaltime("%Y/%m/%d")),
  (.session_name // "" | gsub("[[:cntrl:]]"; " ") | if length > 32 then .[:31] + "…" else . end),
  (.prompt_cache.caching_observed // false),
  (.prompt_cache.warm // false),
  (.prompt_cache.expires_at // 0 | floor),
  (.prompt_cache.ttl // "" | if test("^[0-9]+h$") then (.[:-1] | tonumber * 3600)
    elif test("^[0-9]+m$") then (.[:-1] | tonumber * 60) else 0 end),
  (.prompt_cache.recache_tokens_if_cold // 0 | floor),
  (.session_id // "" | explode | add // 0 | . % 3)
' 2>/dev/null)

{
  read -r ctx_pct
  read -r ctx_max
  read -r ctx_used
  read -r model_id
  read -r model
  read -r effort_raw
  read -r pct_5h
  read -r pct_7d
  read -r reset_5h
  read -r reset_7d
  read -r clock_5h
  read -r clock_7d
  read -r cur_dir
  read -r lines_add
  read -r lines_rm
  read -r cost_usd
  read -r dur_ms
  read -r session_id
  read -r NOW
  read -r hm
  read -r ymd
  read -r sess_name
  read -r pc_seen
  read -r pc_warm
  read -r pc_exp
  read -r pc_ttl
  read -r pc_cold_tok
  read -r cat_pick
} <<< "$jqout"
case "$NOW" in ''|*[!0-9]*) NOW=$(date +%s) ;; esac

cols="${COLUMNS:-}"
if [ -z "$cols" ]; then
  cols=$(stty size 2>/dev/null </dev/tty)
  cols="${cols##* }"
fi
cols="${cols:-120}"
if [ "$cols" -lt 100 ] 2>/dev/null; then COMPACT=1; else COMPACT=0; fi

if [ "$COMPACT" = 1 ]; then
  L_CTX="Ctx "; L_CACHE=""; L_LIM=""
else
  L_CTX="Context "; L_CACHE="Cache "; L_LIM="Limits "
fi

ms="${model:-${model_id#claude-}}"

case "$effort_raw" in
  low)               EC="$GREEN";  el="low"   ;;
  medium|mid)        EC="$YELLOW"; el="med"   ;;
  high)              EC="$YELLOW"; el="high"  ;;
  xhigh|highest|max) EC="$RED";    el="xhigh" ;;
  "")                EC="";        el=""      ;;
  *)                 EC="$SUBTLE"; el="$effort_raw" ;;
esac

SEP="${MUTED} │ ${R}"
pct_color "$ctx_pct"; C_CTX="$_pc"

account_info
user="${_acct%%$US*}"
email=""
[[ "$_acct" == *$US* ]] && email="${_acct#*$US}"

short_dir=""
if [ -n "$cur_dir" ]; then
  short_dir="${cur_dir/#$HOME/~}"
  case "$short_dir" in
    */*/*/*) short_dir="…/${short_dir#"${short_dir%/*/*}"/}" ;;
  esac
fi
git_info "$cur_dir"; branch="$_git"

line0=""
if [ -n "$user" ]; then
  line0="${BOLD}${IRIS}● ${user}${R}"
  [ "$COMPACT" = 0 ] && [ -n "$email" ] && line0="${line0} ${SUBTLE}(${email})${R}"
fi
if [ -n "$sess_name" ]; then
  [ "$COMPACT" = 1 ] && [ ${#sess_name} -gt 20 ] && sess_name="${sess_name:0:19}…"
  [ -n "$line0" ] && line0="${line0}${SEP}"
  line0="${line0}${SUBTLE}✎ ${BOLD}${TEXT}${sess_name}${R}"
fi
if [ -n "$short_dir" ]; then
  [ -n "$line0" ] && line0="${line0}${SEP}"
  dir_last="${short_dir##*/}"
  dir_parent=""
  [ "$dir_last" != "$short_dir" ] && dir_parent="${short_dir%"$dir_last"}"
  [ -z "$dir_last" ] && { dir_last="$short_dir"; dir_parent=""; }
  line0="${line0}${PINE}${dir_parent}${BOLD}${TEXT}${dir_last}${R}"
fi
git_line=""
if [ -n "$branch" ]; then
  case "$branch" in
    *\**) BC="$YELLOW" ;;
    *)     BC="$GREEN" ;;
  esac
  git_line="${BC}⎇ ${branch}${R}"
fi
if [ "${lines_add:-0}" -gt 0 ] 2>/dev/null || [ "${lines_rm:-0}" -gt 0 ] 2>/dev/null; then
  [ -n "$git_line" ] && git_line="${git_line}${SEP}"
  git_line="${git_line}${GREEN}+${lines_add}${R} ${RED}-${lines_rm}${R}"
fi

line=""
if [ -n "$ms" ]; then
  line="${BOLD}${CLAUDE}◈ ${ms}${R}"
  [ -n "$el" ] && line="${line}${SEP}${BOLD}${EC}◆ ${el}${R}"
  line="${line}${SEP}"
fi
make_bar "$ctx_pct"
line="${line}${BOLD}${TEXT}${L_CTX}${C_CTX}${ctx_pct}%${R} ${C_CTX}${_bar}${R}"
if [ "${ctx_max:-0}" -gt 0 ] 2>/dev/null; then
  fmt_k "$ctx_used"; k_used="$_k"
  fmt_k "$ctx_max"
  line="${line} ${PINE}${k_used}╱${_k}${R}"
fi
if [ "$ctx_pct" -ge 50 ] 2>/dev/null; then
  warn="compact soon"
  [ "$COMPACT" = 1 ] && warn="compact"
  line="${line} ${BOLD}${RED}⚠ ${warn}${R}"
fi
cache_seg=""
cat_state=sit
[ $(( NOW / 8 % 5 )) -eq 4 ] && cat_state=tail
if [ "$pc_seen" = true ]; then
  pc_left=$(( ${pc_exp:-0} - NOW ))
  if [ "$pc_warm" = true ] && [ "${pc_exp:-0}" -gt 0 ] && [ "$pc_left" -gt 0 ]; then
    CC="$GREEN"
    [ "${pc_ttl:-0}" -gt 0 ] && [ $(( pc_left * 6 )) -lt "$pc_ttl" ] && CC="$YELLOW"
    if [ "$pc_left" -ge 60 ]; then pc_fmt="$(( pc_left / 60 ))m"; else pc_fmt="<1m"; fi
    cache_seg="${CC}◷ ${pc_fmt}${R}"
  elif { [ "$pc_warm" != true ] || [ "${pc_exp:-0}" -gt 0 ]; } && [ "${pc_cold_tok:-0}" -gt 0 ] 2>/dev/null; then
    fmt_k "$pc_cold_tok"
    cache_seg="${BOLD}${RED}◷ cold · ${_k}${R}"
    cat_state=sleep
  fi
fi
[ -n "$cache_seg" ] && line="${line}${SEP}${BOLD}${TEXT}${L_CACHE}${R}${cache_seg}"

pct_color "$pct_5h"; C5="$_pc"; fmt_reset "$reset_5h" "$clock_5h"; r5="$_reset"
pct_color "$pct_7d"; C7="$_pc"; fmt_reset "$reset_7d" "$clock_7d"; r7="$_reset"
RC5="$YELLOW"; [ "$pct_5h" -ge 80 ] 2>/dev/null && RC5="${BOLD}${RED}"
RC7="$YELLOW"; [ "$pct_7d" -ge 80 ] 2>/dev/null && RC7="${BOLD}${RED}"
make_bar "$pct_5h" 10; pace_mark "$reset_5h" 18000 "$C5"
line3="${BOLD}${TEXT}${L_LIM}${R}${PINE}5h ${C5}${pct_5h}%${R} ${C5}${_bar}${R}"
[ -n "$r5" ] && line3="${line3} ${RC5}↺${r5}${R}"
make_bar "$pct_7d" 10; pace_mark "$reset_7d" 604800 "$C7"
line3="${line3}${SEP}${PINE}7d ${C7}${pct_7d}%${R} ${C7}${_bar}${R}"
[ -n "$r7" ] && line3="${line3} ${RC7}↺${r7}${R}"

dur_min=$(( ${dur_ms:-0} / 60000 ))
if [ "$dur_min" -ge 60 ]; then printf -v dur_fmt '%dh%02dm' $(( dur_min / 60 )) $(( dur_min % 60 )); else dur_fmt="${dur_min}m"; fi
printf -v cost_fmt '$%.2f' "${cost_usd:-0}" 2>/dev/null
line3="${line3}${SEP}${SUBTLE}${cost_fmt} · ${dur_fmt}${R}"

for p in "$ctx_pct" "$pct_5h" "$pct_7d"; do
  [ "$p" -ge 80 ] 2>/dev/null && cat_state=scared
done
for p in "$pct_5h" "$pct_7d"; do
  [ "$p" -ge 100 ] 2>/dev/null && cat_state=dead
done

office_line=""
office_file="$HOME/.claude/mods/office-map/state/${session_id}.tsv"
if [ -n "$session_id" ] && [ -f "$office_file" ]; then
  mt=$(stat -f %m "$office_file" 2>/dev/null)
  case "$mt" in ''|*[!0-9]*) mt=0 ;; esac
  if [ $(( NOW - mt )) -le 10 ]; then
    spin=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
    tick=$NOW
    office_line="${SUBTLE}✻ Office${R}"
    while IFS=$'\t' read -r role status label; do
      [ -z "$role" ] && continue
      case "$role $status" in
        'main running') cat_state=walk ;;
        'main completed') cat_state=eat ;;
      esac
      case "$role" in
        main) oc='217;119;87' ;; Explore) oc='40;105;131' ;; Plan) oc='144;122;169' ;;
        general-purpose) oc='46;124;76' ;; teammate) oc='154;106;18' ;; *) oc='121;117;147' ;;
      esac
      case "$status" in
        running)
          icon="${spin[$(( tick % 10 ))]}"
          if [ $(( tick % 2 )) -eq 0 ]; then av='▐▛█▜▌'; else av='▐▜█▛▌'; fi
          dim='' ;;
        completed) icon='✓'; av='▐▛█▜▌'; dim=$'\033[2m' ;;
        failed|killed) icon='✗'; av='▐▛█▜▌'; dim=$'\033[2m' ;;
        waiting) icon='…'; av='▐▛█▜▌'; dim=$'\033[2m' ;;
        *) icon='·'; av='▐▛█▜▌'; dim=$'\033[2m' ;;
      esac
      office_line="${office_line}  ${dim}"$'\033'"[38;2;${oc}m${av} ${label} ${icon}${R}"
    done < "$office_file"
  fi
fi

last_line="$git_line"
[ -n "$last_line" ] && [ -n "$office_line" ] && last_line="${last_line}${SEP}"
last_line="${last_line}${office_line}"

commit_age=$(( NOW - _commit_at ))
[ "$commit_age" -ge 0 ] && [ "$commit_age" -lt 16 ] && cat_state=dance

left=()
[ -n "$line0" ] && left+=("$line0")
left+=("$line" "$line3")

# The fullscreen footer gives its right edge to indicators (ide, rc, session mode) that
# the script cannot see, and truncates the status line to what is left. Raise
# CLK_MARGIN if the last digit gets clipped.
CLK_W=17; GAP=3; CLK_MARGIN=8
col_r=$(( cols - CLK_MARGIN - CLK_W ))
show_clock=0
case "$hm" in [0-2][0-9][0-5][0-9]) show_clock=1 ;; esac
if [ "$show_clock" = 1 ]; then
  for l in "${left[@]}"; do
    vis_width "$l"
    if [ $(( _w + GAP )) -gt "$col_r" ]; then show_clock=0; break; fi
  done
fi

if [ "$show_clock" = 0 ]; then
  for l in "${left[@]}"; do printf "%s\n" "$l"; done
  vis_width "$last_line"
  if [ "$_w" -le $(( cols - CLK_MARGIN )) ]; then
    [ -n "$last_line" ] && printf "%s\n" "$last_line"
  else
    for l in "$git_line" "$office_line"; do [ -n "$l" ] && printf "%s\n" "$l"; done
  fi
else
  right=()
  for r in 0 1 2; do
    glyph_row "${GLYPHS[${hm:0:1}]}" $r; row="${CLAUDE}${_g} "
    glyph_row "${GLYPHS[${hm:1:1}]}" $r; row="${row}${_g} "
    glyph_row 01010 $r 1;                row="${row}${_g}${R} ${SUBTLE}"
    glyph_row "${GLYPHS[${hm:2:1}]}" $r; row="${row}${_g} "
    glyph_row "${GLYPHS[${hm:3:1}]}" $r; right+=("${row}${_g}${R}")
  done
  right+=("   ${SUBTLE}${ymd}${R}")

  # Anchored to the clock rather than centred in the gap, so the cat stays put
  # when the left column changes width.
  CAT_W=14; CAT=(); left_max=$col_r
  cat_col=$(( col_r - GAP - CAT_W ))
  cat_dir="$HOME/.claude/statusline/cat"
  cat_colors=(grey ginger grey_white)
  cat_color="${cat_colors[${cat_pick:-0}]:-grey}"
  cat_file="$cat_dir/$cat_color/${cat_state}.sh"
  [ -r "$cat_file" ] && . "$cat_file"
  for l in "${left[@]}"; do
    vis_width "$l"
    if [ $(( _w + GAP )) -gt "$cat_col" ]; then CAT=(); break; fi
  done
  cat_n=$(( ${#CAT[@]} / 4 ))
  if [ "$cat_n" -gt 0 ]; then
    left_max=$cat_col
    cat_at=$(( NOW % cat_n * 4 ))
    printf -v cat_gap '%*s' "$GAP" ''
    # Both marks draw nothing. They let the office-map mod find the cat and swap its
    # frames several times a second; refreshInterval cannot go below one second.
    for i in 0 1 2 3; do right[$i]="${CSI}${CAT_ID};${CAT_COLOR};0m${CAT[$(( cat_at + i ))]}${CSI}0;0m${cat_gap}${right[$i]}"; done
  fi

  overflow=""
  vis_width "$last_line"
  if [ $(( _w + GAP )) -gt "$left_max" ]; then
    overflow="$last_line"; last_line=""
    vis_width "$git_line"
    if [ "$_w" -gt 0 ] && [ $(( _w + GAP )) -le "$left_max" ]; then last_line="$git_line"; overflow="$office_line"; fi
  fi
  left+=("$last_line")
  for i in 0 1 2 3; do
    vis_width "${left[$i]}"
    printf -v pad '%*s' $(( left_max - _w )) ''
    # Claude Code trims leading spaces; the reset in front keeps the padding.
    printf "%s%s%s%s\n" "$R" "${left[$i]}" "$pad" "${right[$i]}"
  done
  if [ -n "$overflow" ]; then printf "%s\n" "$overflow"; fi
fi
exit 0
