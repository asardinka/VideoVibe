import assert from 'node:assert/strict'
import { test } from 'node:test'
import { formatSelection } from './chat/format.ts'
import { MAX_CHAT_TEXT_LENGTH, chatTextTooLong } from './chat/limits.ts'
import {
  MAX_ZOOM, MIN_ZOOM, WORLD_LIMIT, clampCamera, fitRect, makeCamera, panBy,
  screenToWorldX, screenToWorldY, visibleWorldRect, worldToScreenX, worldToScreenY, zoomAt,
} from './board/camera.ts'
import { PointSmoother, approach, approachRect } from './board/smoothing.ts'

function close(actual, expected) {
  assert.ok(Math.abs(actual - expected) < 1e-8, 'Expected ' + expected + ', got ' + actual)
}

function toggle(result, kind) {
  return formatSelection(result.text, result.start, result.end, kind)
}

test('Выделение после эмодзи совпадает с позициями в textarea', () => {
  const draft = { text: '✏️ Рисуем вместе', start: 3, end: 9 }
  const bold = toggle(draft, 'bold')
  assert.equal(bold.text, '✏️ **Рисуем** вместе')
  assert.equal(bold.text.slice(bold.start, bold.end), 'Рисуем')
  assert.deepEqual(toggle(bold, 'bold'), draft)
})

test('У списка задач сохраняются соседние строки', () => {
  const source = 'План\nЧертёж\nРасчёт\nИтог'
  const tasks = formatSelection(source, 5, source.indexOf('Итог'), 'task')
  assert.equal(tasks.text, 'План\n- [ ] Чертёж\n- [ ] Расчёт\nИтог')
  assert.equal(toggle(tasks, 'task').text, source)
})

test('Вставка ссылки подготавливает поле для адреса', () => {
  const result = formatSelection('Доска', 0, 5, 'link')
  assert.equal(result.text, '[Доска](https://)')
  assert.equal(result.text.slice(result.start, result.end), 'https://')
})

test('Вложенные обратные кавычки остаются частью текста', () => {
  const source = '```js\nx\n```'
  const block = formatSelection(source, 0, source.length, 'block')
  assert.equal(block.text, '````\n' + source + '\n````')
  assert.equal(block.text.slice(block.start, block.end), source)
  const inline = formatSelection('x`y', 0, 3, 'inline')
  assert.equal(inline.text, '``x`y``')
  assert.equal(toggle(inline, 'inline').text, 'x`y')
})

test('Лимит сообщения считает кодовые точки Unicode', () => {
  const full = '🟢'.repeat(MAX_CHAT_TEXT_LENGTH)
  assert.equal(chatTextTooLong(full), false)
  assert.equal(chatTextTooLong(full + 'я'), true)
})

test('Увеличение и уменьшение оставляют выбранную точку под курсором', () => {
  const initial = makeCamera(-80, 310, 2)
  const x = screenToWorldX(initial, 320)
  const y = screenToWorldY(initial, 180)
  for (const factor of [0.001, 0.5, 1, 2, 1000]) {
    const next = zoomAt(initial, 320, 180, factor)
    assert.ok(next.zoom >= MIN_ZOOM && next.zoom <= MAX_ZOOM)
    close(worldToScreenX(next, x), 320)
    close(worldToScreenY(next, y), 180)
  }
})

test('Перемещение измеряется в пикселях экрана с учётом масштаба', () => {
  const moved = panBy(makeCamera(100, 200, 2), 80, -40)
  assert.deepEqual(moved, { x: 60, y: 220, zoom: 2 })
  assert.deepEqual(visibleWorldRect(moved, 640, 480), { minX: 60, minY: 220, maxX: 380, maxY: 460 })
})

test('Рисунок целиком помещается в центр области просмотра', () => {
  const bounds = { minX: 10, minY: 20, maxX: 110, maxY: 220 }
  const cam = fitRect(bounds, 800, 600)
  close(worldToScreenX(cam, 60), 400)
  close(worldToScreenY(cam, 120), 300)
  assert.ok(worldToScreenX(cam, bounds.minX) > 0)
  assert.ok(worldToScreenY(cam, bounds.maxY) < 600)
})

test('Камера останавливается у границы доски', () => {
  const cam = clampCamera(makeCamera(-2 * WORLD_LIMIT, 2 * WORLD_LIMIT, 2), 800, 600)
  assert.equal(cam.x, -WORLD_LIMIT)
  assert.equal(cam.y, WORLD_LIMIT - 300)
})

test('Два коротких кадра дают такое же перемещение, как один длинный', () => {
  close(approach(approach(0, 100, 8), 100, 8), approach(0, 100, 16))
  const start = { x: 0, y: 0, w: 800, h: 600 }
  const target = { x: 200, y: 150, w: 400, h: 300 }
  const frame = approachRect(start, target, 16)
  close(frame.x + frame.w / 2, 400)
  close(frame.y + frame.h / 2, 300)
})

test('Курсор появляется сразу, движется плавно и уходит без следа', () => {
  const points = new PointSmoother()
  const targets = new Map([['A', { x: 0, y: 20 }]])
  assert.deepEqual(points.step(targets, 100).get('A'), { x: 0, y: 20 })
  targets.set('A', { x: 100, y: 20 })
  const { x } = points.step(targets, 116).get('A')
  assert.ok(x > 0 && x < 100)
  assert.equal(points.step(new Map(), 132).size, 0)
  assert.equal(points.step(targets, 148).get('A').x, 100)
})
