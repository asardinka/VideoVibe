# Как собрать компоненты VideoVibe

[Документация](README.md) · [Архитектура](architecture.md) · [Как предложить изменение](../CONTRIBUTING.md)

В этом репозитории можно собрать библиотеку доски, запустить пример интерфейса,
скомпилировать отдельные классы Android, проверить редактор сообщений и серверные
пакеты. Для этого хватит одного компьютера. Учётная запись VideoVibe, работающий
сервер и доступ к камере не нужны.

**Полная сборка VideoVibe из этого дерева пока невозможна.** Сетевое ядро,
SDK звонков и проекты упаковки приложений остаются закрытыми. В частности,
здесь нет точек входа полного сайта и сетевой службы. Архив **Source code**
на GitHub содержит то же дерево. Из него нельзя воспроизвести EXE, APK или
исполняемый файл сервера из выпуска.

Если цель — **провести звонок**, откройте [Web](https://videovibe.asard.ru/)
или возьмите готовое приложение на [странице загрузок](https://videovibe.asard.ru/downloads).
Если цель — **разместить VideoVibe у себя**, скачайте архив сервера Linux x64.
В нём уже есть Web-клиент, а данные сохраняются в локальной SQLite.
[Инструкция запуска и обновления](server.md) объясняет, как проверить архив,
запустить процесс от отдельного пользователя и сохранить данные. Для этого
варианта не нужны компиляторы и сборочная среда из разделов ниже.

## Выберите, что хотите изменить

| Задача | Что понадобится | Как проверить результат |
|---|---|---|
| [Чат, масштаб и движение указателя](#web) | Node.js 24 | 11 тестов на вымышленных примерах |
| [Серверные компоненты](#go) | Go 1.24 или новее | Пять пакетов собираются и проходят тесты |
| [Документ доски](#qt) | CMake 3.24+, Ninja, C++20, Qt 6.8 Core и Gui | Статическая библиотека и тест восстановления |
| [Чат, роли, окна поверх доски](#qml) | Тот же комплект, Qt Quick Controls, Qt Quick Test, `qmltestrunner` | Ещё три набора QML |
| [Состояние звонка Android](#android) | JDK 17 | Локальный тест Java без телефона |
| [Дополнительные классы и ресурсы Android](#android-sdk) | JDK 17, Android SDK Platform 35, Build Tools 35.0.0 | Классы Java и архив ресурсов |

Можно выбрать одну строку. Например, изменение сглаживания курсора проверяется
без Qt, а изменение уведомления Android — без развёртывания сервера. Это
сокращает время между правкой и проверкой. Полноценный звонок потребуется
для оценки качества звука, загрузки устройства и поведения при потере сети.

## Получите исходники

```sh
git clone https://github.com/asardinka/VideoVibe.git
cd VideoVibe
git rev-parse --short HEAD
```

Сохраните последнюю строку для отчёта об ошибке. Если работаете без Git,
скачайте **Code → Download ZIP**, распакуйте архив и откройте каталог с
`client`, `server` и `web`. Все следующие команды запускаются из этого
каталога. Установка инструментов и получение исходников могут потребовать
сети. Для проверок этого дерева с уже установленными комплектами сеть
больше не нужна.

Команды проверены на Windows x64 с Node.js 24.18.0, Go 1.26.7, CMake 4.4.3,
Ninja 1.13.2, MSVC 19.51, Qt 6.8.3 и JDK 17. Команды для оболочки Unix
приведены для пользователей Linux и macOS. Отдельная проверка этих сред
для этой версии не проводилась.

<a id="web"></a>
## 1. Браузерные компоненты

```sh
node --version
node --experimental-strip-types --test web/components.test.mjs
```

В конце ожидаются `pass 11` и `fail 0`. В [наборе тестов](../web/components.test.mjs)
есть примеры работы с выделением после эмодзи, пределом длины сообщения
и масштабом доски. Для запуска Node.js удаляет аннотации TypeScript.
Отдельной проверки типов эти команды не выполняют.

Если у вас установлен компилятор TypeScript и команда `tsc` доступна в
`PATH`, проверить типы всех четырёх файлов можно отдельно. Для этой проверки
использовался TypeScript 5.9.3. При успехе файлов JavaScript не создаётся.

```sh
tsc --strict --noEmit --target ES2022 --module NodeNext --allowImportingTsExtensions web/board/camera.ts web/board/smoothing.ts web/chat/format.ts web/chat/limits.ts
```

Для своей первой правки откройте [камеру доски](../web/board/camera.ts).
При увеличении масштаба точка рисунка под указателем должна оставаться
на прежнем месте экрана. Добавьте в тесты случай с указателем у края окна
и повторите команду. Если изменение касается только положения курсора,
изучите [сглаживание](../web/board/smoothing.ts). В нём шаг зависит от времени
между кадрами, поэтому тест можно повторить с разной частотой обновления.

Другие примеры собраны в [руководстве Web](../web/README.md).
`npm install` и запуск сервера разработки для этого каталога не требуются.

<a id="go"></a>
## 2. Серверные пакеты

```sh
go version
go -C server build ./...
go -C server test -count=1 ./...
go -C server vet ./...
```

Успешные `build` и `vet` обычно заканчиваются без вывода. `test` должен
показать `ok` для `auth`, `events`, `idgen`, `ratelimit` и `store`.
Ключ `-count=1` заставляет Go выполнить тесты заново. В [go.mod](../server/go.mod)
нет внешних зависимостей. Эти пакеты используются как библиотеки, поэтому
файл `videovibe` после `go build` не появится.

Для быстрой проверки одной правки достаточно одной команды.

```sh
go -C server test -count=1 -v ./internal/store
```

В [примере хранилища](../server/README.md) разобрана запись снимка доски и
чтение более поздних операций. Снимок позволяет при следующем открытии
применить только новые правки. Встроенные тесты обходятся без драйвера SQLite.
Для своего опыта с реальной БД создайте временную базу с выбранным драйвером.
Схема примера охватывает лишь часть данных. Не направляйте его на базу
работающей установки.

<a id="qt"></a>
## 3. Библиотека доски на C++ и Qt

Установите **настольный** комплект Qt 6.8 с Core и Gui. Для Windows нужен
совместимый с MSVC комплект x64 и средства разработки C++ для настольных
приложений, включая Windows SDK. Откройте **Developer PowerShell** для x64.
Проверьте, что `cl`, `cmake` и `ninja` доступны в этой оболочке.

В примере для Windows замените путь к Qt. Укажите папку комплекта, внутри
которой находятся `bin` и `lib/cmake/Qt6`. Папку `bin` добавляем к `PATH`
на время сеанса, чтобы тест нашёл библиотеки Qt при запуске.

```powershell
$env:QT_ROOT = 'C:/Qt/6.8.3/msvc2022_64'
$env:PATH = "$env:QT_ROOT/bin;" + $env:PATH
Get-Command cl, cmake, ninja
Test-Path "$env:QT_ROOT/lib/cmake/Qt6/Qt6Config.cmake"
cmake -S client -B build/basic -G Ninja "-DCMAKE_PREFIX_PATH=$env:QT_ROOT" -DCMAKE_BUILD_TYPE=Release
cmake --build build/basic --parallel 2
ctest --test-dir build/basic --output-on-failure
```

Для Linux с GCC или macOS с Clang выберите свой настольный комплект Qt.
Пример использует путь для Linux. На macOS замените его на путь к комплекту
для macOS.

```sh
export QT_ROOT="$HOME/Qt/6.8.3/gcc_64"
export PATH="$QT_ROOT/bin:$PATH"
cmake -S client -B build/basic -G Ninja -DCMAKE_PREFIX_PATH="$QT_ROOT" -DCMAKE_BUILD_TYPE=Release
cmake --build build/basic --parallel 2
ctest --test-dir build/basic --output-on-failure
```

Ожидается **1 из 1** — `checkpoint_restore`. В `build/basic` появится
`videovibe_components.lib` на Windows или `libvideovibe_components.a`
на Unix. На Windows в библиотеку также входит код рамки окна.
[Тест документа](../client/tests/document_test.cpp) показывает, как создать
штрих, сохранить состояние и проверить его восстановление.

Сборка ограничена двумя параллельными заданиями, чтобы сократить пиковое
потребление памяти. Если памяти мало, задайте `--parallel 1`. После изменения
кода повторите последние две команды. Для перехода на другой компилятор или
комплект Qt укажите новый каталог после `-B` и используйте его же в `--build`
и `--test-dir`.

<a id="qml"></a>
## 4. Интерфейс и полный набор автономных проверок

В том же комплекте Qt установите Qt Quick Controls, Qt Quick Test и инструменты
`qml` и `qmltestrunner`. Для всех пяти проверок нужен также JDK 17 с `java` и
`javac` в `PATH`. Сохраните настройки Qt из предыдущего раздела. Здесь
используется отдельный каталог сборки, чтобы наборы тестов не зависели от
сохранённых параметров CMake.

В PowerShell выполните команду настройки.

```powershell
cmake -S client -B build/all -G Ninja "-DCMAKE_PREFIX_PATH=$env:QT_ROOT" -DCMAKE_BUILD_TYPE=Release -DVIDEOVIBE_TEST_QML=ON -DVIDEOVIBE_TEST_JAVA=ON
```

В оболочке Unix используйте такую запись.

```sh
cmake -S client -B build/all -G Ninja -DCMAKE_PREFIX_PATH="$QT_ROOT" -DCMAKE_BUILD_TYPE=Release -DVIDEOVIBE_TEST_QML=ON -DVIDEOVIBE_TEST_JAVA=ON
```

Затем на любой из этих систем выполните две команды.

```sh
cmake --build build/all --parallel 2
ctest --test-dir build/all --output-on-failure
```

Ожидается **5 из 5**. К тесту документа добавятся `qml_access`,
`qml_boardfloat`, `qml_chat` и `notification_state`. Проверки Qt работают
без вывода окна на экран. Чтобы ограничиться тестами Qt, задайте
`-DVIDEOVIBE_TEST_JAVA=OFF` при настройке. Останутся четыре проверки.

Пример интерфейса с выбором ролей можно открыть в графическом сеансе.
Для того же стиля кнопок и полей, что и в тестах, задайте
`$env:QT_QUICK_CONTROLS_STYLE = 'Fusion'` в PowerShell или
`export QT_QUICK_CONTROLS_STYLE=Fusion` в оболочке Unix.

```sh
qml client/examples/RoomAccess.qml
```

В [примере](../client/examples/RoomAccess.qml) переключите участника, владельца
и администратора. Для владельца рядом со студией появится «Свободный вход»,
рядом с другой закрытой комнатой — «Нужен пароль». Права здесь вымышленные.
В настоящем звонке доступ подтверждает сервер.
[Описание окон и тестов](../client/README.md) поясняет, какие компоненты
нуждаются в объектах полного приложения.

<a id="android"></a>
## 5. Уведомления Android на компьютере

Если уже прошёл `notification_state`, этот раздел можно пропустить. Если
хотите менять только логику уведомления, достаточно JDK 17.
Тест проверяет [состояние звонка](../client/platform/android-client/src/ru/asard/videovibe/CallNotificationState.java).
В PowerShell подготовьте каталог и запустите класс.

```powershell
$lib = 'client/platform/android-client'
$pkg = "$lib/src/ru/asard/videovibe"
New-Item -ItemType Directory -Force -Path 'build/android/classes' | Out-Null
javac -encoding UTF-8 --release 11 -d build/android/classes "$pkg/CallNotificationState.java" client/tests/CallNotificationStateTest.java
java -cp build/android/classes ru.asard.videovibe.CallNotificationStateTest
```

В оболочке Unix замените первые три строки следующими, затем выполните те же
`javac` и `java`.

```sh
lib=client/platform/android-client
pkg="$lib/src/ru/asard/videovibe"
mkdir -p build/android/classes
```

Ожидается `CallNotificationState PASS`. Параметр `--release 11` задаёт
совместимость с версией Java, используемой компонентом. Саму компиляцию
можно выполнять JDK 17.

<a id="android-sdk"></a>
### Дополнительная проверка с Android SDK

Для проверки классов, которые обращаются к Android API, установите Android SDK
Platform 35 и Build Tools 35.0.0. Задайте `ANDROID_HOME` равным каталогу SDK.
Сохраните переменные `lib` и `pkg` из предыдущего раздела.

```powershell
javac -encoding UTF-8 --release 11 -cp "$env:ANDROID_HOME/platforms/android-35/android.jar" -d build/android/classes "$pkg/CallCues.java" "$pkg/ScreenProjectionService.java"
& "$env:ANDROID_HOME/build-tools/35.0.0/aapt2.exe" compile --dir "$lib/res" -o build/android/resources.zip
```

В оболочке Unix выполните аналогичные команды.

```sh
javac -encoding UTF-8 --release 11 -cp "$ANDROID_HOME/platforms/android-35/android.jar" -d build/android/classes "$pkg/CallCues.java" "$pkg/ScreenProjectionService.java"
"$ANDROID_HOME/build-tools/35.0.0/aapt2" compile --dir "$lib/res" -o build/android/resources.zip
```

Результат — классы `CallCues` и `ScreenProjectionService` в дереве
`build/android/classes` и архив `build/android/resources.zip`. Компилятор
может предупредить об устаревшем вызове в `ScreenProjectionService`.
Для `CallForegroundService` требуются `VideoVibeActivity` и генерируемый
класс ресурсов `R`. Их нет в этом дереве. Проверка системного уведомления,
свёрнутого приложения и захвата экрана требует [готового APK](client.md)
и устройства.

## Если что-то пошло не так

| Симптом | Что проверить |
|---|---|
| `ENOENT`, `go.mod file not found` или `client does not exist` | Вернитесь в каталог с `client`, `server` и `web`. Внутри отдельных подпапок относительные пути будут другими. |
| Node.js сообщает `bad option` или не распознаёт `.ts` | Проверьте `node --version`. Для примеров использован Node.js 24. |
| Go пытается получить другую версию компилятора | Сверьте `go version` с `server/go.mod`. Для полностью автономной работы выберите установленный Go 1.24+ и задайте `GOTOOLCHAIN=local` в окружении. |
| CMake не видит Qt6 или `qmltestrunner` | Проверьте `Qt6Config.cmake` и содержимое `bin` выбранного комплекта. Для тестов нужен настольный Qt той же архитектуры, что и компилятор. |
| Тест не находит DLL Qt | Запустите CTest в том же окне, где путь `QT_ROOT/bin` добавлен в `PATH`. |
| CTest видит только один тест | Включите обе опции раздела 4. Проверьте `BUILD_TESTING=ON` и используйте каталог `build/all`. При кросс-компиляции настольные тесты пропускаются. |
| `javac` не найден | Проверьте, что выбран JDK, и выполните `javac -version`. Для проверки с SDK дополнительно сверьте наличие `android-35/android.jar` в `platforms`. |

Если ошибка воспроизводится, укажите систему, версию инструмента, ревизию
Git и первую команду, завершившуюся ошибкой. Уберите из журнала имена
пользователей, токены и локальные пути. Подробнее в [правилах участия](../CONTRIBUTING.md).
