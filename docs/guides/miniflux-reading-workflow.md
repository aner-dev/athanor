# Miniflux reading workflow: measure first, read by category

This lane is read-only measurement plus reader navigation. It does not mark
entries read, change retention, wipe data, add feeds, add users or touch live
services. The subscription list stays in `apps/miniflux/config/feeds.yaml`; the
reader is for reading, starring and history review.

## Why 1,500 unread after 15 minutes is not 1,500 new entries

A fresh import asks each feed for the history it still exposes. Thirty or so
feeds with several weeks of retained archive can easily contribute ~1,500
items on the first poll. Those entries were *published earlier*; they are
*unread now* because this Miniflux user has never seen them. "Unread" is a
per-user state, not a publication timestamp.

At the guessed 20–30 forward entries/day, 1,500 items would take roughly
50–75 **days** to accumulate. Fifteen minutes of live publication cannot
produce that backlog. Treat the first number as imported feed history, not as
evidence of a broken fetch loop or a firehose. No bulk mark-read, retention
change or wipe is authorized on the strength of that number alone.

## Measure the rate locally, on this instance

```sh
MINIFLUX_API_KEY=... scripts/miniflux-unread-report.sh --report --days 30
MINIFLUX_API_KEY=... scripts/miniflux-unread-report.sh --check
```

The script makes three GET calls (`/v1/categories`, `/v1/feeds` and
`/v1/entries?status=unread&limit=1`) and sends the key only through curl's
config stream, never argv. It prints:

- `total_unread` from `X-Total-Count` — the authoritative unread total;
- one `category` line per category with its feed count and summed unread;
- one `feed` line per feed with its unread count (never its URL or password);
- `window_days`, `entries_per_day` and `triage_budget_per_day`.

`entries_per_day` is `ceil(total_unread / window_days)`: the rate needed to
**clear the existing backlog** in that window. `triage_budget_per_day` adds
10% headroom and rounds up. Both are planning numbers, not measured arrivals.
`--check` additionally compares `X-Total-Count` with the sum of the feed unread
counts and exits 1 on mismatch — a useful drift alarm, not a mutation.

To get the **forward arrival rate**, take two snapshots without reading
anything in between: `total_unread(B) - total_unread(A)` divided by the days
between them is the local entries/day. If entries were read during the
interval, add that count back before dividing. For a per-domain view, repeat
the same subtraction on a category's unread line. A UI publication-date filter
gives a cross-check; the script deliberately does not fetch entry dates.

There is no defensible public "RSS minutes/day average" to copy here. Feed
cadence, retained archive depth, topic mix, one person's reading speed, hidden
categories and duplicate sources all change the answer, and no published
number is measured against *these* 22 feeds. Measure this instance or say the
rate is unknown.

## Categories navigation and one-click links

In the authenticated Miniflux reader, use the **Categories** section of the
left sidebar. Clicking a category filters the unread list to that one reading
domain. `hide_globally: true` (currently Anime / Manga) removes a category from
the global unread stream; it does **not** remove the sidebar link, so it stays
one click away.

Bookmark the sidebar link for each domain you actually read. Miniflux's
category view is a `/category/<id>` route, and the report prints the exact
`category id=` values for this instance. Bookmark links produced by the UI
rather than copying another deployment's ids. From the operator's vocabulary:
"Linux / Updates / News / Cybersecurity News" maps to the visible Tech / AI /
Cyber, Breaking Events and Security Advisories categories; Anime / Manga to
the hidden one; politics to Politics / Diplomacy; economics to Macro & Central
Banks. Empty categories stay empty until a separate source-coverage slice
adds verified feeds.

## Politics/economics overlap (ADR-141)

- One Miniflux user, one instance. Reading domains are categories, not extra
  Authelia users, API keys or instances.
- **One category per feed.** A feed that mixes politics and macroeconomics
  stays in exactly one category, chosen by its primary subject. Do not add the
  same URL to both categories: that duplicates entries and state.
- Overlap is handled at reading time: open the politics and macro bookmarks in
  the same session. It is not handled by duplicating subscriptions.
- `politics_diplomacy` and `macro_data_cb` are visible by default; deliberate
  domains use `hide_globally: true`. No new users, no duplicate feeds, no bulk
  mark-read and no wipe.

See [ADR-141](../adr/141-miniflux-domain-profiles.md) for the decision and the
rejected multi-user/multi-instance options, and
[Miniflux RSS setup](miniflux-rss-setup.md) for the current feed baseline.
