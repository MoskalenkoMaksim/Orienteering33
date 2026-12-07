# Экспорт Orienteering33 для Windows x64

Для сборки нужны редактор [Godot 4.7.2 Standard](https://godotengine.org/download/archive/4.7.2-stable/) и шаблоны экспорта той же версии. Установите их в редакторе через «Редактор → Управление шаблонами экспорта».

В корне проекта выполните команды в PowerShell. Если Godot отсутствует в `PATH`, подставьте путь к `Godot_v4.7.2-stable_win64_console.exe`.

```powershell
New-Item -ItemType Directory -Force build/windows | Out-Null
godot --headless --path . --import
godot --headless --path . --export-release "Windows Desktop" build/windows/Orienteering33.exe
```

Тот же пресет доступен в редакторе через «Проект → Экспорт → Windows Desktop». Игровые ресурсы, включая JSON дистанции, встроены в `Orienteering33.exe`. Для запуска достаточно скопировать этот файл на компьютер с Windows x64. Папка `build/` исключена из Git.
