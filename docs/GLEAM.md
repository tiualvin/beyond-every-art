# Gleam launch review

**Pre-release.** The legal copy in [the product definition](../lib/app-pages/gleam.ts) is an AI-assisted working draft, without legal review or an effective date. Keep it out of production. The source tree and connected repositories did not establish that Gleam is a rename of Dapple. No App Store submission or production deployment is part of this change.

## App Store Connect

Use these English URLs only after deployment, release review and an anonymous device check. The site uses the www host and a trailing slash. Opening an unslashed path follows the existing Next.js redirect. Apps are English-only in Payload. Do not create translated alternates until translations are available.

| Field or use                                                     | Destination                                         |
| ---------------------------------------------------------------- | --------------------------------------------------- |
| Marketing URL                                                    | https://www.beyondeveryart.com/gleam/               |
| Support URL                                                      | https://www.beyondeveryart.com/gleam/support/       |
| Privacy Policy URL                                               | https://www.beyondeveryart.com/gleam/privacy/       |
| User Privacy Choices URL (optional, after verifying all choices) | https://www.beyondeveryart.com/gleam/data-deletion/ |
| Supplemental content terms                                       | https://www.beyondeveryart.com/gleam/terms/         |
| Artwork credits and permissions                                  | https://www.beyondeveryart.com/gleam/licensing/     |

### What blocks submission

- Confirm the legal publisher, entity type, registered address, countries of distribution, governing law and responsible controller. Verify the privacy, support and infringement channels and any locally required email, address or telephone number. Do not infer a business address from Git, test fixtures or sending domains.
- Identify the release repository, target, version and build. Check entitlements, Info.plist, package locks, third-party binaries and privacy manifests. On physical devices observe initial launch, denied permissions, drawing, export, backup and restore, support, transactions and background traffic. Record destinations, fields, purposes, sharing, tracking, retention, deletion, legal bases and transfer safeguards. Reconcile the answers with App Privacy in App Store Connect, including partners.
- Confirm intended ages, whether children are targeted, age rating and Kids Category implications. Decide parental gates and consent before enabling ads or analytics. Identify any rewarded ad, analytics and crash SDKs and settings. Test with tracking refused. Do not condition rewards or features on ATT consent.
- Verify accounts, sync, backups, recovery copies, export formats, access to Photos or Files, single-page deletion and settings reset. Establish an actual retention schedule for support, logs, inbox replies and backups. Test erasure and identity checks, including providers. Confirm applicable GDPR, UK GDPR, US state and Philippine obligations with counsel.
- Verify whether any paid features, subscriptions, trials, rewards or restore controls ship. Test the purchase, restore, cancellation, renewal and refund flows in sandbox where relevant. Remove conditional guidance that does not apply.
- Clear the name, icon and each illustration, derivative, font and screenshot for both distribution and promotion. Maintain per-work author, source, jurisdiction, license, attribution, modification, printing, sharing, redistribution and commercial permissions. The poppies are AI-generated promotional art for this website. The flower mark is a proposed web icon. Neither represents a verified in-app asset or screenshot.

### Source audit and native checklist

The native project in [apps/dapple-apple](../apps/dapple-apple/README.md) identifies itself as Dapple in its Info.plist. Its Swift package links local targets. The source imports Apple frameworks and local modules. Its documentation describes local drawing files, preferences, recovery copies, a daily rotation and debug-only simulated rewards. The [credits](../apps/dapple-apple/CREDITS.md) explicitly leave rights unresolved. The Expo prototype is separate. These observations do not establish Gleam's data flows, rights or feature set.

1. Build the release archive using the current [minimum SDK and Xcode requirements](https://developer.apple.com/support/upcoming-requirements/) (Xcode 26 or newer with iOS/iPadOS 26 SDK or newer at review), independently of the minimum OS supported on devices. Check signing, bundle ID, name, icons, privacy manifests, required-reason API declarations and applicable [SDK signatures](https://developer.apple.com/support/third-party-SDK-requirements/).
2. Provide accessible links inside the app to the approved policy and working contact method, for example under Settings → Help & Privacy. Include terms, artwork rights and deletion controls. Confirm keyboard, VoiceOver and large-text behavior. Capture actual iPhone and iPad screens after final branding.
3. If the app permits account creation, include an easy-to-find way to initiate permanent account deletion within the app, including associated data, with any lawful exceptions explained. A support form alone is insufficient. Revoke Sign in with Apple tokens when applicable. For local-only storage, test actual reset and delete controls and document what happens to backups.
4. Ask for tracking permission through ATT before Apple-defined tracking or accessing IDFA if applicable. Disclose purpose strings accurately and keep the app functional after refusal. Configure [age ratings](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/).
5. For a conventional coloring app, Apple's standard EULA is the recommended starting point for the software. Apple applies it by default. The website terms supplement it for artwork and services. Do not enter the website URL as a custom EULA. A different software license needs a separate review against Apple's minimum terms and the full agreement in Connect. For auto-renewing subscriptions show product, duration, localized price, renewal and trial terms, restore and management controls, functional privacy and terms links before purchase, and the required metadata including the EULA link.

## Operations

Run the committed migration through the normal release migrator. Check for preexisting root slugs or redirects before rollout. Never use production data for the automated form test.

- **Apps** — create a Gleam record with slug `gleam` when ready. The description feeds the feature section. Use only release-verified library, brush, palette, Studio and daily-page details. Add approved captures with alt text and captions to Screenshots. Set Available and an HTTPS apps.apple.com listing ending in an Apple numeric ID to enable downloads. Publishing also creates the existing catalog entry under /apps/gleam/. Review that entry separately.
- **App notices** — admins use one key each for `gleam/privacy`, `gleam/terms`, `gleam/data-deletion` and `gleam/licensing`. Supply effective date and plain-text sections. Use the draft history for review. After counsel and product approval, check Cleared for public release and publish. Verify each URL and sitemap immediately. To withdraw, unpublish. Missing, future, unapproved or placeholder notices show a noindex holding page. Do not publish a future revision over an active policy before the change takes effect. Local review of the bundled drafts uses `APP_NOTICE_DRAFTS=1 pnpm dev` only on a private development machine.
- **App requests** — assign an administrator to check daily, triage privacy and rights requests promptly, reply manually via a verified channel, mark resolved and delete on schedule. No automatic outbound mail, newsletter enrollment or third-party ticket service. The public action accepts six attempts per client per hour per server instance plus a honeypot and validation. Maintain edge protection. Test anonymous submission and administrator receipt before listing.
- **Reuse** — register the next app slug in the reserved list, add its product definition and thin route adapter, supply its own cover, extend the server action allowlist and redirect and include its product entries in the sitemap. The support form, notice renderer, navigation, metadata and storage are shared.

## Review references

Reviewed 22 December 2026. Recheck before submission.

- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) §§1.5, 2.3, 3.1, 5.1, 5.2 and [platform version fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/).
- [Privacy details](https://developer.apple.com/app-store/app-privacy-details/), [tracking](https://developer.apple.com/support/user-privacy-and-data-use/) and [account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/).
- [Standard EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/), [custom agreements](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/), [subscriptions](https://developer.apple.com/app-store/subscriptions/), [cancellation](https://support.apple.com/118428) and [refunds](https://support.apple.com/118223).
- [European Commission](https://commission.europa.eu/law/law-topic/data-protection/information-individuals_en), [UK ICO](https://ico.org.uk/for-the-public/), [California Attorney General](https://oag.ca.gov/privacy/ccpa) and [Philippine National Privacy Commission](https://privacy.gov.ph/data-privacy-act/). These resources do not determine which laws apply to this publisher.

## Browser captures

These are website screenshots from local Chromium. The legal pages use the private development preview. Production shows a short holding message until a notice is released. The tablet capture uses dark mode.

| Page            | Desktop                                                                                 | Mobile                                                 |
| --------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| Overview        | [1440 px](assets/gleam/home-desktop.webp) · [1024 px dark](assets/gleam/home-dark.webp) | [390 px](assets/gleam/home-mobile.webp)                |
| Support         | [Desktop](assets/gleam/support-desktop.webp)                                            | [Mobile](assets/gleam/support-mobile.webp)             |
| Privacy draft   | [Desktop](assets/gleam/draft-privacy-desktop.webp)                                      | [Mobile](assets/gleam/draft-privacy-mobile.webp)       |
| Terms draft     | [Desktop](assets/gleam/draft-terms-desktop.webp)                                        | [Mobile](assets/gleam/draft-terms-mobile.webp)         |
| Deletion draft  | [Desktop](assets/gleam/draft-data-deletion-desktop.webp)                                | [Mobile](assets/gleam/draft-data-deletion-mobile.webp) |
| Licensing draft | [Desktop](assets/gleam/draft-licensing-desktop.webp)                                    | [Mobile](assets/gleam/draft-licensing-mobile.webp)     |

## Local verification

- Formatting, ESLint, type checking, migration application, migration drift check, Ghost fixture dry run and production standalone build passed. Google Fonts was blocked here. Next's test-only font response mechanism supplied local Fontsource Inter and Playfair Display binaries. No project dependency or production font source changed.
- Vitest passed 2,703 tests. The one CI-only prerequisite test also passed when the PDF suite ran under CI mode (17/17).
- Playwright passed 24 tests across Gleam, the existing apps catalog and privacy/redirect regressions. Both JavaScript modes saved a request and displayed confirmation. The spam submission saved nothing. Anonymous inbox reads were denied.
- A disposable database notice was withheld, approved, then withdrawn. The privacy page and sitemap agreed at each step. The fixture was removed.
- Verify on Safari and physical devices before submission. Browser screenshots cannot validate native behavior.

Roll back the website by redeploying the previous image. Keep the additive tables until the inbox and notice history have been preserved or disposed of under the approved retention policy. The generated down migration removes those tables.
