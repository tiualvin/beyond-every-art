import type { Point, Stroke } from './model'

type ProjectStorage = {
  getItem(key: string): Promise<string | null>
  setItem(key: string, value: string): Promise<void>
}

const VERSION = 1
const HEX_COLOR = /^#(?:[a-f0-9]{3}|[a-f0-9]{4}|[a-f0-9]{6}|[a-f0-9]{8})$/i
// A stroke can leave the paper. Reject coordinates that could make a malformed
// document unreasonably expensive to draw.
const MAX_COORDINATE = 10_000

function projectKey(id: string) {
  return `dapple.project.${id}`
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function isInRange(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && value >= min && value <= max
}

function isPoint(value: unknown): value is Point {
  return (
    isRecord(value) &&
    isInRange(value.x, -MAX_COORDINATE, MAX_COORDINATE) &&
    isInRange(value.y, -MAX_COORDINATE, MAX_COORDINATE) &&
    (value.pressure === undefined || isInRange(value.pressure, 0, 1))
  )
}

function isStroke(value: unknown): value is Stroke {
  return (
    isRecord(value) &&
    typeof value.color === 'string' &&
    HEX_COLOR.test(value.color) &&
    isInRange(value.size, 0.01, 360) &&
    isInRange(value.opacity, 0, 1) &&
    Array.isArray(value.points) &&
    value.points.length > 0 &&
    value.points.every(isPoint)
  )
}

function decodeProject(raw: string | null): Stroke[] {
  if (raw === null) return []

  let project: unknown
  try {
    project = JSON.parse(raw)
  } catch {
    return []
  }

  if (
    !isRecord(project) ||
    project.version !== VERSION ||
    !Array.isArray(project.strokes)
  ) {
    return []
  }

  return project.strokes.filter(isStroke)
}

export function createProjectStore(storage: ProjectStorage) {
  const pending = new Map<string, Promise<void>>()

  function enqueue<Result>(id: string, run: () => Promise<Result>) {
    const result = (pending.get(id) ?? Promise.resolve()).then(run)
    const completed = result.then(removeQueue, removeQueue)
    pending.set(id, completed)

    function removeQueue() {
      if (pending.get(id) === completed) pending.delete(id)
    }

    return result
  }

  return {
    async load(ids: readonly string[]): Promise<Record<string, Stroke[]>> {
      const entries = await Promise.all(
        Array.from(new Set(ids), async (id) => {
          const raw = await enqueue(id, () => storage.getItem(projectKey(id)))
          return [id, decodeProject(raw)] as const
        }),
      )
      return Object.fromEntries(entries)
    },

    async save(id: string, strokes: Stroke[]): Promise<void> {
      // Capture the document before another gesture can modify it.
      const snapshot = JSON.stringify({ version: VERSION, strokes })
      return enqueue(id, () => storage.setItem(projectKey(id), snapshot))
    },
  }
}
