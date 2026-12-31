<div align="center">
  <img src="https://raw.githubusercontent.com/Tambov68/Tambov68/main/meepo-king.png" width="100%" alt="Meepo · kingpornhub">
  <h1>OpenAI Five Meepo</h1>
  <p>Independent Meepo project for Dota 2. Unaffiliated with OpenAI.</p>
  <p>
    <img alt="Dota 2 Umbrella" src="https://img.shields.io/badge/Dota%202-Umbrella-52D7FF?style=flat-square&amp;labelColor=111B2B">
    <img alt="Lua 5.4" src="https://img.shields.io/badge/Lua-5.4-FF9D20?style=flat-square&amp;labelColor=111B2B">
  </p>
  <p><a href="https://github.com/Tambov68">kingpornhub</a> &nbsp;·&nbsp; <a href="#english">English</a> &nbsp;·&nbsp; <a href="#русский">Русский</a> &nbsp;·&nbsp; <a href="https://github.com/Tambov68/openai-five-meepo/releases">Releases</a></p>
</div>

## Download / Скачать

| Resource / Материал | English | Русский |
|:--|:--|:--|
| **Script / Скрипт** | [Download latest](https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua) | [Скачать актуальную версию](https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua) |
| **Release / Релиз** | [Latest release](https://github.com/Tambov68/openai-five-meepo/releases/latest) | [Последний релиз](https://github.com/Tambov68/openai-five-meepo/releases/latest) |
| **Version / Версия** | [Current version](https://github.com/Tambov68/openai-five-meepo/blob/main/version.txt) | [Текущая версия](https://github.com/Tambov68/openai-five-meepo/blob/main/version.txt) |
| **Changelog / Изменения** | [View changelog](https://github.com/Tambov68/openai-five-meepo/blob/main/changelog.txt) | [История изменений](https://github.com/Tambov68/openai-five-meepo/blob/main/changelog.txt) |

---

## English

**OpenAI Five Meepo** is a Lua 5.4 script for Dota 2 on Umbrella. Hold the combo key to focus the enemy under your cursor. Give one Meepo a manual order to briefly take him out of the combo while the others keep fighting.

### How it works in a fight

- **Blink and Poof.** With pre-Blink Poof enabled, clones start casting toward the Meepo carrying Blink. If damage disables Blink, the script cancels those casts.
- **Earthbind chains.** The script tracks nets in flight and the remaining disable time. Smart Combo checks the landing area and can hold a clone back for the next net or an escape.
- **Fountain anchor.** Keep one clone at the fountain as a Poof destination. During fights, the script rotates wounded or low-mana clones through the fountain.
- **Rescue options.** Set separate health thresholds for Dig, Shard pickup and Poof. Choose whether rescue Poof covers the main hero, clones or everyone. A sudden health drop can trigger an earlier cast. Fling can throw a rescued Meepo to safety.
- **Dodging.** Spread nearby Meepos against threats like Chain Frost and Cursed Crown. With Umbrella coordination enabled, OpenAI Five handles Dig and the dodge rules you select.

### Controls, farming and diagnostics

- **Hotkeys.** Gather around a selected Meepo, Poof in place or converge on the Meepo closest to your cursor. Aim Earthbind at one point or spread nets in eight directions.
- **Auto-farm.** Use Poof between camps, avoid recently attacked areas and enable emergency rescues for farming clones. Farm travel has its own switch.
- **HUD and logs.** Check each Meepo’s net, Poof and latest combo decision. Enable rescue logging to review anchor changes, dodges, Dig casts and recent orders, disables and health changes around a death in `debug.log`.

### Installation

> **Keep the exact filename:** <code>OpenAI Five Meepo.lua</code>. The updater uses it to find the installed script.

1. Download the script from the link above.
2. Place it in Umbrella's <code>scripts</code> directory.
3. Reload Umbrella scripts.
4. Open **Heroes → Hero List → Meepo → Main Settings**, enable the script, then configure its menu and hotkeys.

### Built-in updater

Choose a mode in **Main Settings → Auto Update**.

| Mode | What it does |
|:--|:--|
| **Ask** (default) | Shows an update card in the main menu; during a match, sends a notification instead. |
| **Auto** | Downloads and installs updates, validates the script, and keeps a <code>.backup</code> copy. Reload is deferred until the main menu. |
| **Off** | Disables background checks. The **Check / Update** button remains available for manual checks. |

With **Ask** or **Auto** selected, checks run shortly after startup and then about every 30 minutes. Use **What's New** to open the changelog.

---

## Русский

**OpenAI Five Meepo** — скрипт на Lua 5.4 для Dota 2 под Umbrella. Зажми клавишу комбо, чтобы сфокусировать Мипо на враге под курсором. Если одного клона нужно отвести, дай ему приказ вручную. Он ненадолго выйдет из комбо, а остальные продолжат бой.

### Как Мипо действуют в драке

- **Blink и Poof.** С настройкой «Пуф перед блинком» клоны начинают Poof к Мипо с готовым Blink ещё до прыжка. Если входящий урон сбивает Blink, скрипт отменяет начатые Poof.
- **Сетки по очереди.** Скрипт учитывает, летит ли уже сетка и сколько времени противник ещё будет под контролем. «Умное комбо» проверяет место приземления и по возможности оставляет клона для следующей сетки или отхода.
- **Якорь на фонтане.** Один клон остаётся на базе, чтобы у остальных была точка для спасения через Poof. Во время боя скрипт меняет клонов местами через фонтан, отправляя на восстановление раненых и тех, у кого заканчивается мана.
- **Спасение.** Для Dig, подбора через Shard и Poof можно задать разные пороги здоровья. Сейв через Poof настраивается отдельно для главного, клонов или всех сразу. При резкой потере здоровья скрипт может начать Poof раньше. После подбора Fling позволяет бросить Мипо в безопасную точку.
- **Уклонение.** При угрозе Chain Frost или Cursed Crown скрипт разводит соседних Мипо в стороны. Если включить «Согласовать с Umbrella», OpenAI Five берёт на себя Dig и выбранные правила уклонения.

### Управление, фарм и диагностика

- **Горячие клавиши.** Собери группу у выбранного Мипо, используй Poof на месте или переместись к ближайшему к курсору Мипо. Earthbind можно бросить в точку или раскинуть сетки в восьми направлениях.
- **Автофарм.** Клоны могут перемещаться между лагерями через Poof и обходить места недавних нападений. Для них можно включить аварийное спасение. Перемещения на фарме отключаются отдельно от Poof в комбо и сейвах.
- **HUD и журнал.** Панель показывает сетку, Poof и последние решения комбо по каждому Мипо. Если включить диагностику спасений, в `debug.log` попадут смены якоря, уклонения и применения Dig. При гибели журнал сохранит недавние приказы, эффекты контроля и изменения здоровья.

### Установка

> **Не меняй имя файла:** <code>OpenAI Five Meepo.lua</code>. Оно нужно обновлятору, чтобы найти установленный скрипт.

1. Скачай скрипт по ссылке выше.
2. Помести его в папку <code>scripts</code> Umbrella.
3. Перезагрузи скрипты Umbrella.
4. Открой **Heroes → Hero List → Meepo → Main Settings**, включи скрипт и настрой меню с клавишами.

### Автообновление

Режим выбирается в **Main Settings → Auto Update**.

| Режим | Что делает |
|:--|:--|
| **Спрашивать** (по умолчанию) | Показывает карточку обновления в главном меню; во время матча выводит уведомление. |
| **Авто** | Скачивает и устанавливает обновление, проверяет скрипт и сохраняет копию <code>.backup</code>. Перезагрузка откладывается до главного меню. |
| **Выкл** | Отключает фоновые проверки. Кнопка **Проверить / Обновить** остаётся доступной для ручной проверки. |

В режимах **Спрашивать** и **Авто** первая проверка проходит вскоре после запуска скрипта, затем — примерно раз в 30 минут. Пункт **What's New / Что нового** открывает историю изменений.

---

<p align="center"><sub>OpenAI Five Meepo · Umbrella · Dota 2</sub></p>
