# Perfex CRM Module Development Skills for AI Coding Agents

**perfex-crm-skills** is an open-source set of nine [Agent Skills](https://agentskills.io/specification) that teach AI coding assistants — Claude Code, Cursor, Codex — how Perfex CRM (CodeIgniter 3) actually behaves: its options layer, hooks, module lifecycle, custom fields, payment gateways, PDFs and email. Every rule is verified against Perfex core source and traces to a production incident.

**Stop debugging the same Perfex bugs.** Nine skills that teach your AI coding agent what Perfex CRM actually does — so it stops shipping silently-broken code.

Covers 40+ gotchas distilled from 3 years and 40+ modules of production Perfex development, every one verified against Perfex core source. Every rule traces to a real incident: a broken payment flow, a lost custom field value, a security hole that went unnoticed for weeks.

> **What's an Agent Skill?** A markdown file that injects domain knowledge into AI coding tools (Claude Code, Cursor, Codex) at the moment of code generation. No manual lookup, no copy-pasting docs. [Learn more →](https://agentskills.io/specification)

[![GitHub stars](https://img.shields.io/github/stars/yasserstudio/perfex-crm-skills?style=social)](https://github.com/yasserstudio/perfex-crm-skills)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Spec: agentskills.io](https://img.shields.io/badge/spec-agentskills.io-green.svg)](https://agentskills.io/specification)
[![Latest release](https://img.shields.io/github/v/release/yasserstudio/perfex-crm-skills?label=latest&color=blue)](https://github.com/yasserstudio/perfex-crm-skills/releases)
[![CI](https://github.com/yasserstudio/perfex-crm-skills/actions/workflows/validate-skills.yml/badge.svg)](https://github.com/yasserstudio/perfex-crm-skills/actions/workflows/validate-skills.yml)

**For freelancers and agencies building Perfex CRM modules who use AI coding assistants** (Claude Code, Cursor, Codex, and others). Not for Perfex SaaS forks or REST API work.

Latest: **[v1.5.0](https://github.com/yasserstudio/perfex-crm-skills/releases/tag/v1.5.0)** (2026-09-15) — every skill re-verified against Perfex 3.4.0 *source*: 14 wrong claims fixed (we list them), module migrations, hook payloads, CSRF/webhook conventions, and a verifier script so it can't regress. See [CHANGELOG](CHANGELOG.md).

*Last verified: 2026-09-15 against Perfex CRM 3.4.0 source — 192 function, hook, table and column references checked, 0 missing ([how](scripts/verify-against-core.sh)).*

---

## What this prevents

Every one of these caused a real production incident:

- **Silent `get_option()` default failures** — your agent writes `get_option('key', 'default')` which Perfex silently ignores
- **FK constraint failures** — unsigned INT vs Perfex core's signed INT, caught only on strict MySQL or dropped silently on MariaDB
- **Custom field queries breaking** — because the agent "fixed" the `disalow_client_to_edit` typo that Perfex core queries by exact name
- **Non-idempotent migrations crashing** — `app_init` runs on every page load; unwrapped DDL fires repeatedly
- **Payment webhook 403s** — CSRF blocks external POSTs; agent forgets to exclude the route
- **Blank PDFs in production** — wrong font for Arabic, or TCPDF swallowing fatal errors silently

### Perfex CRM gotcha index

Symptoms you may be searching for right now, and which skill answers them. Each row is verified against Perfex 3.4.0 core.

| Symptom | Cause in Perfex core | Skill |
|---|---|---|
| `get_option('key', 'default')` returns empty | `get_option()` takes one argument; the default is silently ignored | perfex-core-apis |
| `_l('key')` drops my `%s` value / prints "Hey ," | `_l()` always runs `sprintf()`; pass args to `_l()`, not to an outer `sprintf()` | perfex-core-apis |
| `log_message()` writes nothing on production | `log_threshold` is `0` when `ENVIRONMENT` is production; use `log_activity()` | perfex-core-apis |
| Hook callback only receives the first argument | `hooks()->add_action()` defaults `accepted_args` to 1 | perfex-core-apis |
| Module "Upgrade Database" link errors / version never advances | Every `Version:` bump needs a `migrations/NNN_version_NNN.php` file, numbered consecutively, even without schema changes | perfex-database |
| New columns missing after deploy | Module migrations run only when an admin clicks Upgrade Database in Setup → Modules | perfex-database |
| "Cannot add foreign key constraint" on `tblcontacts` / `tblclients` | Core PKs are signed `INT`; your `INT UNSIGNED` FK doesn't match | perfex-database |
| `dbforge->add_column()` says table `tbltblitems` doesn't exist | dbforge auto-prepends the prefix; `list_fields()` doesn't | perfex-database |
| Custom field value saved but never shows | `tblcustomfieldsvalues.fieldto` is part of the key core filters on | perfex-customfields |
| Custom field select options render as one option | `options` is comma-separated, not newline-separated | perfex-customfields |
| Custom field appears in client portal despite settings | `render_custom_fields()` needs `['show_on_client_portal' => 1]` as its `$where` argument | perfex-customfields |
| Payment webhook returns 403 | CSRF protection; add a regex to `modules/<m>/config/csrf_exclude_uris.php` | perfex-security |
| AJAX POST with JSON body gets 403 | CI3 reads the CSRF token from `$_POST` only; send it as a form field (`csrfData`) | perfex-security |
| Gateway records payment twice on webhook retry | Check `tblinvoicepaymentrecords` for the `transactionid` before `addPayment()` | perfex-payment-gateway |
| `process_payment()` has no `$data['currency']` | Use `$data['invoice']->currency_name` | perfex-payment-gateway |
| "Could not include font definition file" in PDFs | Custom fonts under `vendor/` are wiped on update; `pdf_construct` fires after `setFont()` | perfex-pdf |
| Adding a column to the invoice items table | `items_table_class` filter + `App_items_table` subclass (there is no column filter) | perfex-pdf |
| French customer gets English labels inside email merge fields | Template row is chosen per language but CI's active language isn't switched | perfex-email |
| Non-English email templates silently send in English | Per-language template rows are created only when Setup → Email Templates is opened | perfex-email |
| `assets/css/custom.css` stopped working after switching theme | The client area loads it from `app_customers_head()`; your theme's `head.php` must call it | perfex-theme |
| "Pay Now" button name missing from `$_POST` | jQuery Validate strips the submit button; mirror intent into a hidden input | perfex-theme |

---

## See the difference

Without the skill, your AI agent writes what looks right:

```php
$value = get_option('my_module_setting', 'default');   // ✗ silently broken
```

With the skill loaded, it writes what actually works:

```php
$value = get_option('my_module_setting') ?: 'default';  // ✓ correct
```

Perfex's `get_option()` silently ignores its second argument — no warning, no error, just an empty string back. That's one of 40+ Perfex-specific patterns these skills encode.

---

## Why not just paste Perfex docs into ChatGPT?

| | Paste docs manually | These skills |
|---|---|---|
| **Fires automatically** | No — you must remember to paste | Yes — triggers at the exact moment your agent writes Perfex code |
| **Covers silent gotchas** | Only if docs mention them (they often don't) | Every rule traces to a real production bug |
| **Stays current** | Stale the moment you paste | Updated with each Perfex release |
| **Covers production drift** | Never — docs describe ideal state | Documents real-world schema drift, FK mismatches, hook timing changes |
| **Works across tools** | One tool at a time | Claude Code, Cursor, Codex, any spec-compliant agent |

A generic CodeIgniter 3 skill also won't help — it doesn't know Perfex's column typos, option-layer quirks, or module lifecycle conventions.

---

## Install

### Via `npx skills` (recommended)

```bash
npx skills add https://github.com/yasserstudio/perfex-crm-skills
```

Installs to `~/.claude/skills/` and works with any Agent Skills-compatible AI coding tool — Claude Code, Cursor, Codex, and others.

### Via Claude Code plugin marketplace

```
/plugin marketplace add yasserstudio/perfex-crm-skills
/plugin install perfex-crm-skills
```

### Via git clone

```bash
git clone https://github.com/yasserstudio/perfex-crm-skills ~/.claude/skills/perfex-crm-skills
```

### Try it after install

Ask your agent something Perfex-specific — e.g. *"Add a `passport_number` custom field to Perfex contacts, hidden from the client portal."* You should see it use the correct `only_admin` column, preserve the `disalow_client_to_edit` typo, prefix the slug with the module name, and wrap the insert in `table_exists`-guarded DDL — all patterns it'd normally get wrong without the skill loaded.

If this saved you a debugging session, [star the repo](https://github.com/yasserstudio/perfex-crm-skills) so others building Perfex modules can find it.

---

## What's included: 9 Perfex CRM development skills

Each skill is **independently triggered** — your agent inspects the `description` field of every available skill and loads the matching one on demand. No manual routing, no slash commands needed. The agent picks the right skill automatically based on what you're working on.

| Skill | Triggers on |
|---|---|
| **perfex-core-apis** | `get_option`, `update_option`, `hooks()`, `do_action`, `apply_filters`, `$this->load`, `get_instance()`, `db_prefix()`, auth helpers, logging |
| **perfex-module-dev** | Creating/modifying modules — `module.php`, `install.php`, controllers, routes, views, language files, cron tasks |
| **perfex-database** | DDL for `tbl*` tables, foreign keys to `tblcontacts`/`tblstaff`/`tblclients`, migrations, schema drift |
| **perfex-security** | Single-use tokens, rate limiting, open-redirect guards, PII logging, CSRF exclusions, deserialization defense |
| **perfex-email** | `send_simple_email`, email templates, language fallback, admin-recipient chains, retry queues, SMTP debugging |
| **perfex-customfields** | `tblcustomfields`, field types, `only_admin`, the `disalow_client_to_edit` typo, programmatic install |
| **perfex-theme** | Custom client-area themes, asset hooks, jQuery Validate submit-button-name bug, Bootstrap 3 specificity, dark mode, RTL |
| **perfex-payment-gateway** | `App_gateway` class, `register_payment_gateway`, encrypted settings, webhook CSRF exclusion, Stripe API changes |
| **perfex-pdf** | TCPDF templates, `my_` prefix override, `App_items_table`, font selection, e-invoice JSON/XML |

---

## Critical Perfex CRM rules every module must follow

These rules are duplicated inside each relevant skill because they fire regardless of which one is loaded first. They exist because their absence caused real production incidents.

1. **`get_option('key') ?: 'default'`** — never `get_option('key', 'default')`. Perfex silently ignores the second argument. #1 source of silent bugs.
2. **FKs to core tables must be signed `INT`** — `tblcontacts`, `tblstaff`, `tblclients` all use signed `INT` (not `UNSIGNED`). Mismatched FK types fail constraint creation on strict MySQL or drop silently on older MariaDB.
3. **Production schema may differ from `install.php`.** Years of manual migrations drift the live DB away from committed DDL. Verify with `SHOW CREATE TABLE` before assuming.
4. **`tblcustomfields.disalow_client_to_edit`** — yes, it's misspelled. Preserve the typo. Core queries the exact column name.
5. **`tblcustomfields.only_admin`** (not `only_admin_area`). Some older community docs get this wrong.
6. **Every `target="_blank"` pairs with `rel="noopener noreferrer"`** — no exceptions.
7. **Migrations are idempotent** — wrap DDL in `field_exists()` / `table_exists()` checks. `install.php` re-runs on every activation and a failed `up()` re-runs in full; schema changes after first release go in `modules/<m>/migrations/`.
8. **Email failures must not fail the user flow** — try/catch, log, continue. Enqueue for retry.

---

## Why this works

1. **Distilled, not copied.** These skills contain our own explanations and patterns. We link to [Perfex's official docs](https://help.perfexcrm.com/) rather than mirroring them — Perfex is commercial software under CodeCanyon license.
2. **Failure-driven.** Every gotcha traces to a real production incident on a client Perfex install. No speculative advice.
3. **Verified against source, not docs.** `scripts/verify-against-core.sh` greps every function, hook, table and column the skills name against a real Perfex install before each tag. v1.1.0 caught three wrong hook names; v1.5.0 caught fourteen more that the official docs couldn't — they're all listed in the [CHANGELOG](CHANGELOG.md#150--2026-09-15).
4. **Conservative.** Skills tell agents what's safe and what will break. They don't encourage refactors or "improvements" — surgical changes only.

---

## How is this different from Perfex docs?

Perfex's [official documentation](https://help.perfexcrm.com/) tells you the API surface. These skills tell you **what silently breaks**:

- **Docs say** `get_option($key, $default)` works. **Reality:** the second argument is ignored. No warning. Just empty string.
- **Docs describe** custom field columns. **Reality:** the column is misspelled `disalow_client_to_edit` and you must preserve the typo.
- **Docs assume** you read them before coding. **Skills inject** at the moment your AI agent writes the code — no manual lookup.
- **Docs don't cover** production schema drift, FK type mismatches, or `dbforge` auto-prefix traps. **Skills do** — every rule traces to a real incident.

---

## FAQ

### What is Perfex CRM?

Perfex CRM is a self-hosted customer relationship management application built on CodeIgniter 3 and PHP, sold on CodeCanyon and extended through a module system (`modules/<name>/`). Freelancers and agencies customize it with custom modules, payment gateways, client-area themes and PDF templates — the areas these skills cover.

### What is an Agent Skill, and how does it work with Claude Code or Cursor?

An Agent Skill is a `SKILL.md` file with a `description` that tells an AI coding assistant when to load it. When you ask Claude Code, Cursor or Codex for something that matches — "add a Perfex payment gateway" — the tool reads the skill and follows its rules while generating code. Nothing to invoke by hand; the skill fires on the phrase.

### Which Perfex versions are covered?

Tested against **Perfex 2.9–3.4.x** on CodeIgniter 3. Most rules — signed-INT FKs, the `get_option()` trap, the `disalow_client_to_edit` typo, `only_admin` column, jQuery Validate submit-button bug — apply back to **Perfex 2.3+**. Individual skills call out version-specific gotchas where they exist (PHP 8.1 minimum from 3.2.0, session changes in 3.3.0, deserialization CVE in 3.4.1).

### What's NOT covered?

- **Perfex REST API / webhooks** — separate domain, candidate for a future `perfex-api` skill when we have ≥3 real incidents to distill.
- **CodeCanyon third-party modules** — those authors own their conventions; share the module source if you need help with it.
- **Perfex SaaS / multi-tenant forks** — a different product with reshaped schemas. Core gotchas (`get_option`, FK types) often still apply, but table-name / `emails_model` divergences won't be caught.
- **Generic CodeIgniter 3 patterns** — use a general CI3 skill for those. CI3 skills don't know Perfex's column typos, option-layer quirks, or module lifecycle conventions.

### Will this work with Cursor, Codex, or other agents — not just Claude?

Yes. The skills conform to the open [Agent Skills spec](https://agentskills.io/specification) and contain no Claude-Code-specific syntax. Any spec-compliant agent picks them up.

### Can I use these with ChatGPT or another chat assistant?

Yes, manually: paste the relevant `SKILL.md` into the conversation before asking for Perfex code. You lose automatic triggering but keep the rules. [`llms.txt`](llms.txt) lists every skill with a one-line summary so an assistant can pick the right file.

### How were the rules verified?

Two ways. Each rule comes from a production incident on a real Perfex install (3 years, 40+ modules). Then, before every release, `scripts/verify-against-core.sh` greps every function, hook, table, column and config key the skills mention against a Perfex 3.4.0 checkout. The v1.5.0 pass checked 192 references and corrected 14 claims that official docs alone had let through.

### Does this send data anywhere? Any telemetry?

**No.** Plain markdown files loaded into your agent's local context. Nothing phones home. No analytics, no usage tracking. Your Perfex code never leaves your machine.

### Does this need internet access at runtime?

No. Skills are local files; the agent loads them from `~/.claude/skills/` (or wherever you installed them) with no network calls.

### How often is this updated?

We ship in build-in-public mode — tags are public checkpoints of real shipped progress, not frozen pin targets. See [CHANGELOG.md](CHANGELOG.md) for what's landed and [CONTRIBUTING.md](CONTRIBUTING.md#release-cadence--build-in-public) for the release discipline. Most users `npx skills add` (tracks `main`) and get updates as they land.

### I found a Perfex gotcha that isn't here. How do I add it?

[Open a PR](CONTRIBUTING.md) or [file an issue](.github/ISSUE_TEMPLATE/new-gotcha.md) citing the real production bug it came from. Speculative advice gets rejected — every rule here traces to a real incident.

---

## Contributing

PRs welcome. New gotchas should cite a real incident — speculative advice gets rejected. Keep each SKILL.md tight; split into a new skill rather than bloating an existing one. Validate with [`skills-ref validate`](https://github.com/agentskills/agentskills/tree/main/skills-ref) before opening a PR.

## Built by

[Yasser's studio](https://github.com/yasserstudio) — extracted from ~3 years of maintaining Perfex production installs (40+ custom modules across multiple client projects). We got tired of re-explaining the same gotchas to our AI tools, so we encoded them permanently.

## License

MIT. See [LICENSE](LICENSE). Third-party dependencies and their licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Trademarks and affiliation

**This repo is independent and not affiliated with, endorsed by, or sponsored by any of the products it mentions.** All trademarks are the property of their respective owners, referenced here nominatively to describe compatibility.

- **Perfex CRM®** is a product of its respective vendor, sold on CodeCanyon. This repo contains our own prose; we link to `help.perfexcrm.com` rather than mirroring it.
- **Claude™, Claude Code™, and Anthropic®** are trademarks of Anthropic, PBC.
- **Cursor®** is a trademark of Anysphere Inc.
- **Codex®** and **OpenAI®** are trademarks of OpenAI.
- **Agent Skills** and the specification at [agentskills.io](https://agentskills.io/specification) are maintained by the AgentSkills community; this repo implements that spec as a conforming skill collection.

Mention of a product name does not imply endorsement of, by, or any business relationship with that product's vendor.
