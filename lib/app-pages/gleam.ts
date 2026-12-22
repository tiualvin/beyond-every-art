import type { Product, Article } from './content'

function articles(...pairs: [string, string][]): Article {
  return pairs.map(([heading, body]) => ({ heading, body }))
}

export const gleam: Product = {
  name: 'Gleam',
  slug: 'gleam',
  title: 'Gleam — Digital coloring for iPhone and iPad',
  description:
    'A digital coloring book for iPhone and iPad. Take a quiet moment to play with color, one small detail at a time.',
  faq: articles(
    [
      'How do I get started?',
      'Gleam is being prepared for iPhone and iPad. The download link will appear on the Gleam home page when the listing is available. If you have a test build, start with a small area of a drawing and try a single color before adding another.',
    ],
    [
      'How do brushes, colors and gestures work?',
      'Try a short stroke with one finger on the drawing. If the page moves instead, check which tool is selected. For help with a specific brush, color or zoom gesture, tell us the build number and whether you’re using a finger or Apple Pencil. Controls may differ between test builds.',
    ],
    [
      'How do I save or export a drawing?',
      'Before leaving a drawing, check for any save warnings. If your build offers a share sheet, choose Save Image or Save to Files when available and open the copy to check it. A flat image may not preserve editable strokes. Keep the original until you’re sure.',
    ],
    [
      'My artwork is missing. Can I recover it?',
      'Keep the app installed. Check the device you used and clear any filters in the library or studio if present. Note any recovery prompt before replacing a file. Check Files, Photos and their Recently Deleted folders for exported copies. Contact us before resetting anything. We may be unable to recover work stored only on your device.',
    ],
    [
      'Where is today’s coloring page?',
      'Daily pages haven’t been confirmed for release. If you see a daily selection in a test build that appears stuck, check Settings → General → Date & Time and tell us the page title, date and time zone.',
    ],
    [
      'Does Gleam have premium pages or a subscription?',
      'No paid plan has been announced here. Check the Apple confirmation sheet for the product, price and renewal period before authorizing any payment. Never send payment details to support.',
    ],
    [
      'How can I restore an Apple purchase?',
      'Check your purchase history and sign in with the Apple Account used to buy it. For eligible purchases, use Restore Purchases if offered. Consumables generally cannot be restored. If access is still missing, tell us the item name and approximate date.',
    ],
    [
      'How do I cancel or request a refund?',
      'On iPhone or iPad, open Settings → your name → Subscriptions. Choose the subscription and tap Cancel Subscription. If there’s an expiration date and no cancellation button, it’s already canceled. Deleting an app doesn’t cancel billing. Use Apple’s refund page below for eligible purchases.',
    ],
    [
      'What if the app slows down or stops responding?',
      'Save first if you can. Check free device storage, restart the device and look for updates to the app and operating system. Avoid reinstalling while your only copy of a drawing is in the app.',
    ],
    [
      'How do I report a bug or suggest a feature?',
      'Choose Bug report or Feature request below. For bugs, include your device model, OS and app version, steps, expected result and what happened. For ideas, describe what you wanted to make and where you got stuck.',
    ],
    [
      'How do I request access or deletion?',
      'Choose Privacy or deletion below. Tell us which records you mean and use the address you originally contacted us from. Don’t send passwords, identity documents or private artwork. For device storage, see Data deletion.',
    ],
  ),
  drafts: {
    privacy: articles(
      [
        'Who handles your information?',
        'Gleam is a digital coloring app for iPhone and iPad. [VERIFY legal publisher, entity type, address, controller, privacy contact and any required representative or DPO]. This notice covers the app and its support channel.',
      ],
      [
        'Drawings and device storage',
        'Coloring a page can create drawings, edit history, favorites and preferences on your device. [VERIFY exact records, storage paths, permissions, backup eligibility, sync, accounts and any uploads against the signed build.] Copies you choose to export may be handled by the app or storage provider you select.',
      ],
      [
        'When you ask for help',
        'The web form stores your email, topic, message, app name, time and resolution status in our private support inbox to answer questions and handle requests. The site uses a temporary network-based rate limit to deter abuse. [VERIFY hosting, edge and backup providers, request logs, reply channel, retention and legal bases for support and security.]',
      ],
      [
        'Analytics and diagnostics',
        '[VERIFY app and SDK network traffic, Apple diagnostics settings, crash reports, identifiers, recipients, purposes, controls and retention.] Device diagnostics shared with Apple depend on your system settings.',
      ],
      [
        'Advertising and tracking',
        '[VERIFY whether any ads, rewarded placements, profiling, cross-app tracking or IDFA access exist and identify providers, reward records and choices.] Apple requires permission through App Tracking Transparency before tracking across other companies’ apps or sites as defined by Apple. You can change permissions in Settings → Privacy & Security → Tracking.',
      ],
      [
        'Purchases and subscriptions',
        'For App Store transactions, Apple handles payment under its own terms. [VERIFY whether purchases exist, receipt validation, subscription events, transaction IDs, entitlement records and any service providers.]',
      ],
      [
        'Sharing and international processing',
        '[VERIFY recipients for each purpose, countries, legal bases, processor terms and any applicable transfer safeguards including EU and UK mechanisms and how to obtain copies.]',
      ],
      [
        'Retention and deletion',
        '[VERIFY retention by record type, legal holds, expiry of backups and deletion times.] Deleting local app data does not erase support correspondence or independent exports. Use Data deletion for instructions and contact us for server records.',
      ],
      [
        'Children and families',
        '[VERIFY intended audience, age thresholds by region, parental consent and controls.] If you believe a child provided personal information inappropriately, contact us without including additional details about the child.',
      ],
      [
        'Your rights',
        'Depending on location and circumstances, the GDPR and UK GDPR may allow access, correction, erasure, restriction, objection, portability, withdrawal of consent and complaints to your supervisory authority or the UK ICO. Withdrawal does not invalidate prior lawful processing.',
      ],
      [
        'United States and Philippines',
        'Applicable US state laws may provide rights to know, correct, delete, obtain a copy, opt out of sale, sharing or targeted advertising, limit certain sensitive data uses, appeal decisions and exercise rights without discrimination. Under the Philippine Data Privacy Act, rights may include information, access, objection, correction, blocking or erasure, portability, damages and complaints to the National Privacy Commission. [VERIFY applicability, disclosures, authorized agents, appeal and opt-out channels.]',
      ],
      [
        'Requests and updates',
        'Use Support → Privacy or deletion. We may need to verify your request. [VERIFY other contact methods, response periods, effective date and material change notification process.]',
      ],
    ),
    terms: articles(
      [
        'Who can use Gleam?',
        '[VERIFY publisher and eligibility, age and parental permission rules.] Use the app lawfully and respect the rights of artists and other people.',
      ],
      [
        'Software and illustrations',
        'The applicable App Store license governs the software. These additional terms concern artwork and related services. They do not replace that license or limit mandatory consumer rights. Artists and other rights holders retain their rights in the underlying work.',
      ],
      [
        'Your coloring',
        'You keep any rights you have in your original contributions. Coloring a template does not transfer rights to the illustration. [VERIFY personal use, private printing and export license per collection.]',
      ],
      [
        'Sharing and commercial use',
        'Follow each illustration’s license and attribution rules before sharing a finished image. Do not redistribute protected blank templates or sell prints, merchandise or digital files without permission covering that use. This does not limit lawful exceptions or rights in public-domain material.',
      ],
      [
        'Payments and renewals',
        '[VERIFY products, trial length, prices, regions, entitlements and renewal terms. Remove inapplicable clauses.] If you choose an auto-renewing Apple subscription, it renews as disclosed at purchase until canceled. Manage it in Settings → your name → Subscriptions. For eligible refunds use Apple’s Report a Problem service.',
      ],
      [
        'Availability and changes',
        'Features and licensed collections may change. Keep independent copies of important work where possible. [VERIFY notice of changes, discontinued content and protections for previous purchases.]',
      ],
      [
        'Responsibility and law',
        'To the extent permitted by law, we are not responsible for losses that were not reasonably foreseeable. Nothing excludes liability that cannot lawfully be excluded. [VERIFY governing law, dispute terms and business contact.] Mandatory protections where you live remain in effect. Contact us through Support.',
      ],
    ),
    'data-deletion': articles(
      [
        'Remove a single drawing',
        '[VERIFY single-page deletion or reset, undo history, recovery folders and any synced copies.] Keep a separate copy first if you want to keep the image.',
      ],
      [
        'Remove app data and preferences',
        'On iPhone or iPad, open Settings → General → iPhone Storage or iPad Storage → Gleam. Choose Delete App and confirm. This can permanently remove drawings and preferences in the app container. Offload App keeps documents and data. Removing the Home Screen icon alone does not delete the app.',
      ],
      [
        'Check other locations',
        'Review exported copies in Photos, Files and any sharing destinations, including Recently Deleted. Device backups may contain earlier data. [VERIFY backup exclusions, keychain, cloud sync, remote services and whether accounts exist. If applicable include verified in-app deletion steps.]',
      ],
      [
        'Request removal of support information',
        'Use Support → Privacy or deletion from the email you used before. Specify the request or approximate date. [VERIFY identity checks, response time, backup expiry and legal exceptions.] Deleting the app does not cancel an Apple subscription.',
      ],
    ),
    licensing: articles(
      [
        'Who owns a drawing?',
        'Original illustrations may belong to their artists, the publisher or other licensors. [VERIFY credits and license chain for every template, icon, promotional work and adaptation.]',
      ],
      [
        'Third-party and public-domain work',
        'A third-party license may require attribution or impose limits. Public-domain status depends on jurisdiction. Separate rights may apply to a modern adaptation, scan or arrangement. No exclusive rights are claimed here over an underlying public-domain work.',
      ],
      [
        'Coloring and sharing',
        '[VERIFY permission for personal coloring, printing, exporting and sharing completed pages by collection.] Keep required credits when sharing. Rights in your original coloring do not include the underlying protected line drawing.',
      ],
      [
        'Templates and commercial permissions',
        'Unless the applicable license or law permits it, do not extract or redistribute protected templates, including in packs or other apps. Before selling finished images or merchandise, use Support → Artwork rights to identify the design, intended use, territory and print run. A request alone grants no permission.',
      ],
      [
        'Report infringement',
        'Choose Artwork rights in Support. Include your contact details, the work you represent, your authority, the disputed page or URL, a reference to the original and why you believe the use is unauthorized. Request removal or correction. [VERIFY designated agent if needed, review, takedown and dispute procedure.]',
      ],
    ),
  },
}
