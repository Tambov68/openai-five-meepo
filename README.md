<div align="center">
  <img src="docs/cover.jpg" width="100%" alt="OpenAI Five Meepo · Umbrella · Lua 5.4">
  <p><strong>5 Meepos. One Mind.</strong></p>
  <p><strong><a href="#русский">Русский</a>　·　<a href="#english">English</a>　·　<a href="#settings">Меню / Settings</a>　·　<a href="#replay">Dig + Poof</a>　·　<a href="#hud">HUD</a>　·　<a href="https://github.com/Tambov68/openai-five-meepo/releases">Releases</a>　·　<a href="https://github.com/Tambov68/openai-five-meepo/issues/new/choose">Bug report</a></strong></p>
  <p>
    <a href="https://github.com/Tambov68/openai-five-meepo/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/Tambov68/openai-five-meepo?style=flat-square&amp;labelColor=111B2B&amp;color=55D7FF&amp;label=Release"></a>
    <a href="https://github.com/Tambov68/openai-five-meepo/releases"><img alt="Release assets" src="https://img.shields.io/github/downloads/Tambov68/openai-five-meepo/total?style=flat-square&amp;labelColor=111B2B&amp;color=F7BD59&amp;label=Release%20downloads"></a>
    <a href="https://github.com/Tambov68/openai-five-meepo/commits/main"><img alt="Last commit" src="https://img.shields.io/github/last-commit/Tambov68/openai-five-meepo?style=flat-square&amp;labelColor=111B2B&amp;color=55D7FF&amp;label=Last%20commit"></a>
    <a href="https://github.com/Tambov68/openai-five-meepo/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/Tambov68/openai-five-meepo?style=flat-square&amp;labelColor=111B2B&amp;color=F7BD59&amp;label=Stars"></a>
  </p>
  <p><a href="https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua"><img alt="Download / Скачать Lua" src="https://img.shields.io/badge/Download%20%2F%20%D0%A1%D0%BA%D0%B0%D1%87%D0%B0%D1%82%D1%8C-OpenAI%20Five%20Meepo.lua-55D7FF?style=for-the-badge&amp;labelColor=111B2B"></a></p>
  <p><strong><a href="https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Quickstart-Discord.mp4">▶ Скачать видео / Download · 1:30</a>　·　<a href="docs/Meepo-Settings.txt">⚙ Настройки / Settings · RU + EN</a>　·　<a href="https://github.com/Tambov68/meepo-lobby-lab/tree/main/Umbrella">🧪 Тестовое лобби / Lobby Lab</a></strong></p>
  <sub>Independent project by <a href="https://github.com/Tambov68">kingpornhub</a> · Unaffiliated with OpenAI · <a href="version.txt">Version</a> · <a href="changelog.txt">Changelog</a> · <a href="LICENSE">MIT License</a></sub>
</div>

<p align="center">
  <a href="https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Quickstart-Discord.mp4"><img src="docs/guide-preview.jpg" width="680" alt="Скачать видео · Download video · Setup and five-bot fight with HP and cooldowns"></a><br>
  <sub>00:00 Настройка / Setup　·　01:00 Бой / Fight　·　01:14 Dig　·　01:23 Poof</sub>
</p>

> [!IMPORTANT]
> **Отключи штатный Meepo от rayM** в **Скрипты → Список → Cloud scripts**. Два скрипта могут отдавать противоречивые приказы одним и тем же клонам. Safeguard настраивается отдельно.
>
> **Turn off Meepo by rayM** under **Scripts → List → Cloud scripts** to avoid conflicting orders. Safeguard is a separate setting.

<p align="center"><img src="docs/cloud.png" width="629" alt="Cloud scripts · Meepo by rayM · Off"></p>

## Русский

**OpenAI Five Meepo** координирует Мипо в Dota 2 через Umbrella. Удерживай клавишу комбо над врагом. Если нужно отвести одного клона, дай ему ручной приказ. Остальные продолжат бой.

### Быстрый старт

[Снимки четырёх вкладок](#settings)

[Видеоинструкция на английском](<https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Quickstart-Discord.mp4>) · [Скачать настройки на русском и английском](<https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Settings.txt>)

С **01:00** смотри бой против пяти ботов, с **01:14** — Dig, с **01:23** — Poof. В файле — инструкция для ручной настройки. Клавиши из видео нужно назначить самостоятельно. **V** — удерживать для комбо, **G** — всем на фонтан, **F6** — включить или выключить автофарм.

1. [Скачай Lua-файл](https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua) и сохрани его в папке `scripts` Umbrella под именем **`OpenAI Five Meepo.lua`** (с `v1.0.2` обновлятор подхватывает и `OpenAI.Five.Meepo.lua` из Releases). Если браузер открыл код, нажми **Ctrl + S**.
2. Убедись, что облачный Meepo от rayM выключен. Перезагрузи скрипты Umbrella.
3. Открой **Heroes → Hero List → Meepo → Main Settings**, включи скрипт и назначь **Клавишу комбо**.
4. В тестовом лобби или в [Meepo Lobby Lab (Umbrella)](https://github.com/Tambov68/meepo-lobby-lab/tree/main/Umbrella) проверь захват цели и ручной отвод одного клона. Для проверки якоря включи **«Якорь»** и дождись статуса **«Якорь на фонтане»** на панели.

[Возможности](#возможности) · [Клавиши](#клавиши) · [Вопросы](#вопросы) · [Сообщить об ошибке](https://github.com/Tambov68/openai-five-meepo/issues/new/choose)

<details>
<summary>Совместимость и настройка под себя</summary>

| Модуль | Что проверить |
|---|---|
| Meepo от rayM | Выключи в Cloud scripts. Оставь одну копию локального скрипта. |
| Safeguard | Если используешь оба доджера, включи «Согласовать с Umbrella». OpenAI Five берёт на себя Dig и выбранные правила уклонения. |
| Автофарм | Если хочешь сам выбирать лагеря, отключи автофарм. Для фарма без перелётов достаточно убрать перемещения через Poof. |

Для первого теста оставь якорь выключенным и проверь комбо. Когда появятся три Мипо с учётом главного, включи «Сейв-Пуф» и якорь. Проверь по панели, кто остаётся на базе, прежде чем отправлять остальных в бой.

</details>

### Возможности

| Ситуация | Что делает скрипт |
|---|---|
| Прыжок с Blink | Клоны могут начать Poof заранее. Если урон сбивает Blink, скрипт отменяет начатые Poof. |
| Цель под контролем | Учитывает летящую сетку и оставшееся время контроля. «Умное комбо» может оставить клона для следующей сетки или отхода. |
| Клон ранен или без маны | Якорь даёт точку для Poof на фонтан. Ротация позволяет отправить ослабленного клона на восстановление. |
| Резкая потеря HP | Сейв через Poof может начаться раньше порога. У Dig, подбора через Shard и Poof свои пороги. Fling позволяет бросить подобранного Мипо в безопасную точку. |
| Опасность для группы | Разводит соседних Мипо при Chain Frost и Cursed Crown. При согласовании с Umbrella берёт на себя Dig и выбранные правила уклонения. |
| Фарм и линия | На фарме клоны могут менять лагеря через Poof и обходить места недавних нападений. Для крипблока веди выбранного клона курсором, удерживая клавишу. |
| Разбор смерти | Панель показывает решения по сеткам и Poof. Диагностика спасений пишет в `debug.log` смены якоря, уклонения, Dig и недавние приказы, контроль и изменения HP при гибели. |

**Для первого запуска** оставь «Умное комбо», «Сейв-Пуф» и «Согласовать с Umbrella» включёнными. Якорь по умолчанию выключен. Включай его, когда готов оставить одного клона на базе.

### Клавиши

<details>
<summary>Все 13 команд · по умолчанию клавиши не назначены</summary>

| В меню | Действие |
|---|---|
| Клавиша комбо | Удерживай над врагом |
| Пуф к цели | Собрать группу у выбранного или главного Мипо |
| Пуф на месте | Применить Poof на месте |
| Пуф в курсор | Переместиться к ближайшему к курсору Мипо |
| Сетка в курсор | Бросить сетку в точку |
| Сетка вокруг | Покрыть восемь направлений |
| Мин. HP | Только выделить Мипо с наименьшим процентом HP |
| Пуф к слабому | Отправить свободных Мипо к самому раненому клону |
| Пуф к якорю | Отправить свободных Мипо к якорю |
| Стоп Poof | Остановить все начатые Poof |
| Свободные | Исключить занятых кастом, спасением и якоря |
| Все домой | Свободные Мипо используют Poof к якорю или ТП домой |
| Клавиша автофарма | Управлять автофармом |

</details>

### Вопросы

<details>
<summary>Автообновление и резервная копия</summary>

Режим выбирается в **Main Settings → Auto Update**.

| Режим | Что делает |
|:--|:--|
| **Спрашивать** (по умолчанию) | Показывает карточку обновления в главном меню. Во время матча выводит уведомление. |
| **Авто** | Скачивает и устанавливает обновление, проверяет скрипт и сохраняет копию <code>.backup</code>. Перезагрузка откладывается до главного меню. |
| **Выкл** | Отключает фоновые проверки. Кнопка **Проверить / Обновить** остаётся доступной для ручной проверки. |

В режимах **Спрашивать** и **Авто** первая проверка проходит вскоре после запуска скрипта, затем — примерно раз в 30 минут. Пункт **What's New / Что нового** открывает историю изменений.

</details>

<details>
<summary>Почему комбо не запускается или клон прерывает атаку?</summary>

Проверь, что клавиша назначена, курсор над противником, а облачный Meepo отключён. Ручной приказ временно выводит клона из комбо. Проверь его статус на панели.

</details>

<details>
<summary>Как убрать перелёты между лагерями и сохранить сейвы?</summary>

Отключи «Перемещения через Poof на фарме». У комбо и спасений отдельные настройки. Если нужно ограничить только спасения, выбери, кого спасать через Poof.

</details>

## Settings

**Вкладки Meepo · Meepo tabs**　**Heroes → Hero List → Meepo**

Снимки из тестового лобби v1.0.1. В этом профиле **V** запускает комбо, **5** переключает автофарм, **F** отправляет к якорю. «Все домой» не назначено. В [инструкции](docs/Meepo-Settings.txt) предложен другой вариант клавиш.

These screenshots show a v1.0.1 lobby profile. **V** starts the combo, **5** toggles farming and **F** triggers Poof to anchor. All to fountain is unbound. The [setup guide](docs/Meepo-Settings.txt) suggests an alternative layout.

| Основные настройки · Main Settings | Save |
|:---:|:---:|
| [![Combo, items and updates](docs/settings-main.jpg)](docs/settings-main.jpg) | [![Dig, Shard, Poof, anchor and dodge](docs/settings-save.jpg)](docs/settings-save.jpg) |
| Комбо, предметы, обновления · Combo, items, updates | Спасение, якорь, уклонение · Saves, anchor, dodge |
| **Легкая линия · Farm** | **Hotkeys** |
| [![Auto Farm and clone HUD](docs/settings-farm.jpg)](docs/settings-farm.jpg) | [![Poof to anchor bound to F](docs/settings-hotkeys.jpg)](docs/settings-hotkeys.jpg) |
| Автофарм выключен, панель включена · Farming off, HUD on | Пуф к якорю и «Все домой» — разные команды · Poof to anchor and All to fountain are separate commands |

## Replay

**Как Мипо выжил · How Meepo survived**  
Лобби с пятью ботами · Five-bot lobby · MeepoTrace `9181986040`

| 01:14 · Dig | 01:23 · Poof |
|:---:|:---:|
| ![Dig starts at 986 HP and ends at 3332](docs/dig.gif) | ![Poof starts at 880 HP and completes at 718](docs/poof.gif) |
| **986 → 3 332 HP** · 4,00 с | **880 → 718 HP** · 0,80 с |

После Dig Мипо ещё **5,47 с** оставался в бою. За это время здоровье снова упало до 880. Во время Poof он потерял ещё 162 HP и оказался у фонтана. Слева показаны значения в момент события, снизу — запись игровой панели. Последний кадр у фонтана снят позже.

Meepo stayed in the fight for **5.47 s** after Dig ended. His health fell to 880, then dropped another 162 during Poof. He reached the fountain with 718 HP. The left panel shows event snapshots, while the bottom HUD follows the recording. The final fountain shot comes from later in the session.

<details>
<summary>Как выбирается сейв · How the script evaluates a rescue</summary>

```mermaid
flowchart TD
  A["Угроза / Threat"] --> B["HP · контроль / disables · прогноз / forecast"]
  B --> C["Безопасная цель и время на каст? / Safe target and time to cast?"]
  B --> D["Нужна срочная защита? / Immediate danger?"]
  B --> E["Есть свободный спасатель рядом? / Free helper nearby?"]
  C --> P["Poof · якорь или союзник / anchor or ally"]
  D --> G["Dig · если доступен / if available"]
  E --> S["Shard · подбор / pickup"]
```

Это три проверки, а не фиксированная очередь. Оглушение, доступность способностей и прогноз урона меняют выбор. Числа из боя выше относятся только к этому эпизоду.

These are three checks, with no fixed cast order. Disables, ability availability and predicted damage affect the decision. The HP values above are specific to this fight.

[Окно для Poof / Poof timing](OpenAI%20Five%20Meepo.lua#L7288) · [Выбор действия / Rescue logic](OpenAI%20Five%20Meepo.lua#L8366)

</details>

## HUD

| Готовы · Ready | Якорь · Anchor | Контроль · Disabled |
|:---:|:---:|:---:|
| ![Five ready](docs/ready.png) | ![№ 1 attacks, № 2 anchors](docs/anchor.png) | ![№ 5 disabled at 47% HP](docs/hud.png) |

<details>
<summary>Как найти якорь в лобби · Finding the anchor in a lobby</summary>

<img align="left" width="165" src="docs/hud-live.jpg" alt="Meepo 3 marked Якорь in the live lobby HUD">

**Какой клон остался на базе?** В видео это № 2, а на снимке из другого момента — № 3. Ищи голубую подпись **«Якорь»** рядом с портретом. Строка **«Якорь на фонтане»** под кнопками подтверждает, что он уже на базе.

Номер может меняться. Перед боем проверь статус, особенно после ротации раненого клона. Готовность Poof у того, кого нужно спасти, проверяй отдельно.

**Which clone stayed home?** In the video it was #2. In this lobby screenshot it is #3. Look for the blue **Якорь** (Anchor) label next to the portrait. **Якорь на фонтане** below the buttons means the anchor is at the fountain.

The number can change when an injured clone rotates home. Check the status before engaging and check Poof availability on the Meepo who needs to escape.

<br clear="left">

</details>

**Пример комбо · Combo example**<br>
Схема одного варианта с ранним Poof. Порядок и интервалы зависят от ситуации.<br>
Illustration of pre-Blink Poof. The sequence and timing vary in play.

![Clones start Poof, the main Meepo blinks, clones arrive, then Earthbind](docs/combo.gif)

## English

**OpenAI Five Meepo** coordinates Meepo and his clones in Dota 2 on Umbrella. Hold the combo key over an enemy. Give one clone a manual order to pull him out of the combo briefly while the others keep fighting.

### Quick start

[View all four settings tabs](#settings)

[Watch the 90-second guide](<https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Quickstart-Discord.mp4>) · [Download recommended settings (EN/RU)](<https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/docs/Meepo-Settings.txt>)

Jump to **01:00** for the five-bot fight, **01:14** for Dig or **01:23** for Poof. Follow the text guide to assign the suggested keys manually. Hold **V** for combo, press **G** to send all Meepos home and tap **F6** to toggle Auto Farm.

1. [Download the script](https://raw.githubusercontent.com/Tambov68/openai-five-meepo/main/OpenAI%20Five%20Meepo.lua) into Umbrella’s `scripts` folder. Save it as **`OpenAI Five Meepo.lua`** (from `v1.0.2`, `OpenAI.Five.Meepo.lua` from Releases is recognized too). If your browser displays code, use **Ctrl + S**.
2. Disable **Meepo by rayM** under **Scripts → List → Cloud scripts**. Reload Umbrella scripts.
3. Open **Heroes → Hero List → Meepo → Main Settings**, enable the script and assign **Combo key**.
4. Try focusing an enemy and moving one clone manually in a test lobby or [Meepo Lobby Lab (Umbrella)](https://github.com/Tambov68/meepo-lobby-lab/tree/main/Umbrella). To try the fountain anchor, enable it and watch the [HUD](#hud) for the anchor status.

<details>
<summary>Compatibility and setup tips</summary>

| Module | What to check |
|---|---|
| Meepo by rayM | Switch it off in Cloud scripts. Keep one local copy. |
| Safeguard | If both dodgers are active, enable Coordinate with Umbrella. OpenAI Five handles Dig and selected dodge rules. |
| Auto Farm | Turn it off to pick camps manually. To keep farming on foot, disable only Poof travel between camps. |

For a first test, leave the anchor off and try the combo. Once you have three Meepos including the main hero, enable Save Poof and Fountain anchor. Check the HUD to see who stays home before you send the others into a fight.

</details>

### Features

| Situation | What happens |
|---|---|
| Blink initiation | Clones can start Poof before Blink. If damage disables Blink, the script cancels those casts. |
| Enemy already disabled | Earthbind accounts for nets in flight and remaining control time. Smart Combo can reserve a clone for another net or an escape. |
| Low health or mana | A fountain anchor gives clones a Poof destination. Wounded or low-mana clones can rotate home. |
| Burst damage | Rescue Poof can trigger early. Dig, Shard pickup and Poof have separate thresholds. Fling can throw a rescued Meepo to safety. |
| Chain Frost or Cursed Crown | Nearby Meepos spread out. With Umbrella coordination enabled, the script handles Dig and selected dodge rules. |
| Farming and lanes | Clones can Poof between camps and avoid recent attack sites. Hold the creep block key and guide a selected clone with your cursor. |
| Reviewing a death | The HUD shows net and Poof decisions. Rescue logging records anchor changes, dodges, Dig casts and recent orders, disables and HP changes in `debug.log`. |

**First run** · Keep Smart Combo, Save Poof and Coordinate with Umbrella enabled. Fountain anchor starts off. Enable it when you can spare one clone at base.

### Hotkeys

<details>
<summary>All 13 actions · no keys assigned by default</summary>

| Menu label | Action |
|---|---|
| Combo key | Hold over an enemy |
| Poof to selected | Gather at the selected or main Meepo |
| Poof on self | Cast in place |
| Poof to cursor | Go to the Meepo closest to the cursor |
| Earthbind to cursor | Aim at the cursor |
| Earthbind spread | Cover eight directions |
| Lowest HP | Select only, no orders |
| Poof to weakest | Send free Meepos to the weakest clone |
| Poof to anchor | Send free Meepos to the anchor |
| Cancel Poofs | Stop all active Poof casts |
| Select free | Skip casters, rescuers and the anchor |
| All to fountain | Poof to anchor or TP home |
| Auto Farm hotkey | Control auto-farm |

</details>

### FAQ

<details>
<summary>Updates and backups</summary>

Choose a mode in **Main Settings → Auto Update**.

| Mode | What it does |
|:--|:--|
| **Ask** (default) | Shows an update card in the main menu. During a match, sends a notification instead. |
| **Auto** | Downloads and installs updates, validates the script, and keeps a <code>.backup</code> copy. Reload is deferred until the main menu. |
| **Off** | Disables background checks. The **Check / Update** button remains available for manual checks. |

With **Ask** or **Auto** selected, checks run shortly after startup and then about every 30 minutes. Use **What's New** to open the changelog.

</details>

<details>
<summary>Why does a clone stop attacking or ignore the combo?</summary>

Check your combo binding, hover an enemy and make sure the cloud Meepo script is off. Manual orders briefly remove that clone from the combo. Check its HUD status.

</details>

<details>
<summary>Can I disable Poof between camps and keep rescue Poof?</summary>

Yes. Disable Poof travel under auto-farm. Combat and rescue settings are separate. You can also limit rescue Poof to clones or to the main hero.

</details>

### Updates

| Версия / Version | Изменения / Changes |
|---|---|
| **v1.0.2** | Автообновление подхватывает `OpenAI.Five.Meepo.lua` из Releases. · Auto-updater recognizes `OpenAI.Five.Meepo.lua` from Releases. |
| **v1.0.1** | Панель клонов учитывает статистику и мини-карту. · The clone panel leaves space for stats and the minimap. |
| **v1.0.0** | Обновления с GitHub и карточка версии. · GitHub updates and in-game release notes. |

### Roadmap

[Обсудить приоритеты · Suggest priorities](https://github.com/Tambov68/openai-five-meepo/issues/new?template=feature_request.yml)<br>
Идеи для следующих проверок · Suggested test cases

- Потеря Blink во время Poof · Blink interrupted during Poof
- Смена якоря при низкой мане · Low-mana anchor rotation
- Одновременная угроза нескольким клонам · Multiple clones in danger

[↑ Русский](#русский) · [↑ English](#english) · [Release history](https://github.com/Tambov68/openai-five-meepo/releases)
