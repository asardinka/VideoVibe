# VideoVibe · компоненты для Windows и Android

[О проекте](../README.md) · [Сборка](../docs/build.md) · [Приложения](../docs/client.md)

Здесь можно запустить пример управления доступом, изменить интерфейс чата,
проверить поведение плавающего окна трансляции и собрать библиотеку для
работы с документом доски. Для примера и тестов не нужны сервер и аккаунт.

## Сравните права трёх участников

Установите настольный Qt 6.8 с Qt Quick Controls и инструментом `qml`.
В PowerShell укажите в `QT_ROOT` каталог комплекта Qt, в котором есть `bin`.
Откройте каталог `client` и выполните команды ниже.

```powershell
$env:PATH = "$env:QT_ROOT/bin;" + $env:PATH
$env:QT_QUICK_CONTROLS_STYLE = "Fusion"
qml examples/RoomAccess.qml
```

Выберите в списке роль и нажмите «Профиль». Проверьте, где появится
запрос пароля при входе.

| Роль | Студия | Команда | Общий зал |
|---|---|---|---|
| Участник | Нужен пароль | Нужен пароль | Свободно |
| Владелец студии | Свободно | Нужен пароль | Свободно |
| Администратор | Свободно | Свободно | Свободно |

[Пример](examples/RoomAccess.qml) использует вымышленные профили.
[Правило входа](ui/client/LobbyAccess.js) управляет запросом пароля в интерфейсе.
В работающем приложении доступ проверяет сервер. Роль администратора относится
к конкретной установке и сохраняет за каждой комнатой прежнего владельца.

## Соберите библиотеку и запустите проверки

Понадобятся CMake 3.24+, Ninja, компилятор C++20 и Qt 6.8 с Core и Gui.
Для всех проверок установите также Qt Quick Controls, Qt Quick Test,
`qmltestrunner` и JDK 17. На Windows откройте Developer PowerShell для MSVC x64
и используйте соответствующий комплект Qt. Проверено с Qt 6.8.3.

```powershell
$env:PATH = "$env:QT_ROOT/bin;" + $env:PATH
cmake -S . -B ../vv-build -G Ninja "-DCMAKE_PREFIX_PATH=$env:QT_ROOT" -DCMAKE_BUILD_TYPE=Release -DVIDEOVIBE_TEST_QML=ON -DVIDEOVIBE_TEST_JAVA=ON
cmake --build ../vv-build
ctest --test-dir ../vv-build --output-on-failure
```

При успехе CTest сообщит о пяти пройденных проверках. Для базовой сборки
в новом каталоге опустите оба параметра `-DVIDEOVIBE_TEST_…`. Останутся
библиотека `videovibe_components` и тест восстановления документа.

| Сценарий | Компонент | Проверка |
|---|---|---|
| Роли и профиль | [AccountDialog.qml](ui/client/AccountDialog.qml) | [Вход в комнату](tests/access/tst_RoomAccess.qml) |
| Сообщения | [RoomChat.qml](ui/client/RoomChat.qml) | [Чат](tests/chat/tst_RoomChat.qml) |
| Плавающее окно | [BoardFloatFrame.qml](ui/client/BoardFloatFrame.qml) | [Трансляция](tests/boardfloat/tst_stream.qml) и [движение](tests/boardfloat/tst_motion.qml) |
| Снимки доски | [board_document.h](ui/client/board_document.h) | [Контрольные точки, перемещение и удаление штриха](tests/document_test.cpp) |
| Уведомление Android | [CallNotificationState.java](platform/android-client/src/ru/asard/videovibe/CallNotificationState.java) | [Состояние звонка](tests/CallNotificationStateTest.java) |

## Границы сборки

На Windows в библиотеку входит также [системная рамка](ui/client/windows_frame.cpp).
Основные окна [компьютера](ui/client/LobbyWindow.qml) и
[телефона](ui/client/MobileLobbyWindow.qml) показывают компоновку полноценного
клиента. Для их запуска требуются модуль `VideoVibeClient`, объекты приложения
и ресурсы. Android-служба звонка использует `VideoVibeActivity` и созданный
при сборке класс `R`. Автономный тест Java проверяет переходы состояния
уведомления на компьютере.

Этот каталог не содержит SDK связи, установщика Windows и проекта
для выпуска APK. Пример и проверки работают с локальными данными.

[Как предложить изменение](../CONTRIBUTING.md) · [Руководство для авторов модулей](../docs/modules/README.md) · [Лицензия MIT](../LICENSE)
