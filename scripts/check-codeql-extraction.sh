#!/usr/bin/env bash
#
# Fails CodeQL's Swift scan when it extracted next to nothing. On macOS 27
# the scan warns that traced analysis isn't supported, yet it extracts the
# package and runs its rules; after a runner image or CodeQL update it
# could extract nothing while its job stays green, scanning nothing. It
# reads the count of extracted AST nodes the CLI writes into the SARIF
# file (the run's metricResults, swift/diagnostics/ast-nodes), which the
# analyze step prints as "Number of extracted AST nodes".
#
# Usage:
#   scripts/check-codeql-extraction.sh <SARIF file> <floor>
#     exits 0 when the scan extracted at least <floor> AST nodes; 1 when
#     fewer, or when there is no count to read; 2 on arguments it can't use
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# == 2)) || usage
[[ "$2" =~ ^[1-9][0-9]*$ ]] || usage
readonly sarif="$1" floor="$2"

if [[ ! -f "${sarif}" ]]; then
  echo "check-codeql-extraction: no SARIF file at ${sarif}" >&2
  exit 1
fi
nodes="$(jq -r '[.runs[].properties.metricResults[]?
  | select(.ruleId == "swift/diagnostics/ast-nodes") | .value] | add // empty' "${sarif}")"
if [[ ! "${nodes}" =~ ^[0-9]+$ ]]; then
  echo "check-codeql-extraction: ${sarif} holds no count of extracted AST nodes, so the scan's extraction can't be checked" >&2
  exit 1
fi
if ((nodes < floor)); then
  echo "check-codeql-extraction: the scan extracted ${nodes} AST nodes, fewer than ${floor}: it scanned next to nothing. Read the analyze step's log for what it couldn't extract." >&2
  exit 1
fi
echo "check-codeql-extraction: the scan extracted ${nodes} AST nodes (at least ${floor})"
