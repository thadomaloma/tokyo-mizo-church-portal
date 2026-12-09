# Tokyo Mizo Church Finance

The finance app of Tokyo Mizo Church, Japan. The church's finance team records
Sunday offerings, income and expenses, prints expense vouchers, closes each
month and exports reports, from a laptop or a phone.

<p>
  <img src="docs/dashboard-preview.png" alt="Dashboard on a laptop: total balance card, this month's income and expenses, cash flow chart and budget progress" width="72%">
  &nbsp;
  <img src="docs/mobile-preview.png" alt="The same dashboard on a phone, with the bottom navigation bar" width="22%">
</p>

Version 2.2 · Built with Ruby on Rails 8 and SQLite · Developed by Maloma Thado

## What it does

**Recording**

* Income, expenses and transfers between Cash and the bank account, which can
  carry the bank's own name (e.g. "Yucho Bank"). Transfers move money between
  accounts and never count as income or expense.
* Sunday offering form: every giving category on one screen, totalled as you type.
* Monthly bills form: the bills paid every month (rent, utilities, love gifts)
  on one screen, filled in with last time's amounts; bills already entered
  that month are flagged so nothing is recorded twice.
* Expense vouchers numbered per year (EXP-2026-0001, …) and printable as an A5
  payment voucher with the amount in words and signature lines.
* Receipts: a photo (straight from the phone camera, shrunk before upload)
  or PDF kept with any entry, up to 5, stored in the R2 bucket under
  `receipts/`. Only pictures and PDFs are accepted, judged by the file
  itself; like entries, receipts are locked once the month is closed.
* Change history on every transaction, and an Activity page listing every
  entry added, changed or deleted, months closed or reopened and budget
  changes (who, what and when).

**Overview**

* Home: total balance, Cash and Bank, this month against last month, cash
  flow and spending-pace charts, this year so far against the same days of
  last year, budget progress and recent activity.
* Accounts: balance over time and each account's money in and out.
* Yearly budget with both sides: expected income and planned expenses, by
  group and category, each line with an optional note. It shows whether the
  year balances (planned and so far), can start from last year's budget or
  actual figures, is a draft until the committee's approval is recorded
  (which locks it), and downloads as a PDF for the meeting with last year's
  budget and actual beside it.
* Categories in groups. The Chairman and Secretary can add categories, move
  them between groups, and hide ones the church does not use (their history
  stays in every report).

**Month end and reports**

* Monthly statement with opening and closing balances. Closing a month locks
  its entries until someone who manages the unit reopens it.
* Month-end account check: enter the bank statement's closing balance and
  the cash counted; the monthly report says whether each matches the app,
  or by how much it differs and what that may mean. An account not checked,
  or one that differs, is pointed out before closing (it doesn't stop it).
* Reports for any range of months: by category, by month, tithe and offering.
  Download as PDF or Excel. Admins can also report on all units together.
* Yearly report (PDF) for the year-end meeting: opening and closing balance,
  income and expenses by category against the budget and the year before,
  month by month, with signature lines.
* Opening balances are money brought forward: reports show them apart from
  income.

**Finance units**

The Main Church Finance ledger exists from the start. Departments and funds
(for example a building or mission fund) can be added in Settings when they
start keeping their own money; each has its own ledger, categories and
vouchers.

**Phones**

* Installable on the Home Screen (PWA), with an offline page.
* Bottom navigation bar with a central "Add transaction" button; larger text,
  fixed 100% zoom.

## What's new

**2.2** · 9 November 2026

* A refined design that keeps the indigo/violet brand: the sidebar is deep
  indigo, every page has a faint indigo glow at the top, and cards have a
  softer border and shadow.
* Home: the balance card is a deeper indigo with its four actions in a
  tidy 2 × 2 grid; cards in a row end level; "Add to your phone" is a slim
  banner.
* Forms and Settings line up under the page title; money boxes have no
  spinner arrows; page header buttons stay on one row.
* A new sign-in page in the same style.

**2.1** · 9 November 2026

* Home compares this year so far with the same days of last year.
* Activity page (More menu): every entry added, changed or deleted, with
  months closed or reopened and budget changes.
* Monthly bills form and a yearly report PDF.
* Change password in Settings; Categories in the More menu; the Utilities
  category now includes Wifi.
* Reports show opening balances apart from income.
* The 2025 Excel cash book was brought in (`finance:import_cash_book`).
* Fixes: the chosen finance unit stays selected across pages; long notes no
  longer push the edit and delete buttons off screen; search finds % and _
  as typed; a closed month's report hides edit and delete.

**2.0** · 16 October 2026

* The finance app on SQLite: income, expenses and transfers, Sunday
  offerings, expense vouchers, monthly closing, yearly budgets, reports as
  PDF or Excel, finance units, phone app (PWA) and backups to Cloudflare R2.

Settings → About shows the version and when the running copy was updated.

## Who can do what

| Role | Access |
| --- | --- |
| **Chairman**, **Secretary** | Everything: all units, users, finance units, categories, backups |
| **Treasurer**, **Finance Secretary** | Per unit, as assigned in Settings → Finance units & access |

Within a unit, a person is a **Treasurer** or **Finance Secretary** (can add,
edit and delete entries, close and reopen months, edit budgets) or a
**Viewer** (read only). Records of other units stay hidden.

## Security and backups

* Sign-in is limited to 10 attempts per IP address in 3 minutes, and password
  reset requests to 5 in 15 minutes.
* Two-step sign-in (Settings): after the password, a 6-digit code from an
  authenticator app, with ten one-time recovery codes for a lost phone.
  Each code works once; five wrong codes or five minutes mean starting
  again. Home asks the Chairman, Secretary and treasurers to turn it on,
  and the Chairman or Secretary can turn it off for someone who lost their
  phone. The secret is encrypted with a key derived from SECRET_KEY_BASE,
  so changing that key means setting two-step sign-in up again.
* Sessions end after an hour without use, unless "Remember me" was ticked.
* Ten wrong passwords lock an account for an hour. The Chairman or Secretary
  can unlock it sooner by saving the user in Settings.
* A Content Security Policy only lets the app's own scripts run. HTTPS only;
  passwords need at least 12 characters.
* Closed months cannot be changed, and every transaction keeps an audit trail.
* **Backups** of the whole database, gzipped and encrypted with
  `BACKUP_PASSPHRASE`, are uploaded to a Cloudflare R2 bucket, so a copy
  always lives outside the server:
  * every night at 11pm (Tokyo) when finance records changed that day;
  * every Sunday at 11pm regardless, so there is a copy at least weekly;
  * whenever an admin presses "Send backup now" in Settings.

  Settings shows whether backups are on and when the last one was taken.
  The copy is taken on its own connection, so people can keep working, and a
  copy that did not finish is never uploaded. After each upload the app
  downloads the copy again, decrypts it and opens it as a database (a
  restore test); the R2 key needs read as well as write access for that.
  Home warns the Chairman and Secretary when backups are off, when none has
  been sent for 8 days, or when the last one could not be opened.
* **Problems**: errors a page or a background job could not handle are kept
  in the app (Settings → Problems, with a notice on Home for the Chairman
  and Secretary), since Railway's Hobby plan blocks email alerts.

### Opening and restoring a backup

Download the file from the bucket in the Cloudflare dashboard (R2 → the
bucket → the newest `tmc-backup-YYYY-MM-DD-HHMM.sqlite3.gz.enc`), then on any
computer with OpenSSL:

```sh
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -md sha256 \
  -in tmc-backup-YYYY-MM-DD-HHMM.sqlite3.gz.enc -out backup.sqlite3.gz
gunzip backup.sqlite3.gz
```

To restore on Railway (anything entered after the backup is lost):

1. Upload it over the live database:
   `railway volume files upload backup.sqlite3 /production.sqlite3 --overwrite`
2. Delete `/production.sqlite3-wal` and `/production.sqlite3-shm` from the
   volume, so SQLite does not replay the old write-ahead log onto the restored
   file.
3. Redeploy straight away.

## Technology

* Ruby 4.0, Rails 8.1
* SQLite: one database file holds records, cache and background jobs; no
  database server
* Hotwire (Turbo and Stimulus), importmap, Tailwind CSS 4
* Devise (sign-in, password reset, lockout), audited (change history)
* Prawn (PDF), caxlsx (Excel), Chart.js (charts)
* Solid Queue (backups and other background jobs) and Solid Cache
* Cloudflare R2 for backups (S3 API, signed with aws-sigv4)
* Minitest and Capybara; CI runs tests, browser tests, RuboCop, Brakeman,
  bundler-audit and importmap audit on every push

## Running it locally

```sh
git clone git@github.com:thadomaloma/tokyo-mizo-church-portal.git
cd tokyo-mizo-church-portal
bundle install
SEED_ADMIN_EMAIL=you@example.com \
SEED_ADMIN_PASSWORD='<a long unique password>' \
SEED_ADMIN_NAME="Your Name" \
bin/rails db:prepare
bin/dev
```

`db:prepare` creates the database, the Main Church Finance ledger with its
categories, and the first account. Open <http://localhost:3000> and sign in
with that account (a Chairman).
The seed password is only applied when the account is first created; to change
it on purpose, run the seed once with `RESET_SEED_ADMIN_PASSWORD=true`.

Run the checks CI runs:

```sh
bin/rails test test:system
bin/rubocop
bin/brakeman
bin/bundler-audit
bin/importmap audit
```

## Deploying

The app is one Docker image and one persistent folder, `/rails/storage`, which
holds the SQLite database. On boot the entrypoint runs `db:prepare`, which
applies any new migrations.

It runs on Railway: pushing to `main` deploys, and `.railway/railway.ts`
describes the service and its volume (preview changes with
`railway config plan`). Any host that can run a container with a persistent
volume works the same way.

Variables:

| Variable | Purpose |
| --- | --- |
| `RAILS_MASTER_KEY` or `SECRET_KEY_BASE` | Rails secrets |
| `APP_HOST` | Public host name for links in emails (falls back to Railway's domain) |
| `GMAIL_USERNAME`, `GMAIL_APP_PASSWORD` | Password reset emails (optional `MAILER_FROM`). Railway's Hobby plan blocks SMTP, so these only work on Pro or another host |
| `SOLID_QUEUE_IN_PUMA=true` | Run background jobs inside the web process |
| `BACKUP_PASSPHRASE` | Encrypts backups; keep it in a password manager. No passphrase, no backups |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` | The Cloudflare R2 bucket for backups (an API token with Object Read & Write on that bucket only) |

Never set `DATABASE_URL`: the app refuses to start with it, so a linked
database cannot replace the SQLite file by accident. Do not leave
`SEED_ADMIN_PASSWORD` set after the first seed.
