# Xcode Guard

Готовые сборки приложения **Xcode Guard** для macOS. Исходный код здесь не
публикуется: в репозитории лежат только релизные файлы, установочные скрипты и
документация.

Xcode Guard следит за памятью процессов Xcode, показывает расход в menu bar и
умеет автоматически остановить Xcode до того, как система уйдёт в swap-thrashing.
Подробности о возможностях и настройках появятся в описании релиза.

## Установка

Требования: macOS 13 или новее, Apple Silicon или Intel.

1. Скачайте файл [`install.command`](install.command).
2. Откройте Терминал в папке, куда он скачался, например:

   ```bash
   cd ~/Downloads
   bash install.command
   ```

   Можно также дважды кликнуть `install.command` в Finder.

Скрипт скачает последнюю сборку `XcodeGuard.zip`, проверит её SHA-256,
установит `XcodeGuard.app` в `/Applications` (или в `~/Applications`, если
нет прав на общую папку), пропишет два LaunchAgent и запустит приложение.
После установки в menu bar появится иконка щита.

Установка и обновление не удаляют существующие настройки, журнал и инциденты.

## Обновление

Запустите [`update.command`](update.command) из этого репозитория:

```bash
bash update.command
```

Он загрузит свежий установщик и поставит последнюю сборку. Настройки и журнал
сохраняются. Можно также повторно запустить `install.command` — он всегда берёт
последнюю доступную версию.

## Удаление

```bash
bash uninstall.command
```

Настройки, журнал и инциденты останутся на диске. Для полного удаления:

```bash
bash uninstall.command --purge
```

## О подписи и Gatekeeper

Сборка **не подписана Apple Developer ID и не нотаризована**. Установщик
проверяет SHA-256 архива и снимает quarantine у установленного приложения,
поэтому при установке через `install.command` приложение запускается без
предупреждения Gatekeeper. Запускайте только те релизы, которым доверяете.

При ручном перетаскивании приложения из архива в «Программы» macOS может
показать предупреждение о неизвестном разработчике. В этом случае используйте
`install.command`.

## Где хранятся данные

| Что | Путь |
|---|---|
| конфиг и состояние | `~/Library/Application Support/xcode-guard/` |
| журнал | `~/Library/Logs/xcode-guard.log` |
| LaunchAgent | `~/Library/LaunchAgents/com.okirsanov.xcode-guard*.plist` |

После установки CLI доступна здесь:

```bash
/Applications/XcodeGuard.app/Contents/MacOS/xcode-guard --status
```

Если приложение установилось в `~/Applications`, замените `/Applications` на
`~/Applications`.
