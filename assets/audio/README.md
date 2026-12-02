# Звуковые эффекты Ф11

`checkpoint.wav` — оригинальный сигнал, синтезированный для проекта. Один импульс длиной 125 мс с основным тоном 2,75 кГц имитирует характер писка электронной станции. Аудиозаписи SPORTident и сторонние сэмплы при синтезе не использовались.

`AudioManager` загружает сигнал из `res://assets/audio/checkpoint.wav` и воспроизводит его по сигналу `ScoreManager.checkpoint_captured`. Для замены достаточно сохранить по тому же пути короткий одиночный сигнал в WAV (моно, PCM 16 бит, 44,1 кГц, без зацикливания) и дать Godot переимпортировать файл. Для стороннего звука укажите здесь источник и лицензию, разрешающую использование и распространение в составе игры.

Звуки ошибки и финиша взяты из наборов Kenney по [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). Файлы переименованы, аудиоданные сохранены без изменений.

| Файл в проекте | Игровое событие | Исходный файл | Набор |
| --- | --- | --- | --- |
| `wrong_order.wav` | Нарушение порядка КП | `error_007.wav` | [Interface Sounds](https://kenney.nl/assets/interface-sounds), [копия в WAV](https://github.com/Calinou/kenney-interface-sounds) |
| `finish.ogg` | Завершение дистанции | `OGG/jingles_STEEL/jingles_STEEL00.ogg` | [Music Jingles](https://kenney.nl/assets/music-jingles), [архив автора на OpenGameArt](https://opengameart.org/content/85-short-music-jingles) |
