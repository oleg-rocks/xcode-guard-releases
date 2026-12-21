#!/bin/bash
#
# uninstall.command — выгружает LaunchAgent и удаляет XcodeGuard.app.
# Настройки, журналы и инциденты по умолчанию остаются на диске.
# Для полного удаления запустите: bash uninstall.command --purge

set -euo pipefail

AGENT_LABEL="com.okirsanov.xcode-guard"
UI_LABEL="com.okirsanov.xcode-guard.ui"
UID_NUM="$(/usr/bin/id -u)"
DOMAIN="gui/$UID_NUM"
AGENT_DIR="$HOME/Library/LaunchAgents"

for label in "$UI_LABEL" "$AGENT_LABEL"; do
  /bin/launchctl bootout "$DOMAIN/$label" >/dev/null 2>&1 || true
  /bin/rm -f "$AGENT_DIR/$label.plist"
done

for app in "/Applications/XcodeGuard.app" "$HOME/Applications/XcodeGuard.app"; do
  if [ -d "$app" ]; then
    /bin/rm -rf "$app"
    echo "Удалено: $app"
  fi
done

if [ "${1:-}" = "--purge" ]; then
  /bin/rm -rf "$HOME/Library/Application Support/xcode-guard"
  /bin/rm -f "$HOME/Library/Logs/xcode-guard.log" "$HOME/Library/Logs/xcode-guard.log.1"
  /bin/rm -f "$HOME/Library/Logs/xcode-guard.launchd.log" "$HOME/Library/Logs/xcode-guard.ui.log"
  echo "Настройки, журналы и инциденты удалены."
else
  echo "Настройки, журнал и инциденты сохранены:"
  echo "  ~/Library/Logs/xcode-guard.log"
  echo "  ~/Library/Application Support/xcode-guard/"
fi
