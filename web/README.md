# Браузерные компоненты VideoVibe

[О проекте](../README.md) · [Сборка](../docs/build.md) · [Веб-клиент](../docs/client.md)

Здесь собраны две части браузерного клиента на TypeScript. Редактор чата
форматирует выделенный фрагмент сообщения. Доска переводит координаты между
холстом и экраном, меняет масштаб и сглаживает движение курсоров.

## Быстрый запуск

Достаточно Node.js 24. Из корня репозитория выполните обе команды.

```sh
cd web
node --experimental-strip-types --test components.test.mjs
```

В [тестах](components.test.mjs) есть готовые примеры для всех четырёх файлов.
Тесты запускаются без установки пакетов и без доступа к сети. Node.js убирает
аннотации типов перед выполнением. Для проверки самих типов нужен TypeScript.

## Как отформатировать сообщение

[formatSelection](chat/format.ts) принимает текст, начало и конец выделения и
вид форматирования. Позиции совместимы с `selectionStart` и `selectionEnd`
элемента `textarea`. Конец выделения в него не входит.

```ts
import { formatSelection } from './chat/format.ts'

const draft = formatSelection('Рисуем вместе', 0, 6, 'bold')
// draft.text  → '**Рисуем** вместе'
// draft.start → 2
// draft.end   → 8
```

Повторный вызов `formatSelection(draft.text, draft.start, draft.end, 'bold')`
снимет выделение жирным. Для цитат используйте `quote`, для списков задач
`task`, для спойлеров `spoiler`. Функция возвращает текст с разметкой.
[chatTextTooLong](chat/limits.ts) проверяет длину в кодовых точках Unicode.
Эмодзи 🟢 занимает две позиции в поле ввода и одну в счётчике длины.

## Как приблизить доску

В [camera.ts](board/camera.ts) координаты `x` и `y` задают левый верхний
угол видимой области на доске. Масштаб `zoom` равен числу пикселей на одну
единицу доски. Для экрана 800 × 600 увеличим масштаб вдвое вокруг центра.

```ts
import { makeCamera, zoomAt, visibleWorldRect } from './board/camera.ts'

const initial = makeCamera()
const next = zoomAt(initial, 400, 300, 2)
const area = visibleWorldRect(next, 800, 600)
// area → { minX: 200, minY: 150, maxX: 600, maxY: 450 }
```

Вместо центра можно передать положение указателя. Для перемещения используйте
`panBy`, для показа рисунка целиком `fitRect`. В [smoothing.ts](board/smoothing.ts)
функция `approachRect` принимает длительность кадра в миллисекундах, а метод
`PointSmoother.step` принимает время кадра, например из `requestAnimationFrame`.
