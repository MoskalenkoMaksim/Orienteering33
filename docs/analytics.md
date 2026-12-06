Министерство науки и высшего образования Российской Федерации

  
Федеральное государственное бюджетное образовательное учреждение высшего образования

  
«Владимирский государственный университет имени Александра Григорьевича и Николая Григорьевича Столетовых» (ВлГУ)

  
Кафедра информатики и защиты информации (ИЗИ) Владимирского государственного университета (ВлГУ)

  
**Курсовая работа**
  
**Раздел 2. Аналитика.**

  
Работу выполнил
  
студент 2 курса группы: ИСБ-125
  
Москаленко Максим Игоревич
  
Преподаватель:
  
Матвеев Сергей Николаевич
  
Владимир 2026
  
**1\. Краткое описание того, какие функции покрыты аналитикой на этом этапе.**

  
Аналитикой покрыты **все обязательные (О) функции** из дизайн-документа, **Ф1–Ф10**, и три дополнительные функции текущей версии — **Ф11 (звук)**, **Ф12 (экран «Управление»)** и **Ф14 (легенда КП)**. Ф13 (настройки) остаётся за пределами текущей версии.

  
**Системные сущности с жизненным циклом:**
  
**Игровая сессия** — проходит через состояния MENU → LOADING → PLAYING → FINISHED. Из PLAYING доступна пауза (PAUSED) с продолжением, перезапуском или выходом в главное меню.

  
**Контрольная точка (КП)** — состояния NOT\_CAPTURED → CAPTURED (с защитой от повторного взятия).

  
**Игрок** — состояния движения IDLE → WALKING → RUNNING → BLOCKED.

  
**2\. Детализация функций (входы / выходы / правила / связи).**

  
**Ф1. Главное меню**

  
**Связь:** дизайн-требование Ф1.

  
**Актор:** Игрок.

  
**Входные данные:** нажатие кнопки «Играть» / «Управление» / «Выход».

  
**Выход:** переход в LOADING (игра), открытие экрана «Управление» (Ф12) или закрытие приложения.

  
**Бизнес-правила:**
  
Повторное нажатие «Играть» до завершения загрузки игнорируется (защита от двойного старта — НФТ 7.2).

  
Кнопка «Выход» корректно завершает приложение (НФТ 7.2).

  
**Связи:** предшествует Ф2–Ф14. После — загрузка карты (Ф4) и старт сессии (Ф8).

  
**Ф2. Управление персонажем**

  
**Связь:** Ф2.

  
**Актор:** Игрок.

  
**Вход:** WASD, Shift (бег), мышь (поворот камеры).

  
**Выход:** изменение позиции и ориентации персонажа в 3D-мире.

  
**Правила:**
  
Работает только в состоянии PLAYING.

  
Скорость ходьбы и бега фиксирована; физика простая (без усталости).

  
Выход за границу карты блокируется (НФТ 7.2, сценарий S4).

  
**Связи:** требует Ф4 (мир) и Ф3 (камера). Влияет на Ф7 (вход в зону КП).

  
**Ф3. Камера от третьего лица**

  
**Связь:** Ф3.

  
**Актор:** Игрок (косвенно, через мышь).

  
**Вход:** движение мыши.

  
**Выход:** обновление трансформации камеры, следующий за игроком.

  
**Правила:** камера привязана к игроку; ограничение углов наклона (чтобы не «уходить под землю»).

  
**Связи:** работает совместно с Ф2; требуется для Ф4–Ф7 (визуальный обзор).

  
**Ф4. 3D-мир (одна карта)**

  
**Связь:** Ф4.

  
**Актор:** Игрок.

  
**Вход:** факт запуска сессии.

  
**Выход:** загруженная сцена ~1×1 км с деревьями, холмами, тропами, ручьём, озером, ямками и канавами; расставленные КП, старт и финиш.

  
**Правила:**
  
Одна фиксированная карта (не процедурная). Ручей, озеро, ямки и канавы различимы в 3D-мире и обозначены в тех же местах на миникарте. Коллизия соответствует форме берегов и склонов. Игрок может проложить маршрут ко всем восьми КП.

  
≥300 деревьев одновременно (НФТ 7.1).

  
Невидимые границы по периметру (НФТ 7.2).

  
**Связи:** предшествует Ф2, Ф5–Ф7. Требует успешной загрузки (иначе исключение E1 в S1).

  
**Ф5. Компас в интерфейсе**

  
**Связь:** Ф5.

  
**Актор:** Игрок (наблюдает).

  
**Вход:** горизонтальное направление взгляда камеры в системе координат карты.

  
**Выход:** стрелка компаса в HUD, показывающая направление на север мира.

  
**Правила:** север мира фиксирован. Стрелка обновляется при повороте камеры.

  
**Связи:** доступен в PLAYING; используется вместе с Ф6 при навигации.

  
**Ф6. Спортивная карта**

  
**Связь:** Ф6.

  
**Актор:** Игрок (наблюдает).

  
**Вход:** направление взгляда камеры, нажатия `M` и `G`, колесо мыши и клавиши со стрелками. Основа карты — подготовленная текстура. Слой дистанции получает координаты и статусы КП.

  
**Выход:** 2D-карта в центре экрана или в руках с обозначениями местности, старта, финиша и пронумерованными КП. Взятый КП перечёркнут. Положение игрока не отображается.

  
**Правила:** в начале попытки экранная карта скрыта, лист в руках опущен. В `PLAYING` новое нажатие `M` переключает экранную карту, а `G` поднимает или опускает лист. Удержание клавиши не вызывает повторных переключений. На обеих картах основа и дистанция поворачиваются вместе по стрелке компаса с первого кадра просмотра. Номера КП поворачиваются вместе с листом, сохраняя положение относительно кругов КП. Поворот сохраняет масштаб, легенда остаётся в неподвижной панели. Колесо мыши изменяет масштаб экранной карты от полного листа до примерно трёхкратного увеличения. Стрелки сдвигают увеличенную карту по осям экрана. При повторном открытии сохраняются масштаб и сдвиг и применяется текущий поворот. При начале новой попытки сбрасываются масштаб, сдвиг и отметки взятия. Просмотр сохраняет состояние `PLAYING` и ход таймера.

  
**Связи:** доступна в PLAYING; используется вместе с Ф5 для поиска КП (Ф7). Игрок определяет своё положение по компасу, рельефу и видимым ориентирам, сопоставляя их с картой дистанции.

  
**Ф7. Контрольные точки (КП)**

  
**Связь:** Ф7.

  
**Актор:** Игрок.

  
**Вход:** вход игрока в зону Area3D КП.

  
**Выход:** КП помечается как взятый; счётчик +1; звук (Ф11); визуальная вспышка.

  
**Правила:**
  
По умолчанию 8 КП, строго последовательное взятие. При загрузке система выбирает места из каталога карты. У каждого места есть точные координаты, уникальный постоянный код и описание ориентира, различимого в 3D-мире и на карте. Допустимы сухие места, достижимые от старта с учётом уклонов и препятствий. Система соблюдает минимальное расстояние между КП и отступ от старта и финиша. Порядковые номера определяются последовательностью мест в текущей дистанции и сохраняются до конца попытки.

Фиксированный seed при тех же карте и настройках воспроизводит позиции и порядок КП. Без фиксированного seed старт и повтор создают новую дистанцию. Если безопасно разместить заданное число КП не удалось, система показывает ошибку загрузки и возвращается в меню.

  
Каждый КП обозначен бело-оранжевой призмой на стойке, электронной станцией отметки и читаемой табличкой с кодом места. Система проверяет взятие по порядковому номеру. Повторный вход во взятый КП не меняет счёт и проходит без звука (альтернативный поток S2-2а).

  
Вход в КП не по порядку — подсказка «не по порядку», звук ошибки, счётчик не меняется (исключение S2-E1).

  
КП 8 имеет код 100 и закреплён на тропе в 100 м от финиша по карте. После взятия всех КП таймер продолжает отсчёт, а HUD направляет игрока к финишу. Вход в финишную зону завершает активную попытку с любым числом взятых КП.

  
**Связи:** требует Ф2, Ф4. Включает Ф11. Расширяет Ф9 (extend).

  
**Ф8. Таймер дистанции**

  
**Связь:** Ф8.

  
**Актор:** система (по событию старта/финиша).

  
**Вход:** события старта, приостановки, продолжения, финиша и сброса сессии.

  
**Выход:** отображаемое время в HUD; итоговое время на экране финиша.

  
**Правила:** отсчёт начинается после успешной загрузки. В PAUSED время зафиксировано, при продолжении отсчёт возобновляется с накопленного значения. В FINISHED время зафиксировано для результата. Перезапуск и выход в меню сбрасывают таймер. Переключение карт по `M` и `G` сохраняет PLAYING и ход таймера.

  
**Связи:** управляется GameManager; отображается в HUD вместе с Ф5–Ф7.

  
**Ф9. Экран финиша**

  
**Связь:** Ф9.

  
**Актор:** Игрок (наблюдает).

  
**Вход:** итоговое время, список взятых/пропущенных КП и признак снятия.

  
**Выход:** экран с результатом и кнопками «Повторить попытку», «Главное меню» и «Выход».

  
**Правила:** экран показывается в состоянии FINISHED. Список КП и признак снятия берутся из результата `ScoreManager`. Если пропущен хотя бы один КП, экран показывает «Снят (неправильная отметка)».

  
**Связи:** включает Ф8 (итоговое время) и Ф10 (перезапуск). Срабатывает при входе в финишную зону во время активной попытки.

  
**Ф10. Пауза и перезапуск попытки**

  
**Связь:** Ф10.

  
**Актор:** Игрок.

  
**Вход:** `Esc` во время игры. На экране финиша доступна кнопка «Повторить попытку».

  
**Выход:** продолжение текущей попытки, загрузка новой попытки или возврат в главное меню без результата при выходе из паузы.

  
**Правила:** в PAUSED интерфейс принимает ввод, движение, обзор, взятие КП и финиш заблокированы. «Продолжить» или `Esc` возвращает в PLAYING с теми же позицией, КП и временем и восстанавливает захват курсора. «Начать заново» из паузы и «Повторить попытку» с финиша запускают общий переход через LOADING со сбросом времени, КП и HUD.

  
**Связи:** Ф7, Ф8 и Ф9. Новая попытка загружается по S1.

  
**Ф11. Звуковое сопровождение (Д)**

  
**Связь:** Ф11.

  
**Актор:** система.

  
**Вход:** события — успешная регистрация КП, ошибка порядка, финиш, шаги.

  
**Выход:** воспроизведение звука; при отсутствии звукового устройства — автоматическое отключение (НФТ 7.2).

  
**Правила:** звук не блокирует игровой процесс. Каждая успешная регистрация, включая восьмой КП, вызывает один короткий электронный сигнал по характеру отметки SPORTident. Повторный вход проходит без звука, при ошибке порядка звучит отдельный сигнал.

  
**Связи:** включается (include) в Ф7 и Ф9.

  
**Ф12. Экран «Управление» (Д)**

  
**Связь:** Ф12.

  
**Актор:** Игрок.

  
**Вход:** нажатие «Управление» в главном меню.

  
**Выход:** экран со списком клавиш (WASD, мышь, Shift, M, G, стрелки, Esc) и кнопкой «Назад».

  
**Правила:** доступен только из меню; возврат — в меню.

  
**Связи:** вызывается из Ф1.

**Ф14. Легенда КП (Д, включена в текущую версию)**

**Вход** — новая дистанция, переданная при загрузке попытки.

**Выход** — строки вида «1 · 31 · северный край ямы» рядом с экранной спортивной картой. Первая часть соответствует номеру круга, вторая — коду на табличке КП, третья описывает ориентир.

**Правила** — строки идут в порядке прохождения. Легенда видна вместе с картой по `M`, сохраняет масштаб при зуме карты и обновляется при перезапуске.

**Связи** — Ф6, Ф7, Ф10, сценарии S1 и S2.

  
**3\. Диаграмма вариантов использования.**

  
```mermaid
flowchart LR
    P[Игрок]
    subgraph Game[Orienteering33]
        UC1[Ф1. Открыть главное меню]
        UC2[Ф2/Ф3. Управлять персонажем и камерой]
        UC4[Ф4. Перемещаться по 3D-миру]
        UC5[Ф5. Смотреть компас]
        UC6[Ф6. Открывать и закрывать карту]
        UC7[Ф7. Взять контрольную точку]
        UC8[Ф8. Наблюдать таймер]
        UC9[Ф9. Просмотреть экран финиша]
        UC10[Ф10. Перезапустить попытку]
        UC11[Ф11. Звуковое сопровождение]
        UC12[Ф12. Открыть экран «Управление»]
    end
    P --> UC1 & UC2 & UC4 & UC5 & UC6 & UC7 & UC8 & UC9 & UC10 & UC12
    UC2 -.-> UC4
    UC7 -.-> UC11
    UC9 -.-> UC8 & UC10 & UC11
```

  
Рисунок 1. Диаграмма вариантов использования

  
**Пояснение:**
  
Единственный актор — **Игрок**.

  
Управление (Ф2/Ф3) включает перемещение по миру (Ф4) — без управления движение невозможно.

  
Вход в финишную зону открывает экран результата (Ф9). Отметки КП (Ф7) определяют, засчитана попытка или игрок снят.

  
Экран финиша включает просмотр таймера (Ф8) и перезапуск (Ф10).

  
Звук (Ф11) включается в Ф7 и Ф9.

  
**4\. Диаграммы последовательности.**

  
**4.1. Старт сессии (Ф1 → Ф4 → Ф8)**

  
**![](data:image/png;base64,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)**

  
Рисунок 2. Старт сессии

  
**4.2. Взятие КП (Ф7 → Ф8 → Ф11)**

  
```mermaid
sequenceDiagram
    actor P as Игрок
    participant CP as Checkpoint
    participant Main as Главная сцена
    participant SM as ScoreManager
    participant HUD as HUD
    participant Audio as AudioManager
    P->>CP: Входит в зону КП
    CP-->>Main: Событие входа через WorldManager
    Main->>SM: try_capture(cp_id)
    alt Ожидаемый КП
        SM-->>Main: checkpoint_captured
        Main->>CP: Показать отметку
        SM-->>HUD: progress_changed
        SM-->>Audio: Сигнал отметки
        opt Взяты все КП
            HUD-->>P: «К финишу»
        end
    else КП уже взят
        SM-->>Main: ALREADY
    else КП вне порядка
        SM-->>HUD: Подсказка о порядке
        SM-->>Audio: Сигнал ошибки
    end
```

  
Рисунок 3. Взятие КП

  
**4.3. Финиш и перезапуск (Ф9 → Ф10)**

  
```mermaid
sequenceDiagram
    actor P as Игрок
    participant WM as WorldManager
    participant Main as Главная сцена
    participant GM as GameManager
    participant TM as TimerService
    participant SM as ScoreManager
    participant UI as FinishScreen
    P->>WM: Входит в финишную зону
    WM-->>Main: finish_entered
    Main->>GM: finish_game()
    GM->>TM: stop()
    GM->>SM: build_results(elapsed_seconds)
    SM-->>GM: Время, статусы КП и признак снятия
    GM-->>Main: FINISHED
    Main->>UI: show_results(results)
    UI-->>P: Результат попытки
    alt «Повторить попытку»
        UI->>GM: restart_game()
        GM-->>Main: LOADING
    else «Главное меню»
        UI->>GM: return_to_menu()
    else «Выход»
        UI->>GM: quit_game()
    end
```

  
Рисунок 4. Финиш и перезапуск

  
**5\. Диаграммы деятельности.**

  
**5.1. Прохождение дистанции**

  
```mermaid
flowchart TD
    Start[Старт дистанции] --> Move[Движение с картой и компасом]
    Move --> Zone{В какую зону вошёл игрок?}
    Zone -->|КП| Taken{КП уже взят?}
    Taken -->|Да| Move
    Taken -->|Нет| Expected{Ожидаемый КП?}
    Expected -->|Да| Capture[Засчитать КП и подать сигнал]
    Expected -->|Нет| Hint[Показать подсказку и подать сигнал ошибки]
    Capture --> Move
    Hint --> Move
    Zone -->|Финиш| Stop[Остановить таймер и сформировать результат]
    Stop --> Complete{Все КП взяты?}
    Complete -->|Да| Valid[Показать результат]
    Complete -->|Нет| Removed["Показать «Снят (неправильная отметка)»"]
```

  
Рисунок 5. Прохождение дистанции

  
**5.2. Перезапуск попытки**

  
```mermaid
flowchart TD
    A["Пауза или экран финиша"] --> B["Начать заново / Повторить попытку"]
    B --> C["LOADING: сбросить время, КП и HUD"]
    C --> D{"Карта загружена?"}
    D -->|Да| E["Поставить игрока на старт и запустить таймер"]
    E --> F["PLAYING"]
    D -->|Нет| G["MENU: показать ошибку"]
```

  
Рисунок 6. Перезапуск попытки

  
**5.3. Выход за границы карты (НФТ 7.2)**

  
![](data:image/png;base64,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)

  
Рисунок 7. Выход за границы карты

  
**6\. Диаграммы состояний.**

  
**6.1. Игровая сессия**

  
```mermaid
stateDiagram-v2
    [*] --> MENU
    MENU --> LOADING: Начать игру
    LOADING --> MENU: Ошибка загрузки
    LOADING --> PLAYING: Карта загружена
    PLAYING --> PAUSED: Esc
    PAUSED --> PLAYING: Продолжить или Esc
    PAUSED --> LOADING: Начать заново
    PAUSED --> MENU: В главное меню
    PLAYING --> FINISHED: Игрок вошёл в зону финиша
    FINISHED --> LOADING: Повторить попытку
    FINISHED --> MENU: Главное меню
```

  
Рисунок 8. Игровая сессия

  
**6.2. Контрольный пункт**

  
**![](data:image/png;base64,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)**

  
Рисунок 9. Контрольный пункт

  
**6.3. Игрок (состояние движения)**

  
![](data:image/png;base64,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)

  
Рисунок 10. Игрок (состояние движения)

  
**7\. Текстовые сценарии работы.**

  
**S1 — «Запуск игры и старт дистанции»**
  
**Вариант использования:** Ф1, Ф4, Ф8.

  
**Актор:** Игрок.

  
**Предусловия:** приложение запущено, состояние MENU.

  
**Основной поток:**
  
Игрок нажимает «Играть».

  
Система загружает карту map\_01, выбирает восемь доступных мест у ориентиров и формирует дистанцию и легенду.

  
Игрок помещается на старт, камера привязывается.

  
Таймер запускается, состояние → PLAYING.

  
Игрок видит таймер, компас, счётчик КП и стартовую подсказку с клавишей `M`. Карта скрыта.

  
**Альтернативные потоки:**
  
1а. «Управление» → экран Ф12 → «Назад» → меню.

  
1б. «Выход» → приложение закрывается.

  
**Исключительные ситуации:**
  
E1. Карта не найдена → сообщение «Ошибка загрузки карты», возврат в MENU.

  
**Постусловия:** состояние PLAYING, таймер идёт.

  
**S2 — «Взятие контрольной точки»**
  
**Вариант использования:** Ф7, Ф8, Ф11.

  
**Актор:** Игрок.

  
**Предусловия:** состояние PLAYING.

  
**Основной поток:**
  
Игрок открывает карту клавишей `M`, находит номер ожидаемого КП, читает код и описание ориентира в легенде, сопоставляет ориентиры и рельеф с картой и выбирает направление по компасу. Таймер продолжает отсчёт. Игрок закрывает карту клавишей `M`, сверяет код на табличке и входит в зону КП (Area3D).

  
Система проверяет, что КП — ожидаемый следующий и ещё не взят.

  
КП помечается взятым, счётчик +1, обновляется HUD.

  
Один раз звучит короткий электронный сигнал успешной отметки, КП визуально вспыхивает.

  
Если взяты все КП дистанции, выполняется переход к S3.

  
**Альтернативные потоки:**
  
2а. КП уже взят → без звука и изменения счётчика.

  
**Исключительные ситуации:**
  
E1. КП не по порядку → подсказка, звук ошибки, счётчик не меняется.

  
**Постусловия:** счётчик увеличен, либо состояние не изменилось.

  
**S3 — «Финиш и просмотр результата»**
  
**Вариант использования:** Ф9, Ф10, Ф8.

  
**Актор:** Игрок.

  
**Предусловия:** состояние PLAYING.

  
**Основной поток:**
  
Игрок входит в финишную зону. Система останавливает таймер и фиксирует итоговое время.

  
Система формирует список взятых/пропущенных КП. Если есть пропущенные КП, система фиксирует снятие.

  
Показывает экран финиша со временем, списком КП и статусом «Снят (неправильная отметка)» при снятии.

  
«Повторить попытку» → сброс и новая сессия (S1).

  
**Альтернативные потоки:**
  
4а. «Главное меню» → MENU.

  
4б. «Выход» → закрытие приложения.

  
**Постусловия:** FINISHED при просмотре результата, новая попытка через LOADING или MENU.

  
**S4 — «Выход за границы карты»**
  
**Вариант использования:** Ф4.

  
**Актор:** Игрок.

  
**Предусловия:** PLAYING.

  
**Основной поток:**
  
Игрок движется к границе карты.

  
Система фиксирует выход за допустимую зону.

  
Движение блокируется, показывается подсказка «Вернитесь на карту».

  
Игрок возвращается — состояние сбрасывается.

  
**Исключительные ситуации:** нет (защита от падения — НФТ 7.2).

  
**Постусловия:** игрок внутри допустимой зоны.

  
**S5 — «Перезапуск попытки»**
  
**Вариант использования:** Ф10.

  
**Актор:** Игрок.

  
**Предусловия:** активная попытка (PLAYING) или завершённая попытка (FINISHED).

  
**Основной поток:**
  
В PLAYING игрок открывает паузу по `Esc`. Таймер останавливается, движение, обзор и зачёт КП блокируются, курсор освобождается.

  
Игрок нажимает «Начать заново» в паузе или «Повторить попытку» с финиша. Система переходит в LOADING, сбрасывает время, взятые КП и HUD.

  
После загрузки игрок появляется на старте, видит нулевой счёт и HUD с закрытой картой. Таймер новой попытки начинает отсчёт (S1).

  
**Альтернативные потоки:**
  
1а. «Продолжить» или `Esc` из PAUSED → PLAYING. Время снова идёт, захват курсора и управление камерой восстановлены.

1б. «В главное меню» из PAUSED → MENU. Текущая попытка сброшена без результата.

  
**Постусловия:** новая либо продолженная попытка в PLAYING или главное меню (MENU).

  
**S6 — «Открытие экрана „Управление“»**
  
**Вариант использования:** Ф12.

  
**Актор:** Игрок.

  
**Предусловия:** MENU.

  
**Основной поток:**
  
«Управление» → экран с клавишами, включая карты по `M` и `G` и паузу по `Esc`.

  
«Назад» → возврат в меню.

  
**Постусловия:** MENU.

  
**8\. Список открытых вопросов и предположений.**

| № | Неднозначность | Принятое решение | Обоснование |
|---------|---------|---------|---------|
| 1 | Число КП и размер карты | По умолчанию 8 КП, ~1×1 км | Число задаётся в настройках карты (Ф7, Ф4) |
| 2 | Можно ли брать КП не по порядку | Нет, строго последовательное взятие | Соответствует формулировке Ф7 в дизайн-документе |
| 3 | Что если игрок не взял все КП | Вход в финишную зону завершает попытку и фиксирует снятие | ScoreManager сравнивает число отметок с числом КП дистанции |
| 4 | Как отображаются пропущенные КП | В списке на экране финиша как «не взят» | Информативность (Ф9) |
| 5 | Как игрок понимает, где искать КП | По миникарте, компасу и ориентирам местности | Игрок самостоятельно определяет своё положение, как на спортивной дистанции |
| 6 | Спортивная карта | Основа и слой дистанции поворачиваются по стрелке компаса. На старте, КП и финише сохраняются привязка к местности и отметки взятия. Карта доступна по `M` и `G` | Карта, ориентированная по взгляду, позволяет сопоставлять наблюдаемые ориентиры с дистанцией (Ф4–Ф6) |
| 7 | Поведение при Alt+F4 во время игры | Приложение закрывается без диалога | НФТ 7.2 допускает это; игра короткая |
| 8 | Приоритеты звука (Ф11) и экрана «Управление» (Ф12) | В дизайн-документе — «Д», но реализуются, если останется время | На аналитике описаны как значимые для качества, но не блокируют готовность |

**9\. Таблица трассируемости требований.**

| ID | Требование (дизайн) | Функция/UC (аналитика) | Диаграмма/Сценарий | Компонент/класс | Тест | Раздел документации |
|---------|---------|---------|---------|---------|---------|---------|

| Ф1 | Главное меню | Открыть главное меню (UC1) | S1, S6; Use Case; State 6.1 | — | — | — |
| Ф2 | Управление персонажем | Управлять персонажем (UC2) | S1, S4; Sequence 4.1; State 6.3 | — | — | — |
| Ф3 | Камера от третьего лица | Управлять камерой (UC2) | S1; Sequence 4.1 | — | — | — |
| Ф4 | 3D-мир (одна карта) | Перемещаться по миру (UC4) | S1, S4; Activity 5.3 | — | — | — |
| Ф5 | Компас | Смотреть компас (UC5) | S2; Activity 5.1 | — | — | — |
| Ф6 | Миникарта | Открыть и закрыть миникарту (UC6) | S1, S2; Activity 5.1 | — | — | — |
| Ф7 | Контрольные точки | Взять КП (UC7) | S2; Sequence 4.2; Activity 5.1; State 6.2 | — | — | — |
| Ф8 | Таймер дистанции | Наблюдать таймер (UC8) | S1, S3; Sequence 4.1, 4.3; State 6.1 | — | — | — |
| Ф9 | Экран финиша | Просмотреть результат (UC9) | S3; Sequence 4.3; Activity 5.1 | — | — | — |
| Ф10 | Пауза и перезапуск попытки | Приостановить или перезапустить попытку (UC10) | S3, S5; Sequence 4.3; Activity 5.2; State 6.1 | — | — | — |
| Ф11 | Звуковое сопровождение (Д) | Звук в КП и финише (UC11) | S2, S3; Sequence 4.2 | — | — | — |
| Ф12 | Экран «Управление» (Д) | Открыть экран «Управление» (UC12) | S6 | — | — | — |

**10\. Журнал использования LLM за этап.**

| № | Задача для LLM | Что получено | Что использовано / переработано |
|---------|---------|---------|---------|

| 1 | Сформировать структуру Use Case для одиночной игры | Черновик с одним актором | Принято. Добавлены связи include/extend (звук как include), сверено с дизайн-документом (Ф1–Ф14). |
| 2 | Предложить состояния игровой сессии | Список MENU / PLAYING / FINISHED | Дополнено LOADING и переходом через ошибку — как защита от сбоя (S1-E1). |
| 3 | Проверить сценарии на полноту (альтернативы и исключения) | Список пропущенных веток (повторный вход в КП, выход за границу, Alt+F4) | Добавлены в S2 (2а), S4, S3 (4б), а также в открытые вопросы (п. 7). |
| 4 | Сформировать открытые вопросы по неоднозначностям | 7 вопросов | Дополнено восьмым (приоритеты Д-функций), обоснования дописаны самостоятельно. |
