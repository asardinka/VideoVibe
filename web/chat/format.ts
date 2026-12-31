const marks = { bold: '**', italic: '_', strike: '~~', underline: '++', inline: '`', spoiler: '||' }
const linePrefixes = { quote: '> ', bullet: '- ', task: '- [ ] ', heading: '## ' }

export type Format = keyof typeof marks | keyof typeof linePrefixes | 'link' | 'block'

export function formatSelection(text: string, start: number, end: number, kind: Format) {
  const splice = (left: number, right: number, value: string, from: number, to: number) => ({
    text: text.slice(0, left) + value + text.slice(right), start: left + from, end: left + to,
  })
  if (kind in linePrefixes) {
    if (end > start && text[end - 1] === '\n') end--
    const prefix = linePrefixes[kind as keyof typeof linePrefixes]
    const left = text.slice(0, start).lastIndexOf('\n') + 1
    const lines = text.slice(left, end).split('\n')
    const remove = lines.every(line => line.startsWith(prefix))
    const result = lines.map(line => remove ? line.slice(prefix.length) : prefix + line).join('\n')
    const offset = start - left + (remove ? -prefix.length : prefix.length)
    return splice(left, end, result, Math.max(offset, 0), result.length)
  }
  if (kind !== 'block') {
    while (start < end && /\s/u.test(text[start])) start++
    while (end > start && /\s/u.test(text[end - 1])) end--
  }
  const value = text.slice(start, end)
  if (kind === 'link') {
    const label = value.replace(/[\[\]\\]/g, '\\$&')
    const url = /^https?:\/\/[^\s()]+$/i.test(value) ? value : 'https://'
    const result = '[' + label + '](' + url + ')'
    return value && url !== value
      ? splice(start, end, result, label.length + 3, result.length - 1)
      : splice(start, end, result, 1, label.length + 1)
  }
  if (kind === 'block') {
    let length = 3
    for (const match of value.matchAll(/\x60+/g)) length = Math.max(length, match[0].length + 1)
    const fence = '`'.repeat(length)
    const before = (start && text[start - 1] !== '\n' ? '\n' : '') + fence + '\n'
    const after = '\n' + fence + (end < text.length && text[end] !== '\n' ? '\n' : '')
    return splice(start, end, before + value + after, before.length, before.length + value.length)
  }
  let mark = marks[kind as keyof typeof marks]
  if (kind === 'italic') {
    const word = /[\p{L}\p{N}]/u
    if (word.test(text[start - 1] ?? '') || word.test(text[end] ?? '') ||
        (text[start - 1] === '*' && text[end] === '*' && text[start - 2] !== '*' && text[end + 1] !== '*')) {
      mark = '*'
    }
  }
  if (kind === 'inline') {
    for (const match of value.matchAll(/\x60+/g)) {
      if (match[0].length >= mark.length) mark = '`'.repeat(match[0].length + 1)
    }
    if (value.startsWith('`') || value.endsWith('`')) {
      const before = mark + ' ', after = ' ' + mark
      if (start >= before.length && text.slice(start - before.length, start) === before && text.startsWith(after, end)) {
        return splice(start - before.length, end + after.length, value, 0, value.length)
      }
      return splice(start, end, before + value + after, before.length, before.length + value.length)
    }
  }
  const n = mark.length
  if (start >= n && text.slice(start - n, start) === mark && text.slice(end, end + n) === mark) {
    return splice(start - n, end + n, value, 0, value.length)
  }
  return splice(start, end, mark + value + mark, n, value.length + n)
}
