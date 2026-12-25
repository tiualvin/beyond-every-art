import { en, type Dictionary } from '@/lib/i18n/dictionaries/en'

export function NewsletterHandoff({
  url,
  copy = en.subscribe,
}: {
  url: string
  copy?: Dictionary['subscribe']
}) {
  return (
    <>
      <p role="status">{copy.handoffBody}</p>
      <a className="button button--primary" href={url} rel="noreferrer">
        {copy.continueToKlaviyo}
      </a>
    </>
  )
}
