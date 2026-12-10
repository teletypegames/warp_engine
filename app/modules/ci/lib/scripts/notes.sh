# shellcheck shell=sh
# Defines release_notes, which puts the release notes of VERSION into
# <name>-<version>.metadata.json as its "notes" when the file has none: from
# RELEASE_NOTES.md, the section whose heading is the version ("## 1.2.0",
# "## v1.2.0 - 2026-12-10") when the file is a changelog of versions, the
# whole file otherwise. Without jq or RELEASE_NOTES.md it changes nothing.
# Set before it is called: NAME, VERSION.
release_notes() {
  file="$NAME-$VERSION.metadata.json"
  [ -f RELEASE_NOTES.md ] && [ -f "$file" ] && command -v jq >/dev/null 2>&1 || return 0
  [ "$(jq -r '.notes // "" | length' "$file")" = "0" ] || return 0
  if grep -Eq '^#+[[:space:]]+v?[0-9]+\.[0-9]+' RELEASE_NOTES.md; then
    notes=$(awk -v v="$VERSION" '
      /^#+[[:space:]]/ {
        level = match($0, /[^#]/) - 1
        if (inside && level <= depth) exit
        h = $0; sub(/^#+[[:space:]]+v?/, "", h); split(h, word, /[[:space:]]/)
        if (!inside && word[1] == v) { inside = 1; depth = level; next }
      }
      inside { print }
    ' RELEASE_NOTES.md)
  else
    notes=$(cat RELEASE_NOTES.md)
  fi
  notes=$(printf '%s\n' "$notes" | sed -e '/./,$!d' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')
  [ -n "$notes" ] || return 0
  jq --arg notes "$notes" '.notes = $notes' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
  echo "==> Release notes of $VERSION added to $file"
}
