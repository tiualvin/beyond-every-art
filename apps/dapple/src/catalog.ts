import type { Artwork } from './artwork'
import type { Project, Projects } from './model'

export type Sort = 'Recent' | 'Oldest' | 'A–Z'
export const difficulties = ['Easy', 'Medium', 'Hard'] as const
export type Difficulty = (typeof difficulties)[number]
export const levelFilters = ['All levels', ...difficulties] as const
export const filters = {
  Library: ['All', 'Cozy', 'Animals', 'Places'],
  Favorites: ['All pages', 'Unstarted', 'In progress'],
  Studio: ['In progress', 'Finished', 'Collections'],
} as const

export type Gallery = keyof typeof filters

export function isStarted(project: Project) {
  // The bundled colors are a starting point. Only a mark or an explicit
  // completion belongs to the colorist's Studio.
  return project.strokes.length > 0 || project.finished
}

export function continuePage(artworks: readonly Artwork[], projects: Projects) {
  return artworks
    .filter(({ id }) => isStarted(projects[id]) && !projects[id].finished)
    .sort((a, b) => projects[b.id].updatedAt - projects[a.id].updatedAt)[0]
}

function normalize(value: string) {
  return value.toLowerCase().replace(/[’']/g, '')
}

export function galleryPages(
  artworks: readonly Artwork[],
  projects: Projects,
  favorites: string[],
  tab: Gallery,
  filter: string,
  sort: Sort,
  query: string,
  byLevel = false,
) {
  const terms = normalize(query).split(/\s+/).filter(Boolean)
  const pages = artworks.filter((page) => {
    const { id, title, collection, category, description, keywords } = page
    const words = normalize(
      [
        title,
        collection,
        category,
        description,
        page.difficulty,
        ...keywords,
      ].join(' '),
    )
    if (!terms.every((term) => words.includes(term))) return false

    if (tab === 'Library') {
      if (byLevel) return filter === 'All levels' || page.difficulty === filter
      if (filter === 'All') return true
      if (filter === 'Cozy')
        return (
          category === 'Cozy' ||
          category === 'Still life' ||
          keywords.includes('cozy')
        )
      if (filter === 'Places')
        return category === 'Places' || category === 'Botanicals'
      return category === filter || keywords.includes(filter.toLowerCase())
    }
    if (tab === 'Favorites' && !favorites.includes(id)) return false
    const project = projects[id]
    if (filter === 'All pages') return true
    if (filter === 'Unstarted') return !isStarted(project)
    if (!isStarted(project)) return false
    if (filter === 'Finished') return project.finished
    return filter === 'Collections' || !project.finished
  })
  if (tab === 'Library') {
    if (byLevel)
      pages.sort(
        (a, b) =>
          difficulties.indexOf(a.difficulty) -
          difficulties.indexOf(b.difficulty),
      )
    return pages
  }

  // Favorites follow the date they were pinned, independent of drawing edits.
  function order(page: Artwork) {
    return tab === 'Favorites'
      ? -favorites.indexOf(page.id)
      : projects[page.id].updatedAt
  }

  return pages.sort((a, b) => {
    if (sort === 'A–Z') return a.title.localeCompare(b.title)
    return sort === 'Recent' ? order(b) - order(a) : order(a) - order(b)
  })
}
