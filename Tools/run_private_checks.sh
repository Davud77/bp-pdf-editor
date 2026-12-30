#!/bin/bash
set -euo pipefail
umask 077
ulimit -c 0
cd "$(dirname "$0")/.."
folder="Тестовая папка"
[[ -d "$folder" && ! -L "$folder" ]] || exit 2
work=$1
profile='(version 1)(allow default)(deny network* (with no-log))'
sandbox-exec -p "$profile" /usr/bin/true
unset BOTPLUS_TOC_PREVIEW_PATH BOTPLUS_SKIP_OFFSCREEN BOTPLUS_BENCH_PDF BOTPLUS_BENCH_REPORT BOTPLUS_GUI_FIXTURE BOTPLUS_CHECK_WORKSPACE_ONLY
find "$folder" -type f -iname '*.pdf' -print0 > "$work/list"
report=$(mktemp /private/tmp/BotPlus-results.XXXXXX)
index=$(mktemp /private/tmp/BotPlus-files.XXXXXX)
echo "Локальный отчёт $report"
echo "Список файлов $index"
exec > "$report" 2>&1
failed=0
if sandbox-exec -p "$profile" "$work/NativeChecks" "$work" > "$work/native.log" 2>&1; then
  echo "PASS native"
else
  echo "FAIL native"
  failed=1
fi
grep -E "^(Editor matrix:|FAIL |PASS:)" "$work/native.log" || true
total=0
while IFS= read -r -d '' file; do
  total=$((total+1))
  LC_ALL=en_US.UTF-8 printf '%d %q\n' "$total" "$file" >> "$index"
  dir=$(mktemp -d "$work/pdf.XXXXXX")
  if [[ ! -L "$file" ]] && cp -X "$file" "$dir/input.pdf" 2>/dev/null &&
     sandbox-exec -p "$profile" "$work/NativeChecks" "$dir" --private-copy >/dev/null 2>&1; then
    printf 'PASS %d\n' "$total"
  else
    printf 'FAIL %s %d\n' "$(cat "$dir/stage" 2>/dev/null || echo initialize)" "$total"
    failed=1
  fi
  rm -rf -- "$dir"
done < "$work/list"
echo "PDF: $total"
[[ $total -gt 0 && $failed == 0 ]]
