export const MAX_CHAT_TEXT_LENGTH = 65536

/** Stop at the limit without allocating an array for a large pasted message. */
export function chatTextTooLong(text: string): boolean {
  let count = 0
  for (const _character of text) if (++count > MAX_CHAT_TEXT_LENGTH) return true
  return false
}
