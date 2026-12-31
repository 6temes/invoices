<div align="center">

# Invoices

### Single-tenant invoicing for a freelance consultancy, built on Rails 8.

Clients · retainer contracts · extra-hours tracking · automated monthly invoices · Stripe payments · bilingual (EN/JA) PDF export · tax reporting.

[![CI](https://github.com/6temes/invoices/actions/workflows/ci.yml/badge.svg)](https://github.com/6temes/invoices/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![Ruby](https://img.shields.io/badge/Ruby-4.1-CC342D.svg)
![Rails](https://img.shields.io/badge/Rails-8.1-D30001.svg)

[Features](#features) ◆ [Setup](#setup) ◆ [Testing](#testing) ◆ [Architecture](#architecture) ◆ [Deployment](#deployment)

</div>

---

A single-tenant Rails app that runs the billing for one freelance consultancy in Tokyo — from logging extra hours against a retainer, to generating the monthly invoice, taking payment, and exporting everything the accountant needs at tax time. It runs on a single VPS with SQLite, no Redis, and no Node.

## Features

- **Clients** — manage customers with addresses, locale (EN/JA), and payment method (bank transfer or Stripe)
- **Retainers** — monthly contracts with hours, rates, and automatic invoice line item generation
- **Extra Hours** — log additional work, automatically billed on the next invoice
- **Invoices** — create manually or generate monthly from active retainers; draft → sent → paid workflow
- **PDF Generation** — renders localized invoice HTML to PDF via Cloudflare Browser Rendering
- **Stripe Payments** — Stripe clients get a Stripe Checkout link; a webhook handles payment confirmation
- **Email Delivery** — sends invoices as PDF attachments via Gmail SMTP
- **Tax Export** — CSV and ZIP (all PDFs) export by calendar year
- **MCP server** — invoice access for AI agents, PDFs included
- **Passkey sign-in**: sign in with a passkey (WebAuthn), with no password anywhere, and add one through a one-time emailed link
- **Bilingual** — invoices render in English or Japanese based on client locale

## Setup

> **Prerequisites:** Ruby 4.1 and SQLite. No Node.js — assets run on Propshaft + importmap.

```bash
bin/setup       # Install dependencies, prepare the database
bin/dev         # Start the development server
```

Sign-in is by passkey only, and the seeded user `taro@example.com` starts without one:

1. Open `http://localhost:3000` exactly. A passkey is bound to that address, so an IP address or another port cannot use it.
2. On the sign-in page, follow "Email me a link to add a passkey" and enter the seeded address. The mail opens in a browser tab.
3. Follow the link in the mail and add a passkey. On a machine without an authenticator, the WebAuthn panel in Chrome DevTools provides a virtual one.

## Testing

```bash
bin/rails test          # Unit and integration tests (Minitest)
bin/rails test:system   # System tests (Capybara + headless Chrome)
bin/ci                  # Full pipeline: lint, security scan, tests, seeds
```

## Architecture

Everything is SQLite — application data plus the Solid trifecta (Queue, Cache, Cable) in separate databases. Background jobs run in-process inside Puma (`SOLID_QUEUE_IN_PUMA`), so there's no separate worker process to contend for the database. Litestream continuously replicates the SQLite files off-box for backup.

```
Browser ──Hotwire (Turbo + Stimulus)──► Rails 8.1 (Puma)
                                          ├─ Solid Queue (in-process jobs)
                                          ├─ Solid Cache / Solid Cable
                                          ├─ SQLite ──Litestream──► off-site backup
                                          ├─ Stripe Checkout (card payments + webhook)
                                          └─ Cloudflare Browser Rendering (HTML → PDF)
```

**Domain model**

- **Business** is a singleton (one record), accessed via `Current.business`.
- **Client** has a locale that sets invoice language and a payment method (bank transfer or Stripe).
- **Retainer** is a monthly contract; one active retainer per client.
- **ExtraHour** records become immutable once billed to an invoice line item.
- **Invoice** flows draft → sent → paid; non-draft invoices are frozen except payment fields.

A recurring job generates the monthly invoices from active retainers on the 1st of each month.

## MCP server

`POST /mcp` serves an [MCP](https://modelcontextprotocol.io) server so any MCP client can read invoices, their PDFs and clients:

- `list_invoices` — a year's issued invoices (never drafts), filterable by client and status
- `get_invoice` — one invoice by number, with its line items, its payments and its PDF and UBL as files
- `list_clients` — clients with their tax registration numbers
- `mark_invoice_paid` — marks a sent invoice paid on a given date and emails the client a receipt

Generate a token on Business Settings, then point your MCP client at `/mcp` with the token as a bearer header. For example, with Claude Code:

```bash
claude mcp add --transport http --scope user invoices https://<your-host>/mcp \
  --header "Authorization: Bearer $INVOICES_TOKEN"
```

Keep the token out of the repo: no `.mcp.json`, no committed settings.

`GET /llms.txt` describes the server to visiting agents, in the [llms.txt](https://llmstxt.org) format. It needs no login, and its tool list is rendered from the MCP server's own.

## Deployment

Deployed with [Kamal](https://kamal-deploy.org) and Docker to a single VPS, behind a Cloudflare Tunnel. **CI/CD deploys automatically on merge to `main`** (GitHub Actions runs `kamal deploy`); infrastructure values come from GitHub Actions secrets, never from the repo. SQLite databases and Active Storage files persist on a mounted volume.

A new production database starts with a sample business and no login: the seeds create their sample user in development and test only. The first passkey is added through an emailed link, so configure mail delivery first. Then create your user from `bin/kamal console`, and check the address, because the link goes there:

```ruby
User.create!(email_address: "you@example.com")
```

On the sign-in page, follow "Email me a link to add a passkey" and add your passkey from the mail. Then add a second one on Business Settings, on a device that would survive losing the first.

If mail is down and no passkey works, the same console prints the mail, and its link is good for 15 minutes:

```ruby
puts PasskeysMailer.recovery(User.take).text_part.decoded
```

## Tech Stack

| Layer | Choice |
|---|---|
| Framework | Rails 8.1 |
| Language | Ruby 4.1 |
| Database | SQLite (+ Litestream backup) |
| Asset Pipeline | Propshaft + importmap-rails |
| Frontend | Hotwire (Turbo + Stimulus) |
| Background Jobs | Solid Queue (in-process) |
| Cache | Solid Cache |
| WebSockets | Solid Cable |
| PDF | Cloudflare Browser Rendering |
| Payments | Stripe Checkout |
| Email | Gmail SMTP (Action Mailer) |
| Error Monitoring | Rails Informant |
| Agent Access | MCP (Ruby SDK, Streamable HTTP) |
| Deployment | Kamal + Docker |
| CI | GitHub Actions |

## Contributing

This is a single-tenant app tailored to one business, open-sourced as a working reference for a no-Redis, no-Node, SQLite-on-one-box Rails 8 setup. It isn't built for multi-tenant use, but issues and pull requests are welcome — especially ones that sharpen the patterns above.

## License

Released under the [MIT License](LICENSE).

---

<div align="center">

Made in Tokyo with ❤️ and 🤖

</div>
