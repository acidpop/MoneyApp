#!/bin/bash
set -euo pipefail
mode=full
if [[ "$GITHUB_EVENT_NAME" == workflow_dispatch && "${IPA_ONLY:-}" == true ]]; then
  mode=ipa
elif [[ "$GITHUB_EVENT_NAME" == push && -n "${BEFORE:-}" ]] && git cat-file -e "$BEFORE^{commit}" 2>/dev/null; then
  paths=$(mktemp)
  trap 'rm -f "$paths"' EXIT
  git diff --no-renames --name-only -z "$BEFORE" "$GITHUB_SHA" > "$paths"
  if [[ -s "$paths" ]]; then
    mode=ipa
    while IFS= read -r -d '' path; do
      if [[ ! "$path" =~ ^App/Resources/[^/]+\.lproj/Localizable\.strings$ || ! -f "$path" ]]; then
        mode=full
        break
      fi
    done < "$paths"
  fi
fi
echo "mode=$mode" | tee -a "$GITHUB_OUTPUT"
