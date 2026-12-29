---
title: Privacy Policy
description: Phosphor never sees, collects, stores or transmits the URLs you visit. This policy explains how that is enforced by the architecture, not just promised.
date: 2026-12-28
---

Phosphor ("we," "our," or "the app") is a URL filtering application for iOS that uses Apple's NEURLFilterManager API with Private Information Retrieval (PIR). This privacy policy explains how we handle your data.

## The Core Promise

**Phosphor never sees, collects, stores, or transmits any URLs you visit.** This isn't just a policy — it's cryptographically enforced by the architecture:

- URLs are checked locally on your device using a Bloom filter
- For potential matches, the system sends **homomorphically encrypted** queries to our PIR server — we process the query without ever decrypting it
- Queries are routed through **Apple's Oblivious HTTP (OHTTP) relay**, which strips your IP address before reaching our server
- Our PIR server never sees your IP address or the URLs being queried

## Data the App Does NOT Collect

- URLs or domains you visit
- Browsing history or activity
- IP addresses
- Device identifiers or fingerprints
- Analytics or usage telemetry
- Crash reports
- Location data

## Data Stored Locally on Your Device

The following data is stored only on your device in the app's sandboxed container and shared App Group:

- **Filter list metadata** — names, categories, and enabled status of your filter lists
- **Filter rules** — the domain lists that come with the app, and any domains you allow
- **Aggregate block statistics** — counts of blocks by category and day (no individual URLs)
- **App preferences** — settings like pause state

This data never leaves your device. It is not backed up to iCloud and is deleted when you uninstall the app.

## PIR Server

Our PIR server hosts an encrypted database of URLs to filter. When the system queries this database:

- The query is **homomorphically encrypted** — our server performs computation on the ciphertext without decrypting it
- The server returns an **encrypted response** that only your device can decrypt
- We cannot determine which URL was queried or what the result was
- Server logs contain only anonymous request timestamps and sizes — no identifying information

## Subscription Data

Subscriptions are processed entirely by Apple through the App Store. We do not collect or store payment information. Apple's privacy policy governs subscription data handling.

## Third-Party Services

The Phosphor app uses **no third-party SDKs, analytics services, crash reporters, or advertising networks**. The only external services involved are:

- **Apple's OHTTP Relay** — operated by Apple, provides network-level anonymity for PIR queries
- **Apple's App Store** — handles subscription billing

The filter lists come with the app. They are compiled from public projects (Peter Lowe, StevenBlack, EasyPrivacy, URLhaus), and the app does not contact those projects.

## Website Analytics

This website (phosphor.online) uses [GoatCounter](https://www.goatcounter.com), a privacy-friendly, open-source analytics service, to count page views. GoatCounter does not use cookies, does not store IP addresses, and does not track you across sites. It records only aggregate data such as the page visited, referrer, browser, screen size and approximate country.

This applies to the website only. The Phosphor app itself contains no analytics of any kind.

## The Waiting List {#waiting-list}

Until Phosphor is in the App Store, you can leave your e-mail address on this website, and we tell you when it is out. We use the address for nothing else, and the list has nothing to do with the app.

For that we keep the address, when you gave it to us and when you confirmed it. You confirm it with a code that we send you by e-mail. An address that isn't confirmed is deleted after a day. Against misuse we also keep a scrambled form of the address and of your IP address, for a day. The list is stored with Cloudflare, and the e-mails go out through Amazon SES in Ireland.

Our reason is your consent, and you can take it back at any time: follow the link in the e-mail and press the button there, and your address is off the list at once. Otherwise we write once, when Phosphor is out, and then delete your address. If an e-mail can't be delivered or you report it as spam, your address moves to a list of people we don't write to, together with what Amazon told us about it, and stays there. For anything else, write to privacy@phosphor.online.

## If We Wrote to You About Phosphor

We sometimes e-mail journalists, people who write or teach about iPhones, apps, privacy or family technology, and clubs, libraries and app directories. This has nothing to do with the app or its users.

For that we keep the address you or your outlet published for messages like ours and the page we found it on; the name, outlet, website, country and language given there; the subject and priority we sorted you under; a short note on why Phosphor might interest you, sometimes with a link to something you published; and what became of our e-mail: sent, arrived, bounced or answered. Our reason is our legitimate interest in telling people who cover this subject about Phosphor. The list is stored with Cloudflare, our working copies are in Apple's iCloud, and the e-mails go out through Amazon SES in Ireland.

We write once, and at most once more. Every e-mail has a link that stops it for good: your address then goes on a list of people we don't write to. Apart from that list, everything is deleted after 12 months, unless you answered us. To see, correct or delete what we have about you, write to privacy@phosphor.online.

## Children's Privacy

Phosphor does not knowingly collect any data from children under 13. Since the app collects no personal data from any user, there is no data to protect.

## Changes to This Policy

We may update this privacy policy from time to time. We will notify you of any changes by posting the new policy on this page and updating the "Last updated" date.

## Contact

If you have questions about this privacy policy, contact us at privacy@phosphor.online.
