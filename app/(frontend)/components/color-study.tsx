import type { BodyNode } from '@/lib/content/body'
import type { Study } from '@/lib/content/color-studies'
import { studyLabels } from '@/lib/i18n/color-studies'
import type { Locale } from '@/lib/i18n/locales'

import { BodyImage } from './body-image'

// Rounded sRGB values. OKLCH rows respectively hold L/C, C/h and L/h
// fixed. All samples are in gamut, so no channel has to be clipped.
const ramps = {
  // L=.70 C=.11 h=25° + 45° per step.
  hue: [
    '#da827b',
    '#ca924c',
    '#9ca652',
    '#59b387',
    '#2cb2bf',
    '#67a3e0',
    '#a390dc',
    '#cc83b4',
  ],
  // L=.30 + .08 per step, C=.06 h=25°.
  lightness: [
    '#47211e',
    '#5e3532',
    '#764b47',
    '#8f615d',
    '#a87874',
    '#c1908c',
    '#dba9a4',
    '#f6c2bd',
  ],
  // L=.68 C=.028 per step h=25°.
  chroma: [
    '#989898',
    '#a99290',
    '#b98b87',
    '#c7847e',
    '#d57c75',
    '#e2726b',
    '#ee6761',
    '#fa5a57',
  ],
}

function Overlap({ ink = false }: { ink?: boolean }) {
  return (
    <svg className="study__disks" viewBox="0 0 260 224" aria-hidden="true">
      <rect width="260" height="224" fill={ink ? '#fff' : '#000'} />
      {[
        [93, 84],
        [167, 84],
        [130, 144],
      ].map(([cx, cy], i) => (
        <circle
          key={cx}
          cx={cx}
          cy={cy}
          r={61}
          fill={
            (ink
              ? ['#00ffff', '#ff00ff', '#ffff00']
              : ['#ff0000', '#00ff00', '#0000ff'])[i]
          }
          style={{ mixBlendMode: ink ? 'multiply' : 'screen' }}
        />
      ))}
    </svg>
  )
}

export function ColorStudy({
  study,
  locale,
  original,
}: {
  study: Study
  locale: Locale
  original?: BodyNode
}) {
  const t = studyLabels[locale]
  const copy = t[study]
  return (
    <figure className="study" data-study={study}>
      <div className="study__title">{copy.title}</div>
      <div role="img" aria-label={copy.alt}>
        {study === 'mixing' ? (
          <div className="study__pair">
            <div>
              <Overlap />
              <span>{t.mixing.light} · RGB</span>
            </div>
            <div>
              <Overlap ink />
              <span>{t.mixing.ink} · CMY</span>
            </div>
          </div>
        ) : study === 'contrast' ? (
          <>
            <div className="study__pair">
              <div className="study__surround">
                <span className="study__gray" />
              </div>
              <div className="study__surround">
                <span className="study__gray" />
              </div>
            </div>
            <div className="study__reference">
              <span className="study__gray" />
              sRGB #808080
            </div>
          </>
        ) : (
          (['hue', 'lightness', 'chroma'] as const).map((key) => (
            <div key={key} className="study__row">
              <span>{t.dimensions[key]}</span>
              <div className="study__ramp">
                {ramps[key].map((color) => (
                  <span key={color} style={{ backgroundColor: color }} />
                ))}
              </div>
            </div>
          ))
        )}
      </div>
      {'toggle' in copy && (
        <label className="study__switch">
          <input type="checkbox" />
          {copy.toggle}
        </label>
      )}
      {original && (
        <details className="study__original">
          <summary>{t.original}</summary>
          <BodyImage value={original.value} />
        </details>
      )}
      <figcaption>{copy.note}</figcaption>
    </figure>
  )
}
