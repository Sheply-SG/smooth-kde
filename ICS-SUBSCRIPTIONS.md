# Optional read-only HTTPS iCalendar subscriptions

Original Smooth 0.7.1 `crates/shell/src/jobs.rs: calendars()` accepts local ICS paths and private HTTPS .ics addresses, fetches with a 32 MiB cap, stores last valid copies and parses ~60 past / 370 future days. This port uses the same existing upstream `ics::events`, recurrence/timezone handling and `ics::whole` completeness check, shared with the existing local file adapter. Intentional differences: max3 feeds, 4MiB each, 93-day requested view range, no persistent remote calendar cache or stale offline copy, no write/edit, no account discovery. Unavailable feeds remain unknown; partial success is visibly marked. Native CalDAV is NOT implemented by HTTPS ICS subscription: KOrganizer/Akonadi is the explicit user-managed fallback for CalDAV accounts and event creation/editing.

## Explicit configuration
`$XDG_CONFIG_HOME/smooth-plasma/calendar-subscriptions.json` (default ~/.config):
```json
{"enabled":true,"subscriptions":[{"label":"Holidays","url":"https://calendar.example/public/holidays.ics"}]}
```
For a private ICS subscription URL (often a capability secret including path/query), put the complete HTTPS URL in an explicitly selected absolute regular file with permissions 0600 or stricter, not in ordinary config:
```json
{"enabled":true,"subscriptions":[{"label":"Work","url_file":"/absolute/private-calendar-url"}]}
```
If provider requires a Bearer token, optionally add `"bearer_file":"/absolute/explicit-private-token"` (regular non-symlink 0600 or stricter, one raw token line). No Basic credentials or cookies; never embed username/password in URL. Exactly one of url/url_file per feed; private URL file supports query string, public URL config disallows query to reduce inadvertent secret exposure. Public URLs may use percent-encoded calendar IDs; no fragment, userinfo, raw controls/quotes/backslashes, malformed percent escapes; direct HTTPS ASCII DNS host/IPv4, optional numeric port. Redirects (including same-origin) not followed. Select direct feed URL. Do not select any account database or credential folder. Up to 3 unique safe labels, per-file size bounded, file paths absolute; no secret scanning. The app does not create token/URL files or store any copy of remote response.

CLI:
```
smooth-kde-core --calendar-subscriptions 2027-01-01 2027-02-01
```
End date exclusive, max93 days, exact Gregorian ISO range. Disabled/absent/invalid config returns unavailable without network. Config and all explicit feed settings validated before a network request. Curl fixed binary with strict HTTPS/TLS system CA validation, only HTTP 200, no curlrc, proxy, redirects or inherited credentials; URL and optional Authorization header sent via stdin curl config, never argv/env/log/UI. Bounded 4 MiB each, 4s connect / 9s transfer / 12s outer timeout, at most three sequential feed requests. Reject non-calendar or truncated response. No persistence, no network on QML rendering by itself.

Output:
```
{available:boolean, partial:boolean, total:number, truncated:boolean,
 events:[{title,place,start,end,all_day,link,source}],
 sources:[{label,available,count}]}
```
Source label comes from explicit config, no private URL/path/token. count=null for failed feed, not zero; total is sum of successfully parsed observations, not a count for unavailable feeds. available true if any feed parsed (including valid empty feed), partial true when some but not all succeeded. Max500 returned events sorted by start/end/title/source across feeds; duplicates across distinct feeds preserved as separate observations because parser does not expose UID for cross-feed identity. Link continues existing meeting host allowlist, only explicit user click may open it. All raw remote event titles/places and source labels must be rendered as Text.PlainText; never auto-open links/attachments. Unknown status reason generic; no diagnostics include URL or token. All failed => available:false with individual source status. No old events silently passed as fresh.

## UI integration (standalone component)
Add new KConfig `calendarSubscriptionsEnabled` boolean default false. User checkbox and explicit config enabled:true are separate opt-ins. In root maintain `subscriptionStatus`, `subscriptionEvents`, `subscriptionBusy`, `subscriptionCheckedOnce`, `subscriptionRequest`. 
- On explicit checkbox enable, set KConfig and call range refresh for current visible calendar (Gregorian ISO first/last; alternate calendar uses actual 42-day range). On disable clear remote events/status, ignore pending response; no further fetch. Bounded in-flight request may finish; do not merge disabled result. 
- On explicit refresh or month navigation when enabled, call `--calendar-subscriptions <first> <last> <numeric-generation>` (the optional validated nonce prevents executable DataSource same-command cache replay) and accept only response matching current request/range and still enabled. Optional slow refresh timer only when enabled; no default startup network. Keep local event flow independent. Merge `externalEvents.concat(subscriptionEvents)` in day-event display, distinguish source labels, preserve calendar range and source availability. Clear failed/stale results rather than display as fresh. Existing user-local file parser remains unchanged behavior.
- Add `CalendarSubscriptionPane { syncEnabled:Plasmoid.configuration.calendarSubscriptionsEnabled; busy:root.subscriptionBusy; checkedOnce:root.subscriptionCheckedOnce; status:root.subscriptionStatus; onSyncToggled:enabled=>root.setSubscriptionEnabled(enabled); onRefreshRequested:root.refreshSubscriptionRange(); onNativeCalendarRequested:root.perform("calendar") }`. The QML emits signals only, never takes URLs/credentials, never starts a network process directly. Shows checked/unknown/failed/partial states, per-feed counts and KOrganizer fallback. 
- Merge 13 new EN labels from scripts/en-ics-subscription-overrides.tsv into en-overrides.tsv; existing labels reused. The separate staging wiring patch now implements this exact KConfig/main.qml integration, with single-flight request queue and generation-unique command source; master remains unchanged.

## Tests and limitations
Five new Rust tests use synthetic response injection (no live server/network): URL policy and injection rejection, fixed no-secret transport argv, complete/truncated UTC/recurrence parser and range checks, disabled/no-fetch, partial feed success, private file 0600 and symlink rejection, and no secret URL/token/path output. Existing shared local adapter/ICS parser regression tests run. Actual CLI verified only on disabled/invalid-range cases; successful transfer is injected into the same sample implementation, real HTTPS provider behavior and CalDAV are not tested by design. No persistent cache unlike original.

## Final integration evidence
The complete staged wiring (separate ics-subscription-wiring.patch) passed a real isolated Plasma Viewer fixture with injected delayed backend responses: default disabled, A→B→A while A in flight, latest A response merged with local events, and disable during fetch discards late result. Generation-unique numeric CLI nonce (instance+generation, ≤32 digits) prevents same-command executable DataSource cache replay, even across panels. Three synthetic calls only, B coalesced before dispatch. Standalone pane fixture also passed disabled/enable/refresh/partial/failure/native-fallback markers. Actual final CLI returns unavailable for missing config with valid nonce; disabled and invalid range also verified. Viewer logs in staging only, no real calendar/network/desktop changes.
