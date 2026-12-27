import { validAsin, type Marketplace } from './catalog'

// Required US program wording stays in English alongside the local notice.
export const amazonUSDisclosure =
  'As an Amazon Associate I earn from qualifying purchases.'

export interface Merchant {
  link(
    productCode: unknown,
    marketplace: Marketplace,
    trackingId?: string,
  ): string | null
}

export function validUsTag(tag: unknown): tag is string {
  return (
    typeof tag === 'string' &&
    tag.length <= 64 &&
    /^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*-20$/.test(tag)
  )
}

export const amazon: Merchant = {
  link(asin, marketplace, tag) {
    if (marketplace !== 'US' || !validAsin(asin) || !validUsTag(tag))
      return null
    return `https://www.amazon.com/dp/${asin}/ref=nosim?tag=${tag}`
  },
}
