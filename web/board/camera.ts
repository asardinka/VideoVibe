// The camera: where we are looking on an infinite board, and how closely.
//
// One convention, applied everywhere: screen = (world - camera) * zoom. Tools
// work purely in world coordinates and never learn about zoom, which is what
// keeps "draw a line" from having to care whether the user is zoomed in.

export const WORLD_LIMIT = 8_000_000

export interface Rect {
  minX: number
  minY: number
  maxX: number
  maxY: number
}

export interface Camera {
  /** World coordinate at the top-left of the viewport. */
  x: number
  y: number
  /** Screen pixels per world unit. */
  zoom: number
}

/**
 * Zoom range. The bottom is far enough out to take in a very large board; the
 * top is where a single stroke fills the screen. Unbounded zoom is not a
 * feature — past these, floating point starts to show as jitter while panning,
 * because world coordinates get large relative to the precision left.
 */
export const MIN_ZOOM = 0.02
export const MAX_ZOOM = 32

export function makeCamera(x = 0, y = 0, zoom = 1): Camera {
  return { x, y, zoom }
}

export function clampZoom(zoom: number): number {
  return Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, zoom))
}

export function worldToScreenX(cam: Camera, wx: number): number {
  return (wx - cam.x) * cam.zoom
}

export function worldToScreenY(cam: Camera, wy: number): number {
  return (wy - cam.y) * cam.zoom
}

export function screenToWorldX(cam: Camera, sx: number): number {
  return sx / cam.zoom + cam.x
}

export function screenToWorldY(cam: Camera, sy: number): number {
  return sy / cam.zoom + cam.y
}

/**
 * The world rectangle currently on screen — the query the spatial index answers
 * every frame, and the only reason drawing cost depends on what is visible
 * rather than on how much has ever been drawn.
 */
export function visibleWorldRect(cam: Camera, viewW: number, viewH: number): Rect {
  return {
    minX: cam.x,
    minY: cam.y,
    maxX: cam.x + viewW / cam.zoom,
    maxY: cam.y + viewH / cam.zoom,
  }
}

/**
 * zoomAt scales around a fixed point on screen, so whatever is under the cursor
 * stays under the cursor. Zooming around the viewport's corner instead — which
 * is what scaling without this correction does — sends the thing you were
 * looking at off the edge, and the board feels like it is fighting you.
 */
export function zoomAt(cam: Camera, sx: number, sy: number, factor: number): Camera {
  const zoom = clampZoom(cam.zoom * factor)
  if (zoom === cam.zoom) return cam
  // The world point under the cursor before the change must land on the same
  // screen point after it.
  const wx = screenToWorldX(cam, sx)
  const wy = screenToWorldY(cam, sy)
  return { x: wx - sx / zoom, y: wy - sy / zoom, zoom }
}

/** Drags the board by a screen-space delta. */
export function panBy(cam: Camera, dxScreen: number, dyScreen: number): Camera {
  return { x: cam.x - dxScreen / cam.zoom, y: cam.y - dyScreen / cam.zoom, zoom: cam.zoom }
}

/**
 * fitRect frames a world rectangle in the viewport, with a little margin so the
 * content does not touch the edges. Used by "fit to content" and by the board
 * thumbnail, which is just this at a tiny viewport size.
 */
export function fitRect(r: Rect, viewW: number, viewH: number, margin = 0.05): Camera {
  const w = Math.max(r.maxX - r.minX, 1e-6)
  const h = Math.max(r.maxY - r.minY, 1e-6)
  const zoom = clampZoom(Math.min(viewW / w, viewH / h) * (1 - margin))
  // Centre it: leftover screen space split evenly on both sides.
  const cx = (r.minX + r.maxX) / 2
  const cy = (r.minY + r.maxY) / 2
  return { x: cx - viewW / (2 * zoom), y: cy - viewH / (2 * zoom), zoom }
}

/**
 * clampCamera keeps the viewport inside the part of the board that can actually
 * be drawn on (see WORLD_LIMIT).
 *
 * Deliberately separate from panBy and zoomAt rather than folded into them:
 * those two hold exact invariants — a drag tracks the pointer, a zoom leaves the
 * point under the cursor still — and clamping inside them would quietly break
 * both near the edge, which is the hardest kind of bug to notice. The controller
 * applies this afterwards, where the one place it bites is visible.
 */
export function clampCamera(cam: Camera, viewW: number, viewH: number): Camera {
  const spanX = viewW / cam.zoom
  const spanY = viewH / cam.zoom
  // When the whole world fits on screen there is nothing to clamp against;
  // centring it instead would fight the user's own panning.
  const maxX = Math.max(-WORLD_LIMIT, WORLD_LIMIT - spanX)
  const maxY = Math.max(-WORLD_LIMIT, WORLD_LIMIT - spanY)
  const x = Math.min(maxX, Math.max(-WORLD_LIMIT, cam.x))
  const y = Math.min(maxY, Math.max(-WORLD_LIMIT, cam.y))
  return x === cam.x && y === cam.y ? cam : { x, y, zoom: cam.zoom }
}

export function screenExtent(cam: Camera, worldSize: number): number {
  return worldSize * cam.zoom
}
