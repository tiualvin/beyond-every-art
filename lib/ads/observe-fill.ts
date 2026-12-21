// AdSense can retain a full-size, empty iframe to prevent reflow. Its
// explicit answer outranks dimensions. Only infer presentation when the tag
// is silent, and never count those guesses as a paid fill.
// https://support.google.com/adsense/answer/10762946
export type AdOutcome = 'filled' | 'unfilled' | 'optimized' | 'unknown'
export type AdSource = 'provider' | 'timeout' | 'error'

export function observeFill(
  unit: HTMLModElement,
  report: (outcome: AdOutcome, source: AdSource) => void,
  pushFailed = false,
) {
  const slot = unit.parentElement
  if (!slot) return () => {}
  let expired = pushFailed
  let last: AdOutcome | undefined

  function hasVisibleFrame() {
    return [...unit.querySelectorAll('iframe')].some((frame) => {
      if (!frame.clientWidth || !frame.clientHeight) return false
      const bounds = frame.getBoundingClientRect()
      return (
        bounds.width > 0 &&
        bounds.height > 0 &&
        getComputedStyle(frame).visibility === 'visible'
      )
    })
  }

  const read = () => {
    const status = unit.getAttribute('data-ad-status')
    const outcome =
      status === 'unfill-optimized'
        ? 'optimized'
        : status === 'filled' || status === 'unfilled'
          ? status
          : undefined

    // Before paint, withdraw our link as soon as Google takes the slot.
    // Unknown provider statuses also retain control. A blocked loader
    // can leave a zero-sized tracking frame but no answer at all.
    const house =
      status === 'unfilled' || (!status && expired && !hasVisibleFrame())
    slot.toggleAttribute('data-inline-house', house)
    const next = outcome ?? (expired || last ? 'unknown' : undefined)
    if (!next || next === last) return
    last = next
    report(next, outcome ? 'provider' : pushFailed ? 'error' : 'timeout')
  }

  const resize =
    typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(read)
  const watchFrames = () => {
    if (!resize) return
    resize.disconnect()
    for (const frame of unit.querySelectorAll('iframe')) resize.observe(frame)
  }
  const observer = new MutationObserver((records) => {
    if (records.some((record) => record.type === 'childList')) watchFrames()
    read()
  })
  observer.observe(unit, {
    attributes: true,
    attributeFilter: ['data-ad-status', 'style', 'class', 'hidden'],
    childList: true,
    subtree: true,
  })
  watchFrames()
  read()
  const timer = window.setTimeout(() => {
    expired = true
    read()
  }, 3000)
  return () => {
    window.clearTimeout(timer)
    observer.disconnect()
    resize?.disconnect()
    slot.removeAttribute('data-inline-house')
  }
}
