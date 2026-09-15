#!/usr/bin/env bash
#
# Verify that every Perfex API the skills reference actually exists in a
# Perfex CRM core checkout. Run before every tag.
#
#   scripts/verify-against-core.sh /path/to/perfex   [--strict]
#
# What it checks, per skills/*/SKILL.md:
#   • functions and methods: `name(`, `->name(`, `::name(`             → grep "function name("
#   • hook and filter names inside add_action/add_filter/do_action/
#     apply_filters(...) and in tables under a "Hook" heading            → grep "do_action('name'" / "apply_filters('name'"
#   • core tables written as `tblname`                                   → grep "'name'" or db_prefix() . 'name'
#   • tblcustomfields column names                                       → grep "'name'"
#   • config keys written as $config['key']                              → grep in application/config
#   • names the skills say do NOT exist (scripts/verify-denylist.txt)    → must NOT be found
#
# Ships no Perfex code: the install path is yours, nothing is copied.
# Exit 1 if anything referenced is missing (--strict also fails on warnings).
#
# Known-generic names (PHP builtins, CI3 core, TCPDF, our own example code)
# live in scripts/verify-allowlist.txt — one name per line, # comments ok.

set -uo pipefail

CORE="${1:-}"
STRICT="${2:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS="$ROOT/skills"
ALLOW="$ROOT/scripts/verify-allowlist.txt"
DENY="$ROOT/scripts/verify-denylist.txt"

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'

if [[ -z "$CORE" || ! -d "$CORE/application" ]]; then
  echo "usage: $0 /path/to/perfex-root [--strict]" >&2
  echo "  (the directory that contains application/ and modules/)" >&2
  exit 2
fi

APP="$CORE/application"
VERSION="$(grep -Eo "migration_version'\] = [0-9]+" "$APP/config/migration.php" | grep -Eo '[0-9]+' | sed -E 's/(.)(.)(.*)/\1.\2.\3/')"
VERSION="${VERSION:-unknown}"

echo -e "${BLUE}Perfex core:${NC} $CORE (v$VERSION)"
echo -e "${BLUE}Skills:${NC}      $SKILLS"
echo

allowed() { [[ -f "$ALLOW" ]] && grep -qxF "$1" <(sed 's/#.*//; s/[[:space:]]*$//' "$ALLOW") ; }

# grep helper: search PHP under application/ (excluding vendor + third_party)
core_grep() {
  grep -rIl --include='*.php' \
    --exclude-dir=vendor --exclude-dir=third_party --exclude-dir=node_modules \
    -e "$1" "$APP" 2>/dev/null | head -1
}

# a hook counts as fired if 'name' appears on the same line as, or within two lines after, a do_action/apply_filters call
hook_fired() {
  grep -rI --include='*.php' --exclude-dir=vendor --exclude-dir=third_party --exclude-dir=node_modules \
    -A2 -E "(do_action|apply_filters)(_deprecated|_ref_array)?\(" "$APP" 2>/dev/null \
    | grep -E "['\"]$1['\"]" | head -1
}
denied() { [[ -f "$DENY" ]] && grep -qxF "$1" <(sed 's/#.*//; s/[[:space:]]*$//' "$DENY") ; }

errors=0; warnings=0; checked=0

for skill_md in "$SKILLS"/*/SKILL.md; do
  skill="$(basename "$(dirname "$skill_md")")"
  echo -e "${BLUE}→${NC} $skill"
  body="$(awk 'BEGIN{c=0} /^---$/{c++; next} c>=2{print}' "$skill_md")"

  # ---- 1. functions: `name(` or `name()` in backticks, plus bare calls in code fences
  funcs="$( { grep -oE '`[A-Za-z_][A-Za-z0-9_]*\(' <<<"$body" | tr -d '`('; \
              grep -oE '(^|[^>:$A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]{3,}\(' <<<"$body" | grep -oE '[A-Za-z_][A-Za-z0-9_]+' ; \
              grep -oE '(->|::)[A-Za-z_][A-Za-z0-9_]*\(' <<<"$body" | grep -oE '[A-Za-z_][A-Za-z0-9_]+' ; } \
            | sort -u)"
  for f in $funcs; do
    allowed "$f" && continue
    denied "$f" && continue          # negative claims are tested in pass 6
    checked=$((checked+1))
    if [[ -z "$(core_grep "function $f(")" ]]; then
      echo -e "  ${RED}✗${NC} function ${f}() not found in core"
      errors=$((errors+1))
    fi
  done

  # ---- 2. hooks: 'name' inside add_action/add_filter/do_action/apply_filters, or hook tables
  # Tables whose heading mentions "hook" contribute their first backticked cell; other tables don't.
  hook_tables="$(awk 'BEGIN{IGNORECASE=1; on=0} /^#/{on=($0 ~ /hook/)} on && /^\| `[A-Za-z_0-9]+`/{print}' <<<"$body" | grep -oE '^\| `[A-Za-z_0-9]+`' | grep -oE '`[^`]+`')"
  hooks="$( { grep -oE "(add_action|add_filter|do_action|apply_filters)\('[A-Za-z_0-9<>]+'" <<<"$body" | grep -oE "'[^']+'" ; \
              echo "$hook_tables" ; \
              grep -oE '^- `[a-z_0-9]+` — ' <<<"$body" | grep -oE '`[^`]+`' ; } \
            | tr -d "\`'" | grep -v '<' | grep -v '^tbl' | grep -v '^$' | sort -u)"
  for h in $hooks; do
    allowed "$h" && continue
    # a bullet like "- `name` — ..." may describe a function rather than a hook
    [[ -n "$(core_grep "function $h(")" ]] && continue
    checked=$((checked+1))
    if [[ -z "$(hook_fired "$h")" ]]; then
      echo -e "  ${RED}✗${NC} hook '$h' is never fired in core (no do_action/apply_filters)"
      errors=$((errors+1))
    fi
  done

  # ---- 3. tables: `tblxxx` (skip obvious example tables)
  tables="$(grep -oE '`tbl[a-z_]+`' <<<"$body" | tr -d '`' | sed 's/^tbl//' | grep -vE '^(mymodule|my_module|<module>|module)' | sort -u)"
  for t in $tables; do
    allowed "tbl$t" && continue
    checked=$((checked+1))
    if [[ -z "$(core_grep "'$t'")" && -z "$(core_grep "db_prefix() \. '$t")" ]]; then
      echo -e "  ${RED}✗${NC} table tbl$t not referenced anywhere in core"
      errors=$((errors+1))
    fi
  done

  # ---- 4. columns on tblcustomfields (the typo-sensitive ones)
  cols="$(grep -oE "'(disalow_client_to_edit|only_admin|show_on_client_portal|bs_column|show_on_pdf|show_on_table|show_on_picker|has_permission_view|permission_view|display_inline|field_order)'" <<<"$body" | tr -d "'" | sort -u)"
  for c in $cols; do
    checked=$((checked+1))
    if [[ -z "$(core_grep "'$c'")" && -z "$(core_grep "\[$c\]")" ]]; then
      echo -e "  ${RED}✗${NC} column '$c' not found in core"
      errors=$((errors+1))
    fi
  done

  # ---- 5. config keys: $config['key']
  cfg="$(grep -oE "\\\$config\['[a-z_]+'\]" <<<"$body" | grep -oE "'[^']+'" | tr -d "'" | sort -u)"
  for k in $cfg; do
    allowed "$k" && continue
    checked=$((checked+1))
    if ! grep -rqE "\\\$config\['$k'\]" "$APP/config" 2>/dev/null; then
      echo -e "  ${YELLOW}⚠${NC} config key '$k' not in application/config (may be a CI default)"
      warnings=$((warnings+1))
    fi
  done

  echo
done

# ---- 6. names the skills claim do NOT exist — fail if core has them
if [[ -f "$DENY" ]]; then
  echo -e "${BLUE}→${NC} denylist (must NOT exist in core)"
  while read -r d; do
    d="${d%%#*}"; d="${d//[[:space:]]/}"; [[ -z "$d" ]] && continue
    checked=$((checked+1))
    if [[ -n "$(core_grep "function $d(")" || -n "$(hook_fired "$d")" ]]; then
      echo -e "  ${RED}✗${NC} '$d' DOES exist in core — a skill says it doesn't"
      errors=$((errors+1))
    fi
  done < "$DENY"
  echo
fi

echo "───────────────────────────────────"
echo -e "${BLUE}Checked:${NC}  $checked references against Perfex $VERSION"
echo -e "${YELLOW}Warnings:${NC} $warnings"
echo -e "${RED}Errors:${NC}   $errors"

if [[ $errors -gt 0 ]]; then exit 1; fi
if [[ "$STRICT" == "--strict" && $warnings -gt 0 ]]; then exit 1; fi
exit 0
