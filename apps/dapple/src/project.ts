import type { Point, Preferences, Project, Projects, Stroke } from './model'

type ProjectStorage = {
  getItem(key: string): Promise<string | null>
  setItem(key: string, value: string): Promise<void>
}

const VERSION = 2
const preferencesKey = 'dapple.preferences.v1'
const starters = ['flower-shop', 'pond-pals', 'bread-day', 'bakery-nap']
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
    (value.insideLines === undefined ||
      typeof value.insideLines === 'boolean') &&
    (value.brush === undefined ||
      (typeof value.brush === 'string' &&
        ['Pencil', 'Ink', 'Marker', 'Pastel', 'Wash'].includes(value.brush))) &&
    (value.erase === undefined || typeof value.erase === 'boolean') &&
    Array.isArray(value.points) &&
    value.points.length > 0 &&
    value.points.every(isPoint)
  )
}

function decodeProject(id: string, raw: string | null): Project {
  const empty = {
    strokes: [],
    finished: false,
    updatedAt: 0,
    starterColors: false,
  }
  if (raw === null) {
    // Only a never-saved page gets the bundled starter colors. Turning them
    // off, even on the last remaining page, must survive a restart.
    const order = starters.indexOf(id) + 1
    return { ...empty, starterColors: order > 0, updatedAt: order }
  }

  let project: unknown
  try {
    project = JSON.parse(raw)
  } catch {
    return empty
  }

  if (
    !isRecord(project) ||
    (project.version !== VERSION && project.version !== 1) ||
    !Array.isArray(project.strokes)
  ) {
    return empty
  }

  const strokes = project.strokes.filter(isStroke)
  return {
    strokes,
    finished: project.finished === true,
    starterColors: project.starterColors === true,
    updatedAt: isInRange(project.updatedAt, 0, Number.MAX_SAFE_INTEGER)
      ? project.updatedAt
      : strokes.length > 0
        ? starters.length + 1
        : 0,
  }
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
    async load(ids: readonly string[]): Promise<Projects> {
      const entries = await Promise.all(
        Array.from(new Set(ids), async (id) => {
          const raw = await enqueue(id, () => storage.getItem(projectKey(id)))
          return [id, decodeProject(id, raw)] as const
        }),
      )
      return Object.fromEntries(entries)
    },

    async save(id: string, project: Project): Promise<void> {
      // Capture the document before another gesture can modify it.
      const snapshot = JSON.stringify({ ...project, version: VERSION })
      return enqueue(id, () => storage.setItem(projectKey(id), snapshot))
    },

    loadPreferences() {
      return enqueue(preferencesKey, async () => {
        const raw = await storage.getItem(preferencesKey)
        const legacy =
          raw === null ? await storage.getItem('dapple.appearance.v1') : null
        return { raw, legacy }
      })
    },

    savePreferences(preferences: Preferences) {
      const snapshot = JSON.stringify(preferences)
      return enqueue(preferencesKey, () =>
        storage.setItem(preferencesKey, snapshot),
      )
    },
  }
}
