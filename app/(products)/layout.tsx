import { Inter, Playfair_Display } from 'next/font/google'
import { DEFAULT_LOCALE } from '@/lib/i18n/locales'
import '../globals.css'
import './products.css'

const playfair = Playfair_Display({
  subsets: ['latin'],
  style: ['normal', 'italic'],
  display: 'swap',
  variable: '--font-playfair',
})
const inter = Inter({
  subsets: ['latin'],
  display: 'swap',
  variable: '--font-inter',
})
// Independent document keeps advertising, newsletter and tracking scripts off app support pages.
export default function ProductLayout({
  children,
}: {
  children: React.ReactNode
}) {
  return (
    <html
      lang={DEFAULT_LOCALE}
      className={`${playfair.variable} ${inter.variable}`}
    >
      <body className="product">{children}</body>
    </html>
  )
}
