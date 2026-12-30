#!/bin/bash
#
# install.command — установка или обновление XcodeGuard из публичного релиза.
# Скрипт скачивает XcodeGuard.zip, проверяет SHA-256, кладёт приложение
# в /Applications (или ~/Applications) и регистрирует два LaunchAgent.

set -euo pipefail

REPO="oleg-rocks/xcode-guard-releases"
APP_NAME="XcodeGuard.app"
ASSET_NAME="XcodeGuard.zip"
CHECKSUM_NAME="SHA256SUMS.txt"
AGENT_LABEL="com.okirsanov.xcode-guard"
UI_LABEL="com.okirsanov.xcode-guard.ui"
UID_NUM="$(/usr/bin/id -u)"
DOMAIN="gui/$UID_NUM"
AGENT_DIR="$HOME/Library/LaunchAgents"
LOG_DIR="$HOME/Library/Logs"
TMP="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/xcode-guard-install.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

say() { printf '  %s\n' "$*"; }

if [ "$(/usr/bin/uname -s)" != "Darwin" ]; then
  echo "xcode-guard устанавливается только на macOS." >&2
  exit 1
fi

MACOS_MAJOR="$(/usr/bin/sw_vers -productVersion | /usr/bin/awk -F. '{print $1}')"
if [ "${MACOS_MAJOR:-0}" -lt 13 ]; then
  echo "Нужна macOS 13 или новее (сейчас $(/usr/bin/sw_vers -productVersion))." >&2
  exit 1
fi

stop_label() {
  local label="$1" domain="$DOMAIN/$1"
  /bin/launchctl bootout "$domain" >/dev/null 2>&1 || true
  # bootout асинхронен: launchd ещё некоторое время держит удаляемое задание.
  local i=0
  while [ "$i" -lt 40 ]; do
    if ! /bin/launchctl print "$domain" >/dev/null 2>&1; then return 0; fi
    /bin/sleep 0.25
    i=$((i + 1))
  done
  echo "  Не удалось выгрузить $label." >&2
  return 1
}

bootstrap_label() {
  local label="$1" plist="$2"
  local i=0
  while [ "$i" -lt 5 ]; do
    if /bin/launchctl bootstrap "$DOMAIN" "$plist" 2>/dev/null; then return 0; fi
    /bin/sleep 0.5
    i=$((i + 1))
  done
  echo "  Не удалось загрузить $label." >&2
  return 1
}

# В тестовой среде можно передать file://-каталог с XcodeGuard.zip и SHA256SUMS.txt.
if [ -n "${XCODE_GUARD_PACKAGE_BASE:-}" ]; then
  BASE="${XCODE_GUARD_PACKAGE_BASE%/}"
else
  # /releases/latest/download может несколько минут отдавать предыдущий
  # релиз после публикации. Берём номер последнего тега через API явно.
  TAG="$(
    /usr/bin/curl -fsSL --retry 2 --retry-delay 1 \
      -H 'Accept: application/vnd.github+json' \
      -H 'Cache-Control: no-cache' \
      "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null \
      | /usr/bin/sed -nE 's/.*"tag_name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' \
      | /usr/bin/head -1
  )" || TAG=""
  case "$TAG" in
    v[0-9]*) BASE="https://github.com/$REPO/releases/download/$TAG" ;;
    *) BASE="https://github.com/$REPO/releases/latest/download" ;;
  esac
fi

fetch() {
  /usr/bin/curl -fsSL --retry 3 --retry-delay 1 "$1" -o "$2"
}

say "Загружаю XcodeGuard…"
if ! fetch "$BASE/$ASSET_NAME" "$TMP/$ASSET_NAME"; then
  if [ -n "${XCODE_GUARD_PACKAGE_BASE:-}" ]; then
    echo "Не удалось скачать $BASE/$ASSET_NAME." >&2
    exit 1
  fi
  # Если GitHub Release ещё не создан, используем файл из основной ветки.
  BASE="https://raw.githubusercontent.com/$REPO/main"
  say "Release не найден — беру XcodeGuard.zip из main."
  fetch "$BASE/$ASSET_NAME" "$TMP/$ASSET_NAME"
fi

ATTEMPT=1
while :; do
  /bin/rm -f "$TMP/$CHECKSUM_NAME"
  fetch "$BASE/$CHECKSUM_NAME" "$TMP/$CHECKSUM_NAME" || true
  if (cd "$TMP" && /usr/bin/shasum -a 256 -c "$CHECKSUM_NAME" >/dev/null 2>&1); then
    break
  fi
  if [ "$ATTEMPT" -ge 5 ]; then
    echo "Контрольная сумма XcodeGuard.zip не совпала — установка отменена." >&2
    exit 1
  fi
  say "SHA-256 пока не совпал — повторяю проверку…"
  /bin/sleep 3
  ATTEMPT=$((ATTEMPT + 1))
  fetch "$BASE/$ASSET_NAME" "$TMP/$ASSET_NAME" || true
done

/bin/mkdir -p "$TMP/unpack"
/usr/bin/ditto -x -k "$TMP/$ASSET_NAME" "$TMP/unpack"
SRC_APP="$TMP/unpack/$APP_NAME"
if [ ! -d "$SRC_APP" ]; then
  echo "В архиве нет $APP_NAME." >&2
  exit 1
fi

if ! /usr/bin/codesign --verify --deep --strict "$SRC_APP" >/dev/null 2>&1; then
  echo "Подпись XcodeGuard.app повреждена — установка отменена." >&2
  exit 1
fi

# Убираем quarantine у скачанного приложения: пользователь запустил наш установщик
# осознанно. С этого момента Gatekeeper не должен показывать окно «не проверено».
/usr/bin/xattr -dr com.apple.quarantine "$SRC_APP" 2>/dev/null || true

if [ -w "/Applications" ]; then
  APP_DIR="/Applications"
else
  APP_DIR="$HOME/Applications"
  /bin/mkdir -p "$APP_DIR"
fi
APP_DEST="$APP_DIR/$APP_NAME"

# Запоминаем выбор автозапуска до выгрузки заданий: он хранится в состоянии
# launchd (disabled). Для новой установки автозапуск по умолчанию выключен.
AGENT_PLIST_CURRENT="$AGENT_DIR/$AGENT_LABEL.plist"
UI_PLIST_CURRENT="$AGENT_DIR/$UI_LABEL.plist"
WAS_DISABLED_AGENT=0
WAS_DISABLED_UI=0
if /bin/launchctl print-disabled "$DOMAIN" 2>/dev/null | /usr/bin/grep -q "\"$AGENT_LABEL\" => disabled"; then
  WAS_DISABLED_AGENT=1
fi
if /bin/launchctl print-disabled "$DOMAIN" 2>/dev/null | /usr/bin/grep -q "\"$UI_LABEL\" => disabled"; then
  WAS_DISABLED_UI=1
fi
FRESH_INSTALL=0
if [ ! -f "$AGENT_PLIST_CURRENT" ] || [ ! -f "$UI_PLIST_CURRENT" ]; then
  FRESH_INSTALL=1
fi

say "Останавливаю предыдущую версию…"
stop_label "$UI_LABEL"
stop_label "$AGENT_LABEL"

BACKUP=""
if [ -d "$APP_DEST" ]; then
  BACKUP="$TMP/XcodeGuard.previous.app"
  /bin/mv "$APP_DEST" "$BACKUP"
fi

if ! /usr/bin/ditto "$SRC_APP" "$APP_DEST"; then
  if [ -n "$BACKUP" ] && [ -d "$BACKUP" ]; then
    /bin/mv "$BACKUP" "$APP_DEST" || true
  fi
  echo "Не удалось скопировать XcodeGuard.app в $APP_DIR." >&2
  exit 1
fi
/usr/bin/xattr -dr com.apple.quarantine "$APP_DEST" 2>/dev/null || true

/bin/mkdir -p "$AGENT_DIR" "$LOG_DIR"
AGENT_PLIST="$AGENT_DIR/$AGENT_LABEL.plist"
UI_PLIST="$AGENT_DIR/$UI_LABEL.plist"
AGENT_TEMPLATE="$APP_DEST/Contents/Resources/LaunchAgent.plist"
UI_TEMPLATE="$APP_DEST/Contents/Resources/LaunchAgentUI.plist"

/bin/cp "$AGENT_TEMPLATE" "$AGENT_PLIST"
/bin/cp "$UI_TEMPLATE" "$UI_PLIST"
/usr/bin/plutil -replace ProgramArguments -json "[\"$APP_DEST/Contents/MacOS/xcode-guard\",\"--watch\"]" "$AGENT_PLIST"
/usr/bin/plutil -replace StandardOutPath -string "$LOG_DIR/xcode-guard.launchd.log" "$AGENT_PLIST"
/usr/bin/plutil -replace StandardErrorPath -string "$LOG_DIR/xcode-guard.launchd.log" "$AGENT_PLIST"
/usr/bin/plutil -replace ProgramArguments -json "[\"$APP_DEST/Contents/MacOS/xcode-guard-ui\"]" "$UI_PLIST"
/usr/bin/plutil -replace StandardOutPath -string "$LOG_DIR/xcode-guard.ui.log" "$UI_PLIST"
/usr/bin/plutil -replace StandardErrorPath -string "$LOG_DIR/xcode-guard.ui.log" "$UI_PLIST"
/usr/bin/plutil -lint "$AGENT_PLIST" >/dev/null
/usr/bin/plutil -lint "$UI_PLIST" >/dev/null

/bin/launchctl enable "$DOMAIN/$AGENT_LABEL" >/dev/null 2>&1 || true
/bin/launchctl enable "$DOMAIN/$UI_LABEL" >/dev/null 2>&1 || true
bootstrap_label "$AGENT_LABEL" "$AGENT_PLIST"
bootstrap_label "$UI_LABEL" "$UI_PLIST"

# Для новой установки — выключено по умолчанию. При обновлении сохраняем
# прежний выбор: если автозапуск был выключен, снова отключаем его.
if [ "$FRESH_INSTALL" = "1" ] || [ "$WAS_DISABLED_AGENT" = "1" ]; then
  /bin/launchctl disable "$DOMAIN/$AGENT_LABEL" >/dev/null 2>&1 || true
fi
if [ "$FRESH_INSTALL" = "1" ] || [ "$WAS_DISABLED_UI" = "1" ]; then
  /bin/launchctl disable "$DOMAIN/$UI_LABEL" >/dev/null 2>&1 || true
fi

say "Установлено: $APP_DEST"
say "Агент: $AGENT_LABEL"
say "Интерфейс: $UI_LABEL"
say "Настройки, журнал и инциденты сохранены в ~/Library/Application Support/xcode-guard."
say "Для удаления запустите uninstall.command; для обновления — update.command."

/bin/sleep 1
if [ -x "$APP_DEST/Contents/MacOS/xcode-guard" ]; then
  "$APP_DEST/Contents/MacOS/xcode-guard" --status --top 1 2>/dev/null | /usr/bin/sed -n '1,10p' | /usr/bin/sed 's/^/  /' || true
fi
