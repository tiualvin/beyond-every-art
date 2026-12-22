import type { CollectionConfig } from 'payload'

import { adminOnly } from '../access/roles'
import { topics } from '../lib/app-pages/content'

const privateAccess = {
  create: adminOnly,
  read: adminOnly,
  update: adminOnly,
  delete: adminOnly,
}

// No public collection writes. Only the bounded server action accepts requests.
// No versions or trash so administrators can remove the full message.
export const AppRequests: CollectionConfig = {
  slug: 'app-requests',
  admin: {
    group: 'Apps',
    useAsTitle: 'topic',
    defaultColumns: ['app', 'topic', 'resolved', 'createdAt'],
    description:
      'Private inbox. Check daily, reply manually and delete according to the retention schedule.',
  },
  access: privateAccess,
  fields: [
    { name: 'app', type: 'text', required: true },
    { name: 'topic', type: 'select', options: [...topics], required: true },
    { name: 'email', type: 'email', required: true },
    {
      name: 'message',
      type: 'textarea',
      required: true,
      minLength: 10,
      maxLength: 3000,
    },
    { name: 'resolved', type: 'checkbox', defaultValue: false },
  ],
}

export const AppNotices: CollectionConfig = {
  slug: 'app-notices',
  admin: {
    group: 'Apps',
    useAsTitle: 'key',
    description:
      'Only publish approved, complete text. A published notice replaces the holding page immediately.',
  },
  access: { ...privateAccess, readVersions: adminOnly },
  versions: { drafts: true, maxPerDoc: 50 },
  fields: [
    {
      name: 'key',
      type: 'text',
      unique: true,
      required: true,
      admin: {
        description:
          'App slug followed by /privacy, /terms, /data-deletion or /licensing. Example: gleam/privacy.',
      },
    },
    { name: 'effective', type: 'date', required: true },
    {
      name: 'sections',
      type: 'array',
      required: true,
      minRows: 1,
      fields: [
        { name: 'heading', type: 'text', required: true },
        { name: 'body', type: 'textarea', required: true },
      ],
    },
    {
      name: 'approved',
      type: 'checkbox',
      label: 'Cleared for public release',
      defaultValue: false,
    },
  ],
}
