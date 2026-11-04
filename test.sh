#!/bin/bash
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
statusline="${script_dir}/statusline.sh"

bash -n "$statusline"

plain_normal=$("$statusline" < "${script_dir}/samples/normal.json" | perl -pe 's/\e\[[0-9;]*m//g')
plain_high=$("$statusline" < "${script_dir}/samples/high-context.json" | perl -pe 's/\e\[[0-9;]*m//g')

case "$plain_normal" in
  *"1.5k/1M"*) ;;
  *) printf 'FAIL: expected normal sample to contain 1.5k/1M\n' >&2; exit 1 ;;
esac

case "$plain_normal" in
  *"10s api 50%"*) ;;
  *) printf 'FAIL: expected normal sample to contain api wait ratio\n' >&2; exit 1 ;;
esac

case "$plain_high" in
  *"My Project"*) ;;
  *) printf 'FAIL: expected high-context sample to preserve directory names with spaces\n' >&2; exit 1 ;;
esac

case "$plain_high" in
  *"91% 950k/1M"*) ;;
  *) printf 'FAIL: expected high-context sample to show 91%% 950k/1M\n' >&2; exit 1 ;;
esac

# 80%+ context renders the percentage bold
"$statusline" < "${script_dir}/samples/high-context.json" | perl -0777 -ne 'exit(/\e\[1m(\e\[[0-9;]*m)*91%/ ? 0 : 1)' || {
  printf 'FAIL: expected high-context percentage to be bold\n' >&2; exit 1; }

plain_cold=$(printf '{"prompt_cache":{"warm":false,"expires_at":1}}' | "$statusline" | perl -pe 's/\e\[[0-9;]*m//g')
case "$plain_cold" in
  *"cache cold"*) ;;
  *) printf 'FAIL: expected expired prompt cache to show cache cold\n' >&2; exit 1 ;;
esac

printf 'OK\n'
