export const POINTER_CATCH_UP = 0.45
export const CAMERA_CATCH_UP = 0.16
const CATCH_UP = CAMERA_CATCH_UP

/**
 * Moves `from` toward `to`, framerate-independently.
 *
 * The exponent is what makes it independent: at a steady rate this is the plain
 * geometric approach, and on a slow frame it covers the ground those frames
 * would have. Without it the same code drifts visibly slower on a busy machine —
 * exactly where smoothness was already scarce.
 */
export function approach(from: number, to: number, dtMs: number, rate = CATCH_UP): number {
  if (!Number.isFinite(from)) return to
  const steps = Math.max(0, dtMs) / (1000 / 60)
  const t = 1 - Math.pow(1 - rate, steps)
  return from + (to - from) * t
}

export interface Smoothed {
  x: number
  y: number
}

/**
 * Keeps a rendered position per key, easing it toward whatever the latest
 * message said.
 *
 * A key that has not been seen before starts AT its target rather than sliding
 * in from wherever the last person was: an arrival should appear where it is,
 * not fly across the board.
 */
export class PointSmoother {
  private readonly current = new Map<string, Smoothed>()
  private last = 0

  /** Advances every tracked point toward its target and returns the result. */
  step(targets: Map<string, Smoothed>, now: number): Map<string, Smoothed> {
    const dt = this.last === 0 ? 16 : now - this.last
    this.last = now
    for (const [key, target] of targets) {
      const held = this.current.get(key)
      if (held === undefined) {
        this.current.set(key, { x: target.x, y: target.y })
        continue
      }
      held.x = approach(held.x, target.x, dt, POINTER_CATCH_UP)
      held.y = approach(held.y, target.y, dt, POINTER_CATCH_UP)
    }
    // Whoever stopped being reported stops being drawn; keeping them would leave
    // a pointer behind for somebody who has closed the board.
    for (const key of [...this.current.keys()]) {
      if (!targets.has(key)) this.current.delete(key)
    }
    return this.current
  }

  forget(key: string): void {
    this.current.delete(key)
  }

  clear(): void {
    this.current.clear()
    this.last = 0
  }
}

export interface ViewRect {
  x: number
  y: number
  w: number
  h: number
}

/**
 * Eases one view rectangle toward another.
 *
 * Used for following somebody: their view arrives in the same sparse steps as
 * their pointer, and a camera that jumped between them would be unwatchable in
 * a way a pointer merely looks odd.
 */
export function approachRect(from: ViewRect, to: ViewRect, dtMs: number, rate = CATCH_UP): ViewRect {
  return {
    x: approach(from.x, to.x, dtMs, rate),
    y: approach(from.y, to.y, dtMs, rate),
    // Size is eased too, or a zoom would snap while the pan glided.
    w: approach(from.w, to.w, dtMs, rate),
    h: approach(from.h, to.h, dtMs, rate),
  }
}
