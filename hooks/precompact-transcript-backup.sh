#!/usr/bin/env bash
# PreCompact hook: copy transcript_path to persistent backup storage.
# fail-open: do not block compaction even when backup fails.

set -euo pipefail
trap 'exit 0' ERR

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../scripts/runtime-paths.sh
source "$SCRIPT_DIR/../scripts/runtime-paths.sh"

INPUT=$(cat)
SESSION_ID=$(compact_plus_artifact_key "$INPUT")
TRANSCRIPT_PATH=$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)

[[ -n "$SESSION_ID" ]] || exit 0

BACKUP_DIR="$COMPACT_PLUS_BACKUP_DIR"
BACKUP_NAME='^[0-9]{10}-[A-Za-z0-9_-]+\.jsonl$'

RETENTION_DAYS="${COMPACT_PLUS_BACKUP_RETENTION_DAYS:-30}"
[[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] || RETENTION_DAYS=30
RETENTION_MINUTES=$((10#$RETENTION_DAYS * 1440))
if (( RETENTION_MINUTES > 0 )) && [[ -d "$BACKUP_DIR" ]]; then
  NEWEST=$(find "$BACKUP_DIR" -maxdepth 1 -type f -name "*-${SESSION_ID}.jsonl" -print 2>/dev/null \
    | sort -r | head -n 1 || true)
  find "$BACKUP_DIR" -maxdepth 1 -type f -name '*.jsonl' -mmin "+$RETENTION_MINUTES" -print 2>/dev/null \
    | while IFS= read -r old; do
        if [[ "$old" != "$NEWEST" && "${old##*/}" =~ $BACKUP_NAME ]]; then
          rm -f "$old" 2>/dev/null || true
        fi
      done || true
fi

[[ -n "$TRANSCRIPT_PATH" ]] || exit 0
[[ -f "$TRANSCRIPT_PATH" ]] || exit 0

mkdir -p "$BACKUP_DIR" 2>/dev/null || true

EPOCH=$(date +%s)
DEST="$BACKUP_DIR/${EPOCH}-${SESSION_ID}.jsonl"
cp "$TRANSCRIPT_PATH" "$DEST" 2>/dev/null || exit 0

# mapfile is a bash 4+ builtin and stock macOS /bin/bash is 3.2, so use a
# POSIX while-read loop to prune old backups instead.
find "$BACKUP_DIR" -maxdepth 1 -type f -name "*-${SESSION_ID}.jsonl" -print 2>/dev/null \
  | sort -r \
  | tail -n +21 \
  | while IFS= read -r old; do
      rm -f "$old" 2>/dev/null || true
    done

exit 0
