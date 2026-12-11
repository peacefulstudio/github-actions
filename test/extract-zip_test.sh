#!/usr/bin/env bash
# Copyright (c) 2026 Peaceful Studio OÜ
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../scripts/extract-zip.sh"
bash_bin="$(command -v bash)"

fail=0
check() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "ok   - $name"
  else
    echo "FAIL - $name: expected [$expected] got [$actual]"
    fail=1
  fi
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

make_launcher_zip() {
  local source_dir="$1" archive="$2"
  mkdir -p "$source_dir/sbt/bin"
  printf 'launcher\n' > "$source_dir/sbt/bin/sbt"
  chmod +x "$source_dir/sbt/bin/sbt"
  if [ "${RUNNER_OS:-}" = "Windows" ]; then
    ARCHIVE_PATH="$(cygpath -w "$archive")" SOURCE_PATH="$(cygpath -w "$source_dir/sbt")" \
      pwsh -NoProfile -NonInteractive -Command \
      "\$ErrorActionPreference = 'Stop'; Compress-Archive -LiteralPath \$env:SOURCE_PATH -DestinationPath \$env:ARCHIVE_PATH"
  else
    (cd "$source_dir" && python3 -c 'import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.write("sbt/bin/sbt")' "$archive")
  fi
}

archive="$work/sbt.zip"
make_launcher_zip "$work/source" "$archive"

stub_bin="$work/stub-bin"
mkdir -p "$stub_bin"
cat > "$stub_bin/cygpath" <<STUB
#!$bash_bin
echo "C:\\converted\$2"
STUB
cat > "$stub_bin/pwsh" <<STUB
#!$bash_bin
{
  echo "archive=\$ARCHIVE_WINDOWS_PATH"
  echo "destination=\$DESTINATION_WINDOWS_PATH"
  echo "command=\$*"
} > "\$CALL_LOG"
STUB
chmod +x "$stub_bin/cygpath" "$stub_bin/pwsh"
export CALL_LOG="$work/calls.log"

if [ "${RUNNER_OS:-}" = "Windows" ]; then
  mkdir -p "$work/real-windows"
  RUNNER_OS=Windows "$bash_bin" "$script" "$archive" "$work/real-windows"
  check "real Windows: extracts the launcher layout" "launcher" "$(cat "$work/real-windows/sbt/bin/sbt")"
else
  mkdir -p "$work/linux"
  RUNNER_OS=Linux "$bash_bin" "$script" "$archive" "$work/linux"
  check "non-Windows: extracts the launcher layout" "launcher" "$(cat "$work/linux/sbt/bin/sbt")"
  check "non-Windows: keeps the executable bit" "yes" "$([ -x "$work/linux/sbt/bin/sbt" ] && echo yes || echo no)"

  : > "$CALL_LOG"
  set +e
  PATH="$stub_bin" RUNNER_OS=Windows "$bash_bin" "$script" "$archive" "$work/unused" >/dev/null 2>&1
  rc=$?
  set -e
  check "Windows without unzip on PATH: exit 0" 0 "$rc"
  check "Windows: passes Windows paths to Expand-Archive through the environment" \
    "archive=C:\\converted$archive
destination=C:\\converted$work/unused" \
    "$(grep -E '^(archive|destination)=' "$CALL_LOG")"
  check "Windows: asks pwsh to expand the archive and stop on error" "yes" \
    "$(grep -q 'ErrorActionPreference = .Stop.; Expand-Archive' "$CALL_LOG" && echo yes || echo no)"
fi

exit $fail
