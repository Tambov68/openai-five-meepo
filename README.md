# OpenAI Five Meepo

Lua script for **Umbrella (Dota 2)** that automates Meepo combat and clone coordination. Includes combo controls, Poof and Earthbind hotkeys, auto-farm, rescue/safety logic, and a configurable HUD.

Скрипт на Lua для **Umbrella (Dota 2)**: автоматизация комбо и управления клонами Мипо, горячие клавиши Poof и Earthbind, автофарм, защитная логика и настраиваемая панель.

## Download / Скачать

- [Latest script / Скачать скрипт](https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua)
- [Current version / Текущая версия](https://github.com/Tambov68/openai-five-meepo/blob/main/version.txt)
- [Changelog / История изменений](https://github.com/Tambov68/openai-five-meepo/blob/main/changelog.txt)
- [Latest release / Последний релиз](https://github.com/Tambov68/openai-five-meepo/releases/latest)

## Installation / Установка

### English

1. Download `OpenAI Five Meepo.lua` and keep that exact filename so the updater can locate the installed script.
2. Put the file in Umbrella's `scripts` directory.
3. Reload Umbrella scripts.
4. Open **Heroes → Hero List → Meepo → Main Settings**, enable the script, then configure its menu and hotkeys.

### Русский

1. Скачай `OpenAI Five Meepo.lua`, не меняя имя файла: оно нужно встроенному обновлятору.
2. Помести файл в папку `scripts` Umbrella.
3. Перезагрузи скрипты Umbrella.
4. Открой **Heroes → Hero List → Meepo → Main Settings**, включи скрипт и настрой меню и клавиши.

## Auto-updater / Автообновление

Choose the mode in **Main Settings → Auto Update**:

- **Ask (default):** checks for updates and shows a card in the main menu when a newer version is available. During a match, it sends a notification instead.
- **Auto:** downloads and installs the update automatically. The updater validates the script and keeps a `.backup` copy; script reload is deferred until the main menu.
- **Off:** disables background checks. The **Check / Update** button still performs a manual check.

Пункт **Автообновление** находится в **Main Settings**:

- **Спрашивать (по умолчанию):** проверяет обновления и показывает карточку новой версии в главном меню. Во время матча выводится уведомление.
- **Авто:** скачивает и устанавливает обновление. Скрипт проверяется, перед заменой сохраняется копия `.backup`; перезагрузка отложена до главного меню.
- **Выкл:** отключает фоновые проверки. Кнопка **Проверить / Обновить** остаётся доступна для ручной проверки.

When enabled, the updater checks shortly after script startup and then every 30 minutes. Use **What's New / Что нового** to view the changelog. Updates come from this public repository.

При включённой проверке обновлятор выполняет первую проверку после запуска скрипта, затем проверяет примерно раз в 30 минут. Кнопка **What's New / Что нового** открывает историю изменений. Источник обновлений — этот публичный репозиторий.
