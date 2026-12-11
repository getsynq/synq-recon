#!/usr/bin/env bash
# Formats the result of `synq-recon run-check -o json` as a Markdown pull request comment.
#
# Usage: recon-comment.sh <results.json> <exit-code> [run-url]
#
#   results.json  stdout of `synq-recon run-check ... -o json` (may be empty)
#   exit-code     exit code of that command
#   run-url       optional link to the run in Coalesce Quality
#
# Prints the comment to stdout. Needs bash and jq.
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: $0 <results.json> <exit-code> [run-url]" >&2
  exit 64
fi

results_file=$1
exit_code=$2
run_url=${3:-}

# The first line marks the comment, so a later run can find and update it.
marker='<!-- synq-recon-pr-comment -->'

case "$exit_code" in
  0) headline='✅ **Reconciliation passed**: every reconciliation matched.' ;;
  1) headline='❌ **Reconciliation found differences.**' ;;
  2) headline='⚠️ **Reconciliation could not run** for at least one reconciliation.' ;;
  *) headline="⚠️ **Reconciliation command failed** (exit code ${exit_code}) before it had a result." ;;
esac

# `run-check -o json` prints one document for the row reconciliations
# ({"results": [...], "summary": {...}}) and, if the suite has aggregate
# reconciliations, one more document (an array). `jq -s` reads both.
rows=''
if [[ -s "$results_file" ]] && jq -e -s . "$results_file" >/dev/null 2>&1; then
  rows=$(jq -r -s '
    def cell: tostring | gsub("\\s+"; " ") | gsub("\\|"; "\\|");
    def errcell: tostring | gsub("\\s+"; " ") | (if length > 300 then .[:300] + "…" else . end) | gsub("\\|"; "\\|");
    def status:
      if (.error // "") != "" then "⚠️ error"
      elif .match then "✅ match"
      else "❌ differs" end;
    def recon_label: if (.title // "") != "" and .title != .name then "\(.title | cell) (`\(.name | cell)`)" else "`\(.name | cell)`" end;
    def row_detail:
      if (.error // "") != "" then .error | errcell
      else "\(.source_count) source rows, \(.target_count) target rows" +
        (if .source_count != .target_count
         then " (\(if .target_count > .source_count then "+" else "" end)\(.target_count - .source_count))"
         else "" end)
      end;
    def agg_detail:
      if (.error // "") != "" then .error | errcell
      else "\(.matched_groups) of \(.total_groups) groups match" +
        (if .total_groups > 0 then " (\((.matched_groups * 1000 / .total_groups | floor) / 10)%)" else "" end) +
        (if .missing_source > 0 then ", \(.missing_source) only in target" else "" end) +
        (if .missing_target > 0 then ", \(.missing_target) only in source" else "" end)
      end;
    [ .[] | if type == "object" then (.results // [])[] | {s: status, l: recon_label, d: row_detail}
            elif type == "array" then .[] | {s: status, l: recon_label, d: agg_detail}
            else empty end ]
    | if length == 0 then empty else
        "| Status | Reconciliation | Details |",
        "|---|---|---|",
        (.[] | "| \(.s) | \(.l) | \(.d) |"),
        "",
        "\(map(select(.s == "✅ match")) | length) of \(length) reconciliations match."
      end
  ' "$results_file")
fi

echo "$marker"
echo "### Data reconciliation"
echo
echo "$headline"
echo
if [[ -n "$rows" ]]; then
  echo "$rows"
else
  echo "No results. Read the job log for the error."
fi
if [[ -n "$run_url" ]]; then
  echo
  echo "[View the run in Coalesce Quality](${run_url})"
fi
