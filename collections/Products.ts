import { APIError, type CollectionConfig } from 'payload'
import { editorsAndAdmins } from '../access/roles'
import { categories, marketplaces, validAsin } from '../lib/affiliates/catalog'
import { CONTENT_TAGS } from '../lib/cache/content'
import { purgeOnChange, purgeOnDelete } from '../lib/cache/purge'
import { DEFAULT_LOCALE, isLocale } from '../lib/i18n/locales'
import { recordMcpWrite } from '../lib/mcp/audit'

export const Products: CollectionConfig = {
  slug: 'products',
  admin: {
    group: 'Content',
    useAsTitle: 'internalName',
    listSearchableFields: ['internalName', 'title', 'brand', 'asin'],
    defaultColumns: [
      'internalName',
      'marketplace',
      'active',
      'approval',
      'lastVerified',
    ],
    description:
      'Changes apply to every placement. Verify the edition, rights and original copy before approving.',
  },
  access: {
    create: editorsAndAdmins,
    read: editorsAndAdmins,
    readVersions: editorsAndAdmins,
    update: editorsAndAdmins,
    delete: editorsAndAdmins,
  },
  versions: { maxPerDoc: 25 },
  hooks: {
    beforeOperation: [
      ({ operation, req }) => {
        if (operation !== 'create' && operation !== 'update') return
        // With fallback off Payload leaves the REST locale null, so even a
        // status-only PATCH can fail validation on existing localized copy.
        // At this point either a body or a query locale has already been read.
        req.locale ??= DEFAULT_LOCALE
        if (!isLocale(req.locale))
          throw new APIError('Choose a supported product language.', 400)
      },
    ],
    afterChange: [recordMcpWrite, purgeOnChange(CONTENT_TAGS.posts)],
    afterDelete: [purgeOnDelete(CONTENT_TAGS.posts)],
  },
  fields: [
    {
      name: 'internalName',
      type: 'text',
      required: true,
      unique: true,
      maxLength: 150,
    },
    {
      name: 'title',
      type: 'text',
      required: true,
      localized: true,
      maxLength: 180,
    },
    { name: 'brand', label: 'Author or brand', type: 'text', maxLength: 120 },
    {
      name: 'description',
      type: 'textarea',
      required: true,
      localized: true,
      maxLength: 400,
      admin: {
        description:
          'Original BEA commentary only. No Amazon copy, reviews, ratings, prices or availability claims.',
      },
    },
    {
      name: 'image',
      type: 'upload',
      relationTo: 'media',
      admin: {
        description:
          'Rights-cleared BEA imagery only. Never copy a merchant image.',
      },
    },
    {
      name: 'category',
      type: 'select',
      required: true,
      options: categories.map((value) => ({
        value,
        label: value[0].toUpperCase() + value.slice(1).replaceAll('-', ' '),
      })),
    },
    {
      name: 'merchant',
      type: 'select',
      required: true,
      options: [{ value: 'amazon', label: 'Amazon' }],
      defaultValue: 'amazon',
    },
    {
      name: 'marketplace',
      type: 'select',
      required: true,
      options: [...marketplaces],
      defaultValue: 'US',
      admin: { description: 'Only US offers can appear in articles.' },
    },
    {
      name: 'asin',
      label: 'Amazon ASIN',
      type: 'text',
      required: true,
      validate: (value: unknown) =>
        validAsin(value) || 'Enter ten uppercase letters or digits.',
    },
    {
      name: 'approval',
      type: 'select',
      required: true,
      defaultValue: 'draft',
      options: ['draft', 'approved'],
      admin: { position: 'sidebar' },
    },
    {
      name: 'active',
      type: 'checkbox',
      defaultValue: false,
      admin: { position: 'sidebar' },
    },
    { name: 'lastVerified', type: 'date', admin: { position: 'sidebar' } },
    {
      name: 'notes',
      label: 'Internal editorial notes',
      type: 'textarea',
      access: { read: ({ req }) => req.payloadAPI !== 'MCP' },
    },
  ],
}
