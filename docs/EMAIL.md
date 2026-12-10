# Email

Who sends mail on behalf of this site, and who does not. Two jobs that look
like one and want opposite things from a provider.

## The split

|                  | Transactional                                 | Marketing                                   |
| ---------------- | --------------------------------------------- | ------------------------------------------- |
| What             | Password reset, address verification, sign-in | Newsletter, announcements, member campaigns |
| Triggered by     | One person, one action, expects it in seconds | An editor, to a segment, on a schedule      |
| Provider         | **None today** — see below                    | **Klaviyo**                                 |
| Carries a secret | Yes, a single-use token                       | No                                          |

## Marketing: Klaviyo

**Decided 18 Sep 2026.** Klaviyo is the email service provider for anything
list-shaped: the migrated Ghost member list, the `newsletter-signups`
collection, launch announcements, and whatever the account model grows into.
Build around it rather than evaluating alternatives again.

This replaces the handoff's earlier placeholder, which named Listmonk. Klaviyo
wins on the things that matter for a migrated list — segmentation, flows,
deliverability, and a sending reputation someone else maintains — and the
account and DNS already exist, which Listmonk would have meant standing up and
operating.

### Newsletter signup

**Klaviyo owns email consent, list membership and suppressions.** Payload
records where a reader started the signup. Its admin-only `newsletter-signups`
collection keeps one normalized address and the original source, including the
campaign slug for an active article campaign. Count confirmed subscribers in
Klaviyo. A Payload row can belong to someone who stopped at the first step,
never confirmed, or later unsubscribed.

After a valid site submission, the reader can follow **Continue to Klaviyo**,
enter the same address on the list's hosted subscribe page, then confirm via
email. The link carries no address or campaign data. The site receives no
callback for a hosted submission, email delivery, confirmation or unsubscribe.
The welcome flow can stay in draft throughout. [How double opt-in works](https://help.klaviyo.com/hc/en-us/articles/115005251108)

This uses a reader-initiated form because Klaviyo's Bulk Subscribe Profiles API
removes unsubscribe, spam-report and manual suppressions. Its historical import
option also bypasses double opt-in. A double-opt-in subscribe page requires a
previously unsubscribed reader to confirm again. Saved Payload rows and Ghost
members are never queued, imported or replayed. [Bulk Subscribe Profiles](https://developers.klaviyo.com/en/reference/bulk_subscribe_profiles) · [Unsubscribes and resubscribes](https://help.klaviyo.com/hc/en-us/articles/115005078267)

### Configure the hosted page

1. Open **Audience → Lists & segments → Beyond Every Art Site Master List**.
   In **Settings → Consent**, verify that **Opt-in process** is **Double opt-in**.
   The list (`YkdPSk`) had double opt-in enabled and **1 | Welcome 2025** was
   in draft at the 10 Dec 2026 read-only check. The application cannot inspect
   this setting. [List opt-in settings](https://help.klaviyo.com/hc/en-us/articles/115005251108)
2. On that list, open **Sign-up forms** and find **Subscribe page**. Choose
   **Copy Subscribe Page URL** if the list uses the default pages. If there is
   a **Hosted page** row, choose **⋯ → Copy URL**. For a **Subscribe page** row
   without that label, open the row and choose **Copy URL** in the editor
   sidebar. [Find the list's subscribe link](https://help.klaviyo.com/hc/en-us/articles/115005078547)
3. Set `KLAVIYO_SUBSCRIBE_PAGE_URL` in the app's runtime environment (the
   deployment's untracked `.env` under Compose) to that exact public HTTPS
   URL. The supported host is `manage.kmail-lists.com`, with path
   `/subscriptions/subscribe` (optional trailing slash) and only the six-character
   alphanumeric public identifiers `a` (account) and `g` (list). The validator
   requires `g=YkdPSk` so a link for another list cannot enable the handoff.
   It requires no API key or form embed. If the copied
   URL has a different format, leave the setting empty until it is reviewed.

### Failure and retry

If the site cannot validate the address, admit the request under its rate
limit, or verify the local save, it offers no handoff. If the hosted URL is
missing or invalid after a save, the reader sees that signup is unavailable.
After configuration is fixed, submitting again offers the link using the same
row and preserves the first source. An existing row gets the same response as
a new one.

If Klaviyo's page fails to load, the reader can reopen the link. Opening it
only loads a form. If the reader already submitted the hosted form and the
outcome is unclear, check the mailbox for the confirmation first. The site
has no provider receipt and never resends a request on refresh or retry.

### Owner check after rollout

This live check is pending. Use one owner-controlled mailbox that has never
joined the list, and keep the welcome flow in draft.

1. Submit the address through a site signup form. Verify the original source
   and a single row in Payload.
2. Follow **Continue to Klaviyo** and submit the same address on the hosted
   page. Wait for the opt-in email. Before clicking its confirmation link,
   verify the address is still absent from the Site Master List.
3. Confirm from that mailbox. In Klaviyo verify **both** membership in the
   Beyond Every Art Site Master List and subscribed email marketing consent
   on the profile. [Double opt-in and list membership](https://help.klaviyo.com/hc/en-us/articles/115005251108)
4. In Klaviyo copy the **Global unsubscribe page** link from **Settings →
   Other → Consent pages**. Open it as the reader, submit the same address,
   and verify the profile's email marketing status becomes **Unsubscribed**.
   Repeat only the site step and verify the original row and unsubscribe
   status persist. This check needs no campaign send. [Global unsubscribe page](https://help.klaviyo.com/hc/en-us/articles/115005078267)

## Transactional: nothing, deliberately

**Decided 18 Sep 2026.** No transactional provider is configured, and that is
a choice rather than an oversight. `RESEND_API_KEY` and `EMAIL_FROM_ADDRESS`
are deliberately empty in production.

It is affordable because of how little mail this application actually sends.
`Users` is the only collection with `auth`. `collections/Members.ts` says in
its own description that it is a "Restricted preservation copy of Ghost member
data. Not an authentication collection." The passwordless member sign-in in
[`ACCOUNT_MODEL.md`](ACCOUNT_MODEL.md) is design, not code — there is no
accounts collection. The newsletter and app-waitlist server actions write rows
and send nothing. So the only mail the application would send is Payload's
**administrator** password reset and verification.

### Recover an existing administrator over SSH

From an interactive SSH session on the VPS, run this in the deployment
checkout with its current `migrate` image:

```bash
docker compose run --rm migrate pnpm recover:admin
```

Enter the existing administrator's email, verify the account shown, and type
`yes`. Enter the new password twice at the hidden prompts. Keep the terminal
attached. If running the command directly through SSH, allocate a terminal
with `ssh -t`.

The command updates the password and clears the account's login lockout in one
transaction. It refuses missing users and users without the administrator
role. Use the separate `pnpm bootstrap:admin` command to create the first
administrator on an empty database.

**Anyone locking themselves out of Payload needs SSH to get back in.** That is
the whole cost of this decision, and it is acceptable while the administrators
are also the people with SSH. It stops being acceptable the moment either of
those stops being true.

### What makes this decision expire

Build any of these and a transactional provider becomes required, not optional:

- The account model's emailed sign-in link — every sign-in is a send.
- Member-facing password reset or address verification.
- Any receipt, dunning, or subscription notice.
- Administrators who do not have SSH access.

The adapter is already written and tested (`lib/email/resend.ts`,
`tests/email/resend.test.ts`), so turning it on is a key, a from-address, and
`docker compose up -d`. Neither variable is `NEXT_PUBLIC_*`, so neither reaches
the client bundle and no rebuild is needed.

### Do not use Klaviyo for this

It is the same word and a different problem, and the reasons are worth keeping
where the question will be asked again:

- **Shape.** Payload's adapter is `sendEmail({ to, subject, html, text })` —
  send this, now. Klaviyo has no equivalent endpoint. You post an event, a flow
  picks it up, a Klaviyo-hosted template renders. That is an events client and a
  flow to maintain, not a configuration change.
- **The token.** Payload generates the reset link, so the token would travel as
  an event property. That writes credential-equivalent material into a marketing
  platform, where it is retained on the profile, visible to everyone with
  Klaviyo access, and carried out in profile exports. `AGENTS.md` puts secrets
  on the ask-first side for less than this.
- **Timing.** Flows are queued. A password reset is judged in seconds.
- **Reputation.** One sending identity for both means a campaign's complaint
  rate degrades password-reset delivery, and vice versa.

## DNS

Each sender gets its own subdomain rather than an `include:` on the root.

A domain has exactly one SPF record, so a second sender added to the root
breaks both; and SPF permits ten DNS lookups total, which three `include:`
chains can exhaust on their own. Per-subdomain records sidestep both, and keep
each sender's reputation from being borrowed by the others.

Ghost still sends from this domain until it is decommissioned, which is the
reason this matters now rather than later. Klaviyo's records are already in the
Cloudflare zone; confirm they sit on a sending subdomain and not the apex before
adding anything else.
