import Image from 'next/image'
import Link from 'next/link'
import { getAppBySlug } from '@/lib/content/queries'
import { storeLink } from '@/lib/app-pages/content'
import { gleam } from '@/lib/app-pages/gleam'
import { ArticleBody } from '../../(frontend)/components/body'
import { Outward } from '../outward'
import art from './poppies.webp'

export function Mark() {
  return (
    <svg width="44" height="44" viewBox="0 0 64 64" aria-hidden="true">
      <rect width="64" height="64" rx="16" fill="#a03929" />
      <g fill="#fff2d6">
        {Array.from({ length: 8 }, (_, i) => (
          <path
            key={i}
            transform={`rotate(${45 * i},32,32)`}
            d="M32 28 C12 3 48 1 32 28Z"
          />
        ))}
      </g>
      <circle cx="32" cy="32" r="5" fill="#ffc05e" />
    </svg>
  )
}

export async function GleamCover() {
  const listing = await getAppBySlug(gleam.slug)
  const url = storeLink(listing?.status, listing?.appStoreURL)
  const shots = listing?.screenshots.filter(
    ({ image, caption }) => image.alt || caption,
  )
  return (
    <>
      <div className="frame introduction">
        <div className="pitch">
          <p className="overline">Digital coloring for iPhone &amp; iPad</p>
          <h1>
            A little time
            <br />
            to <em>color.</em>
          </h1>
          <p>
            Gleam is a digital coloring book for quiet moments. Pick a shade,
            follow a line, and let the rest of the day fade away.
          </p>
          {url ? (
            <a className="store" href={url}>
              Download on the App Store <Outward />
            </a>
          ) : (
            <p className="availability">
              <svg
                width="24"
                height="25"
                viewBox="0 0 28 28"
                fill="none"
                stroke="currentColor"
                strokeWidth="1.7"
                aria-hidden="true"
              >
                <rect x="2" y="2" width="18" height="23" rx="3" />
                <rect
                  x="15"
                  y="10"
                  width="11"
                  height="16"
                  rx="2"
                  fill="var(--color-ink)"
                />
                <path d="M9 22h4m6 1h3" />
              </svg>
              Coming to the App Store
            </p>
          )}
          <a className="jump" href="#artwork">
            Explore the artwork <span aria-hidden="true">↓</span>
          </a>
        </div>
        <figure id="artwork">
          <Image
            priority
            src={art}
            alt="A butterfly among poppies, with the last blossom and curling leaves still in outline."
            sizes="(max-width: 760px) 92vw, (max-width: 1350px) 51vw, 680px"
          />
          <figcaption>
            <span>Poppy study</span>
            <fieldset>
              <legend>Try a color</legend>
              {['Vermilion', 'Marigold', 'Sage', 'Blue', 'Plum'].map(
                (name, i) => (
                  <label key={name}>
                    <input
                      type="radio"
                      aria-label={name}
                      title={name}
                      name="palette"
                      defaultChecked={i === 0}
                    />
                  </label>
                ),
              )}
            </fieldset>
          </figcaption>
        </figure>
      </div>
      <section className="studio">
        <div className="frame">
          <div>
            <p className="overline">A coloring exercise</p>
            <h2>Start with one petal.</h2>
          </div>
          <div>
            <p>
              Try a different shade in the poppy study above. Notice how a warm
              flower pulls your eye toward the center, and how a cooler one
              brings the leaves forward.
            </p>
            <p>
              When you color, leave a few edges untouched. The paper can be part
              of your palette, too.
            </p>
          </div>
        </div>
      </section>
      {listing && listing.body.kind !== 'empty' && (
        <section className="reading">
          <h2>Coloring in Gleam</h2>
          <ArticleBody body={listing.body} className="product-features" />
        </section>
      )}
      {shots?.length ? (
        <section className="frame gallery">
          <h2>Inside Gleam</h2>
          {shots.map(({ image, caption }) => (
            <figure key={image.url}>
              <Image
                src={image.url}
                width={image.width || 800}
                height={image.height || 1000}
                sizes="(max-width:760px) 90vw, 420px"
                alt={image.alt || caption}
              />
              <figcaption>{caption}</figcaption>
            </figure>
          ))}
        </section>
      ) : null}
      <div className="frame help">
        <h2>Questions about Gleam?</h2>
        <Link href="/gleam/support/">Visit support &amp; FAQ →</Link>
      </div>
    </>
  )
}
