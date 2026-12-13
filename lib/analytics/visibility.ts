// Browser-side slot visibility only. The provider owns creative measurement.
export function observeSlot(unit: Element, report: () => void) {
  if (typeof IntersectionObserver === 'undefined') return
  let timer: number | undefined
  let inView = false

  const update = () => {
    if (timer !== undefined) window.clearTimeout(timer)
    if (!inView || document.visibilityState !== 'visible') return
    timer = window.setTimeout(() => {
      if (
        document.visibilityState !== 'visible' ||
        !inView ||
        !unit.isConnected
      )
        return
      cleanup()
      report()
    }, 1000)
  }

  const observer = new IntersectionObserver(
    (entries) => {
      const last = entries[entries.length - 1]
      inView =
        last.intersectionRatio >= 0.5 &&
        last.boundingClientRect.width > 0 &&
        last.boundingClientRect.height > 0
      update()
    },
    { threshold: 0.5 },
  )
  function cleanup() {
    observer.disconnect()
    document.removeEventListener('visibilitychange', update)
    if (timer !== undefined) window.clearTimeout(timer)
  }
  observer.observe(unit)
  document.addEventListener('visibilitychange', update)
  return cleanup
}
