import { notFound } from 'next/navigation'
import { gleam } from '@/lib/app-pages/gleam'
import { sections } from '@/lib/app-pages/content'
import { ProductPage, productMetadata } from '../../product'
import { GleamCover, Mark } from '../cover'

export const dynamic = 'force-dynamic'
type Props = {
  params: Promise<{ section?: string[] }>
  searchParams: Promise<{ request?: string | string[] }>
}
async function resolve({ params }: Props) {
  const slug = (await params).section?.join('/') ?? ''
  const section = sections.find((name) => name === slug)
  if (section === undefined) notFound()
  return section
}

export async function generateMetadata(props: Props) {
  return productMetadata(gleam, await resolve(props))
}
export default async function Page(props: Props) {
  const { request } = await props.searchParams
  return (
    <ProductPage
      result={typeof request === 'string' ? request : undefined}
      app={gleam}
      section={await resolve(props)}
      icon={<Mark />}
      cover={<GleamCover />}
    />
  )
}
