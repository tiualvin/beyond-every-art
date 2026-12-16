// Keep the daily rotation independent of Library sorting, entitlements and
// future imports. These are the six original, bundled Dapple line drawings.
export const dailyPages = [
  'garden-anemones',
  'hillside-cottages',
  'olive-grove',
  'tea-for-two',
  'luna-moth',
  'coastal-walk',
] as const

export function pageForDay(now: Date) {
  // UTC is used only for arithmetic on the local calendar fields. A spring
  // or autumn clock change must still move the page exactly one place.
  const day =
    Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / 86400000
  const count = dailyPages.length
  return dailyPages[((day % count) + count) % count]
}

export function untilTomorrow(now: Date) {
  const midnight = new Date(
    now.getFullYear(),
    now.getMonth(),
    now.getDate() + 1,
  )
  return Math.max(1, midnight.getTime() - now.getTime())
}
