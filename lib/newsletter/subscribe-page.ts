const subscribePage = 'https://manage.kmail-lists.com/subscriptions/subscribe'
// Pin the public list ID verified as double opt-in. A pasted link to another
// list could otherwise enroll readers under that list's opt-in settings.
const masterListId = 'YkdPSk'

/** Only the two public IDs from a list's hosted subscribe page may reach readers. */
export function getNewsletterSubscribeUrl(): string | null {
  const value = process.env.KLAVIYO_SUBSCRIBE_PAGE_URL
  if (!value || !URL.canParse(value)) return null

  const url = new URL(value)
  const account = url.searchParams.get('a') ?? ''
  const list = url.searchParams.get('g') ?? ''
  if (
    url.origin + url.pathname.replace(/\/$/, '') !== subscribePage ||
    url.username ||
    url.password ||
    url.hash ||
    url.searchParams.size !== 2 ||
    !/^[A-Za-z0-9]{6}$/.test(account) ||
    list !== masterListId
  ) {
    return null
  }

  return `${subscribePage}?a=${account}&g=${list}`
}
