#!/usr/bin/env bash
# Copyright (c) 2026 Peaceful Studio OÜ
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail

archive="${1:?usage: extract-zip.sh <archive.zip> <destination-dir>}"
destination="${2:?usage: extract-zip.sh <archive.zip> <destination-dir>}"

if [ "${RUNNER_OS:-}" = "Windows" ]; then
  # Git for Windows 2.56.1.windows.2 dropped unzip from Git Bash: actions/runner-images#15504
  ARCHIVE_WINDOWS_PATH="$(cygpath -w "$archive")"
  DESTINATION_WINDOWS_PATH="$(cygpath -w "$destination")"
  export ARCHIVE_WINDOWS_PATH DESTINATION_WINDOWS_PATH
  pwsh -NoProfile -NonInteractive -Command \
    "\$ErrorActionPreference = 'Stop'; Expand-Archive -LiteralPath \$env:ARCHIVE_WINDOWS_PATH -DestinationPath \$env:DESTINATION_WINDOWS_PATH -Force"
else
  unzip -q "$archive" -d "$destination"
fi
