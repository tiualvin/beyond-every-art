# Editorial product recommendations

**Off by default.** A post can carry one or more `productRecommendation` blocks.
Use them when the book or material answers a question raised in the article.
An editor owns the choice, the copy, the edition and image rights. No merchant
API, widget, redirect, scraping, customer data or new service is involved.

## Set up and preview

1. Follow [database migrations](DATABASE_MIGRATIONS.md). Run `pnpm migrate:db`.
   The migration creates Products, translations, history, document locks and
   four opt-in MCP permissions. It changes no article bodies.
2. Leave `AFFILIATE_ENABLED=false` and `AMAZON_ASSOCIATES_TAG=` in the server
   environment. Neither value belongs in a client build argument. A public
   placement needs the literal string `true` and a valid US tracking ID.
3. On a disposable development database run `pnpm seed:dev`, then `pnpm dev`.
   Sign in as an editor or administrator. Open the draft posts whose slugs
   start with `bea-colour-study-` and end in `single`, `reading`, `materials`,
   `shop` or `carousel`.
   The ASINs are synthetic. Never publish these fixtures or run seeds on a
   production database.
4. Under **Content → Products**, create the catalog record. Choose an internal
   name, edition-specific ASIN (ten uppercase letters or digits), US marketplace,
   category and author or brand. Supply localized title and original description.
   Use only rights-cleared Media with appropriate alt text and credit. No
   Amazon imagery, merchant copy, customer reviews, ratings, price, stock,
   delivery, urgency or discount claims anywhere, including free text.
5. A human verifies the destination and edition, reviews every translation,
   notes rights and verification details internally, sets the verification
   date, approves the product and marks it active. Both switches are shared
   by all languages. A change to an approved record can go live immediately.
   Deactivate while revising if the change needs further review.
6. In the post body, insert **Product recommendation** between paragraphs.
   Choose a [variant](#choosing-a-variant), select distinct products and
   drag rows into reading order.
   The section heading and short commentary belong to this article's locale.
   Blank headings use the locale dictionary. Preview and Live Preview reuse
   BEA's authenticated draft route. Editors and admins see the layout with
   inert CTAs and no tracking, even with the flag off. Missing, inactive,
   unapproved, unsupported or untranslated products disappear. An empty block
   leaves no heading, disclosure or gap.
7. Check both narrow and wide layouts. Publish the post through normal review.
   Use the Lexical editor only. Do not paste HTML into a recommendation or
   replace a migrated article's legacy body to insert one. Review and convert
   that article separately before adding modules.

## Choosing a variant

The **Variant** selector is local to each block. Switching it keeps the
product relationships, section heading and commentary. To change a list
into a single item, leave one row before publishing. Existing articles
retain their current presentation. No automatic insertion or rotation runs.

| Variant                           | Products | When to use it                                                                   |
| --------------------------------- | -------- | -------------------------------------------------------------------------------- |
| Single recommendation (`single`)  | 1        | A short editorial aside with a text link. The default.                           |
| Recommended reading (`reading`)   | 1–3      | Books presented together for comparison.                                         |
| Materials and tools (`materials`) | 1–3      | A compact checklist with text links.                                             |
| Shop card (`shop`)                | 1        | One visual feature with a large image and a **Shop now** button.                 |
| Shop carousel (`carousel`)        | 1–3      | Two or three products side by side on desktop. A swipeable selection on a phone. |

Use a carousel after a paragraph that introduces the materials, leaving
the instructions in the article. Insert another block only where it helps
the reader. Use short descriptions and rights-cleared images with the
subject near the centre. Preview the crop on mobile and desktop. Portrait
images keep the full frame so readers can see the whole cover. A product
without imagery retains its title, copy and button. The numbered selectors
stand in for missing thumbnails.

At a viewport width of 44rem or more, all eligible products share one row
inside the reading column. The controls disappear and every product link is
keyboard accessible. On narrower screens one card is visible in full, with
an edge of the next card to suggest swiping. The final card shows the edge
of the previous one. Readers can swipe, choose a thumbnail, use the previous
and next controls or press Left, Right, Home or End. The title and position
are announced to assistive technology. The carousel never auto-advances.

With one eligible product the carousel becomes a static card. With scripting
disabled, mobile cards stack and wider screens keep the row. In print all
products appear without controls. Each **Shop now** button is a direct
sponsored Amazon link on the live site and an inert example in draft preview.

## Layout previews

These are authenticated draft previews with the feature off. The book and
paper study use an original illustration. The tools example uses text alone.
The watercolour still lifes are original AI-generated illustrations of
generic studio equipment, used only in development fixtures.

| Variant               | Mobile (390 × 844)                               | Desktop (1440 × 960)                               |
| --------------------- | ------------------------------------------------ | -------------------------------------------------- |
| Single recommendation | [Mobile](assets/affiliates/single-mobile.png)    | [Desktop](assets/affiliates/single-desktop.png)    |
| Recommended reading   | [Mobile](assets/affiliates/reading-mobile.png)   | [Desktop](assets/affiliates/reading-desktop.png)   |
| Materials and tools   | [Mobile](assets/affiliates/materials-mobile.png) | [Desktop](assets/affiliates/materials-desktop.png) |
| Shop card             | [Mobile](assets/affiliates/shop-mobile.png)      | [Desktop](assets/affiliates/shop-desktop.png)      |
| Shop carousel         | [Mobile](assets/affiliates/carousel-mobile.png)  | [Desktop](assets/affiliates/carousel-desktop.png)  |

Compare the first mobile slide above with the [brushes](assets/affiliates/carousel-slide-2.png)
and [mixing palette](assets/affiliates/carousel-slide-3.png) in the same article.

## Rendering and rollback

The Post editor stores ordered relationship IDs, with a stable block ID for
reporting. The dynamic route resolves all visible IDs in one fresh, projected
Local API read after the shared post cache, without locale fallback. The
resolver checks status again and ignores any embedded product metadata.
Product updates and deletes also invalidate the post cache tag. The next
request reflects edits everywhere. Already open tabs require a refresh.
A catalog read failure omits the modules and keeps the article. Restricted
teasers never resolve products. Pages, feeds, automatic excerpts, reading time,
sitemaps and editorial JSON-LD do not incorporate product copy or images.

Inline ad planning counts zero commercial words, never cuts inside modules
and skips both adjacent boundaries. Keep Auto ads off in the article body.
Product images reserve intrinsic space and use BEA media through Next Image.
The block ships no merchant JavaScript.

Disable a product by clearing Active, or turn off the entire feature with
`AFFILIATE_ENABLED=false` and restart the application with the changed
environment. Keep the additive schema and stored IDs. Rolling back the
migration would discard the catalog and its history.

## Local checks

Run `pnpm exec vitest run tests/affiliates` for link validation, rendering,
SEO, ad boundaries, consent and timing. The [browser suite](../e2e/README.md)
exercises live heading, order and variant changes, MCP permissions and the OAuth
consent form. Its CI server on loopback uses a synthetic US ID. It reads the
HTML of two local fixture articles before and after a catalog correction and
deactivation. A browser test intercepts all external requests while checking
keyboard navigation, the referring origin, popup isolation and analytics
before, during and after a consent grant. Use a disposable database.
The suite checks the desktop row, swipes starting on the exposed edge,
keyboard and thumbnail controls, reading without JavaScript, and individual
product impressions and clicks across viewport changes. The CI storage plugin
points to a dummy bucket, so the browser test serves the three studio images
from the corresponding local fixture files. For the additional opt-in
AdSense simulations follow [Advertising](ADVERTISING.md).

## US program review and activation checklist

Reviewed the US [Operating Agreement](https://affiliate-program.amazon.com/help/operating/agreement),
[Program Policies](https://affiliate-program.amazon.com/help/operating/policies),
[disclosure instructions](https://affiliate-program.amazon.com/help/node/topic/GPXFHVYZMTGPUMPE)
and [simple text link format](https://affiliate-program.amazon.com/help/node/topic/GP38PJ6EUR6PFBEC)
on 27 December 2026. This technical review cannot establish account approval,
rights or legal clearance. Recheck the applicable terms before activation.

- [ ] Confirm BEA and its public hostname are authorized in the US program,
      the agreement is current, and editorial, privacy and legal review is
      complete. Review each translation with a native speaker. Verify any
      region-specific disclosure or consent obligations.
- [ ] Check rights, ASIN, target edition and original copy. No incentives,
      self-purchases, tracking by individual, merchant-supplied reviews,
      manual price or availability data. Editorial review is essential for
      free text. No automatic classifier enforces these content decisions.
- [ ] Verify the compact note “We use affiliate links.” and the noneditable
      statement “As an Amazon Associate I earn from qualifying purchases.”
      Keep both visible without expanding a link or opening a tooltip.
      The first sentence shortens [9to5Mac’s wording](https://9to5mac.com/affiliate-disclosure/)
      to reflect BEA’s editorial selection. Every link also needs the
      visible “(paid link)” label.
      The US Participation Requirements, clause 6(w), require a clear
      destination even on a button. Keep **Amazon** beside **Shop now**
      and in its accessible name. Check this at narrow widths in every
      edition. Other editions include the localized disclosure plus the US
      statement.
- [ ] Supply the **issued** US tracking ID in `AMAZON_ASSOCIATES_TAG`.
      The builder accepts alphanumeric groups separated by hyphens ending in
      `-20` (up to 64 characters). Syntax checking cannot verify ownership.
      Confirm the link in Associates Central. The sole destination is
      `https://www.amazon.com/dp/{ASIN}/ref=nosim?tag={trackingId}`.
      Sponsored, nofollow and noopener apply. Strict origin when cross-origin
      preserves the referring site without sending article paths or queries.
- [ ] Verify the consent integration below, including denial and withdrawal,
      ad spacing, image loading, keyboard navigation and analytics deduplication.
- [ ] Only after owner approval set `AFFILIATE_ENABLED=true` in the intended
      runtime, restart, inspect a reviewed article and check the kill switch.
      No deployment or public activation is part of this change.

The catalog models US, UK, Germany, France, Canada, Australia and Spain
independently from language. Only US is implemented. Each future region
requires separate program approval, host, tracking configuration, product
identifiers, disclosure review and tests. Never reuse the US tag implicitly.
The merchant interface in `lib/affiliates/merchant.ts` supplies a direct link
to the resolver. Future Creators API search, licensed media, freshness and
metadata retrieval belong behind that boundary, leaving the article's product
IDs unchanged. No API credentials are needed today.

## Measurement

Follow [Analytics](ANALYTICS.md) for Consent Mode and the server-selected
GA4 or GTM tag. The recommendation additionally requires an affirmative
analytics signal. The bootstrap reflects unscoped `gtag('consent', 'update', …)`
commands that explicitly set `analytics_storage`. If the CMP updates GTM
internally instead, wire the following to the consent-aware first-party callback
or GTM consent listener on initial resolution, every return visit and every
change, including withdrawal. Use the effective analytics_storage decision,
never the presence of a tag or an unscoped default in the queue.

```js
function applyAnalyticsDecision(granted) {
  document.documentElement.dataset.analyticsConsent =
    granted === true ? 'granted' : 'denied'
}
```

Affiliate events require both a server-selected tag and an explicit grant.
Preview, denied and unknown states suppress them. The component sets no cookie
or persistent ID. Verify with a test property before rollout. Granting consent
while an item is in view starts a fresh timer. Withdrawal cancels it.
Test both tag modes separately.

| Event                          | Meaning                                                                                                                 |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------- |
| `affiliate_product_impression` | At least half of one item visible for one continuous second in a visible tab, once per product per block per page view. |
| `affiliate_product_click`      | A primary, keyboard or middle click on its merchant link. Navigation does not wait.                                     |

Both carry `product_id`, `product_category`, `merchant`, `marketplace`,
`article_id`, `article_slug`, `article_locale`, `block_variant`, `block_id` and
one-based `product_position` in the visible list. No product text, visitor
identity, tracking tag or target URL is included. Direct GA4 uses gtag.
For GTM, create Data Layer Variables for these ten keys, a Custom Event trigger
matching `^affiliate_product_(impression|click)$`, and one GA4 Event tag
using the Event name and mapping each variable. Require analytics consent.
Do not also synthesize these custom events from outbound-link triggers or
count enhanced-measurement outbound clicks in the same numerator.

Use `block_variant` to compare the five options in the table above. A
carousel counts only the individual slides meeting the visibility threshold.
On desktop all three products can qualify at once. On phones the sliver of
the adjacent card is below the 50% threshold. Resizing keeps the same IDs
and the same one-impression-per-placement rule.
Navigating the carousel never counts as an affiliate click. Returning to a
previously counted slide in the same page view adds no impression.

Register event-scoped custom dimensions before collecting reports. In GA4
Explorations use Event count split by event name and filter to the two names.
Use the same cohort, period and scope for both counts.

- **CTR** equals 100 × clicks / impressions. Leave undefined for zero views.
  Repeat clicks and fast clicks before one second can push this above 100%.
- **Articles** group by article ID, then locale and slug. **Products** group
  by product ID and look up titles in Payload.
- **Category and design** compare count and CTR by product category and block
  variant. **Placement** group by article, locale, block ID and position.
  Use an event export for high-cardinality IDs if GA4 groups them as “other”.
- **Sales and commissions** come only from Associates reports. Compare shipped
  items, returns and earnings by marketplace, date and issued tracking ID.
  Today a single US ID gives an aggregate. Later use distinct approved IDs for
  coarse editorial cohorts, never per person. Account for reporting delays
  and differing attribution windows. Clicks cannot establish purchases or
  reliably join visitors to orders.

## MCP

[Existing access checks](MCP_SERVER.md) apply. All new capabilities default
off. Grant only those needed to an editor or administrator. Product approval,
activation, updates and deletion remain in Payload.

- `findProducts` searches by title, internal name, ASIN or ID via the generated
  find tool. Internal notes are excluded from MCP.
- `draftProduct` proposes an inactive English US record with internalName,
  title, optional brand, original description, category and asin.
- `setProductRecommendation` takes articleId, products (ordered numeric IDs),
  variant, optional heading, commentary and locale. Append, place at the end
  of a named section with afterHeading, or replace by blockId. For a layout
  change via MCP, send the whole placement again, including any heading and
  commentary to keep. Use `shop` for one product and `carousel` for up to
  three. Only approved, active and translated offers qualify. Saves a post
  draft and returns its preview path. It refuses legacy-only bodies.
- `findProductArticles` takes productId, optional locale, drafts and page.
  Follow nextPage even when a page has no matches. It scans 50 post bodies
  at a time because Lexical stores IDs inside JSON. Default searches published
  versions, including scheduled posts. Set drafts to true for latest revisions.
