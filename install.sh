#!/bin/bash
set -euo pipefail

usage() {
  cat <<'TXT'
Usage: ./install.sh [--cat <folder or zip>] [--theme]

  --cat <path>  Build the pixel cat from the downloaded "Cat 85+ Animations" pack
  --theme       Also switch Claude Code to the matching light theme
TXT
}
die() { echo "error: $*" >&2; exit 1; }

cat_src=""; use_theme=false
while [ $# -gt 0 ]; do
  case "$1" in
    --cat) [ $# -ge 2 ] || die "--cat needs a path"; cat_src="$2"; shift 2 ;;
    --theme) use_theme=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 1 ;;
  esac
done

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dst="$HOME/.claude"
settings="$dst/settings.json"
mod='~/.claude/mods/office-map'
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

[ "$(uname)" = Darwin ] || die "this status line only supports macOS"
command -v jq >/dev/null || die "jq is missing (brew install jq)"
if [ -f "$settings" ]; then
  jq -e 'type == "object"' "$settings" >/dev/null 2>&1 || die "$settings is not a valid JSON object"
fi

if [ -n "$cat_src" ]; then
  command -v magick >/dev/null || die "ImageMagick is missing (brew install imagemagick)"
  command -v python3 >/dev/null || die "python3 is missing (xcode-select --install)"
  if [ -f "$cat_src" ]; then
    unzip -q "$cat_src" -d "$work/pack" || die "cannot unzip $cat_src"
    cat_src="$work/pack"
  fi
  [ -d "$cat_src" ] || die "$cat_src does not exist"
  mkdir "$work/cat"
  cp "$src/statusline/cat/build.py" "$work/cat/"
  for name in Cat_Grey Cat_Ginger Cat_Grey_White; do
    png="$(find "$cat_src" -name "$name.png" -not -path '*/__MACOSX/*' -print -quit)"
    [ -n "$png" ] || die "$name.png not found in the pack"
    cp "$png" "$work/cat/"
  done
  python3 "$work/cat/build.py"
fi

mkdir -p "$dst"
backup="$dst/statusline-backup-$(date +%Y%m%d-%H%M%S)"
mkdir "$backup"
for p in settings.json statusline mods/office-map themes/claude-rose-dawn.json; do
  if [ -e "$dst/$p" ]; then
    mkdir -p "$backup/$(dirname "$p")"
    cp -Rp "$dst/$p" "$backup/$p"
  fi
done

mkdir -p "$dst/statusline/cat" "$dst/mods/office-map" "$dst/themes"
cp "$src/statusline/statusline.sh" "$dst/statusline/"
chmod +x "$dst/statusline/statusline.sh"
cp "$src/statusline/cat/build.py" "$dst/statusline/cat/"
cp -R "$src/mods/office-map/." "$dst/mods/office-map/"
cp "$src/themes/claude-rose-dawn.json" "$dst/themes/"
[ ! -d "$work/cat" ] || cp -R "$work/cat/." "$dst/statusline/cat/"

[ -f "$settings" ] || echo '{}' > "$settings"
jq --arg cmd "$dst/statusline/statusline.sh" --arg mod "$mod" --arg abs "$dst/mods/office-map" --argjson theme "$use_theme" '
  .statusLine = {type: "command", command: $cmd, padding: 0, refreshInterval: 1}
  | if $theme then .theme = "custom:claude-rose-dawn" else . end
  | .env.CLAUDE_CODE_PLUGIN_DIRS = ((.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":")
      | if any(. == $mod or . == $abs) then . else . + [$mod] end | map(select(. != "")) | join(":"))
' "$settings" > "$work/settings.json"
cat "$work/settings.json" > "$settings"

echo "Installed. Backup of the previous files: $backup"
[ -f "$dst/statusline/cat/frames-1.json" ] || echo "No cat yet: see \"The cat\" in README.md."
echo "Restart Claude Code to load it."
