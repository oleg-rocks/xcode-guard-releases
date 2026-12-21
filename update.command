#!/bin/bash
#
# update.command — загружает свежий install.command из публичного репозитория
# и запускает его. Скрипт установки сам возьмёт последнюю сборку.

set -euo pipefail

REPO="oleg-rocks/xcode-guard-releases"
TMP="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/xcode-guard-update.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

/usr/bin/curl -fsSL --retry 3 --retry-delay 1 \
  "https://raw.githubusercontent.com/$REPO/main/install.command?update=$(/bin/date +%s)" \
  -o "$TMP/install.command"
/bin/bash "$TMP/install.command"
