import type { MCPPluginConfig } from '@payloadcms/plugin-mcp'
import type { PayloadRequest } from 'payload'
import { z } from 'zod'

import {
  LOCALE_WORK_REASONS,
  LOCALE_WORK_STATUSES,
  readLocaleWorkQueue,
} from '../i18n/locale-work-queue'
import { LOCALE_CODES } from '../i18n/locales'

type McpTool = NonNullable<NonNullable<MCPPluginConfig['mcp']>['tools']>[number]

const parameters = {
  locale: z
    .enum(LOCALE_CODES)
    .optional()
    .describe('Edition to list. Omit for all editions.'),
  status: z
    .enum(LOCALE_WORK_STATUSES)
    .optional()
    .describe('Current publication status of the edition.'),
  reason: z
    .enum(LOCALE_WORK_REASONS)
    .optional()
    .describe('Review reason that a locale row must have.'),
  page: z
    .number()
    .int()
    .positive()
    .optional()
    .describe('One-based page of matching locale rows. Defaults to 1.'),
  limit: z
    .number()
    .int()
    .min(1)
    .max(100)
    .optional()
    .describe('Maximum locale rows per page. Defaults to 25.'),
}
const inputSchema = z.object(parameters)

export const localeWorkQueueTool: McpTool = {
  name: 'localeWorkQueue',
  description:
    'Read the Payload Locale Work Queue. Lists article editions by stable post ID, ' +
    'live status, unpublished drafts, English source revisions and fields needing ' +
    'review. Reports shared cover changes once per article and flags ' +
    'editions that need localized cover alt text.',
  defaultEnabled: false,
  annotations: {
    readOnlyHint: true,
    openWorldHint: false,
    destructiveHint: false,
  },
  parameters,
  handler: async (args: Record<string, unknown>, req: PayloadRequest) => {
    if (!req.user) {
      throw new Error('An authenticated MCP credential is required.')
    }
    const filters = inputSchema.parse(args)
    const queue = await readLocaleWorkQueue(req.payload, {
      ...filters,
      user: req.user,
    })
    return { content: [{ type: 'text', text: JSON.stringify(queue) }] }
  },
}
