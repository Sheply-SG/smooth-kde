# GitHub contribution calendar
Upstream Smooth 0.7.1 has a real contribution heatmap `crates/core/src/feeds.rs: contributions()`, original Windows port reads public HTML. This Linux implementation uses the official GitHub GraphQL contributionCalendar schema or an explicitly exported snapshot of the same schema; it does not call an unofficial scraper. Separate from existing recent public Events feed.

CLI `smooth-kde-core --github-calendar`; config `$XDG_CONFIG_HOME/smooth-plasma/github-calendar.json` (default ~/.config):
```json
{"enabled":true,"mode":"local_export","username":"example","export_path":"/absolute/contributions.json"}
```
or explicitly opt-in to a network request:
```json
{"enabled":true,"mode":"graphql","username":"example","token_file":"/absolute/private-token-file"}
```
Optional both `from` and `to` Gregorian ISO YYYY-MM-DD fields, max ~one year; they are passed to GitHub as start/end UTC instants. Without dates the API chooses its default range; no locally invented year. In local export mode optional configured range must agree with exported reported period when present. The token file must be regular, non-symlink, mode 0600 or stricter, absolute path, ≤512B; a raw PAT-like ASCII alphanumeric/underscore token with one optional ending newline. No auto-discovery, no environment secret, no direct token in config. Never read or test actual user token during development. The owner selects the account and supplies the minimal permitted credential; access to private contributions may depend on GitHub permissions and account settings. No repository names, identity IDs or contribution text are queried/displayed.

GraphQL query:
```graphql
query($login:String!,$from:DateTime,$to:DateTime) {
  user(login:$login) { login contributionsCollection(from:$from,to:$to) {
    startedAt endedAt contributionCalendar {
      totalContributions weeks { contributionDays { date contributionCount contributionLevel weekday } }
    }
  } }
}
```
Export is the exact JSON response envelope data.user.login / contributionsCollection / contributionCalendar. Example abbreviated:
```json
{"data":{"user":{"login":"example","contributionsCollection":{"startedAt":"2026-01-01T00:00:00Z","endedAt":"2026-01-01T23:59:59Z","contributionCalendar":{"totalContributions":0,"weeks":[{"contributionDays":[{"date":"2026-01-01","contributionCount":0,"contributionLevel":"NONE","weekday":4}]}]}}}}}
```
Date/count/level/total all validated. Unknown enum, duplicate/inconsistent dates, invalid count, mismatched total/login or GraphQL errors yield unavailable. Observed cells only: missing dates/week columns remain blank, not zero; total must equal sum of observed counts; `complete` true only if reported period exists and actual exported days cover every date. No repository inference, no manufactured contribution counts.

JSON contract:
```
{available:true, mode:"contribution_calendar", source:"github_graphql"|"local_graphql_export", user,
 total, observed_days,complete,first,last,period_from,period_to,week_count,
 weeks:[{index,days:[{date,count,level,weekday}]}]}
```
Week index from observed/reported period's first Sunday, weekday 0=Sunday to 6=Saturday. Levels 0–4 are official ContributionLevel enums, not recomputed from counts. Max54 weeks, 367 dates, 1MiB result. Unknown/error only `{available:false,reason:...}`, no raw errors, token/path or response dumps. 
Fixed HTTPS api.github.com/graphql, certificate validation default, disabled curlrc/proxy/redirect (HTTP 200 required), explicit body via GraphQL variables, Authorization header via curl stdin only, no token in argv/env/output/log/UI. Bounded timeout and response. No network request was performed during development/tests; live authenticated API schema/rate limit not independently exercised.

## UI integration
- Add `property var githubCalendar:({available:false})` in root, include `root.request("--github-calendar")` in existing 15min feed timer and handle command response. No network without separate enabled+graphql+token config; local export mode is read-only. 
- Replace current recent-events home card with `GitHubCalendarPane { calendar:root.githubCalendar; recentEvents:root.github }`. Existing public-events request remains independent, explicit existing config and distinct fallback label; no raw events converted to contributions.
- Existing island count should prefer valid exact calendar.total; otherwise existing event count explicitly labelled public events. Do not equate 100 public events with a year of contributions.
- Copy standalone QML and merge nine EN override entries from scripts/en-github-calendar-overrides.tsv into en-overrides.tsv. RU strings literal i18n; preserve original current labels. The heatmap uses actual week/day records, unknown cells transparent, actual zero colored separately, official levels green shades, actual month labels, date/count hover tooltip, compact responsive cell size and horizontal scroll for narrow area. Fallback explicitly identifies recent public events.
- Add a system setting/help label that explains separate config if desired; no token field in UI. Do not expose source path/token or add a credential browser workflow.

## Tests
Seven Rust synthetic tests: correct dates/counts/levels/weekday/total; invalid enum/counts/duplicates/period and login; actual missing cell not invented; explicit date range; local export/token permissions & symlink rejection; fixed endpoint/transport args without secret. Actual CLI verified on synthetic 53-week export with 365 observed days, total727 and one unknown blank: available true, complete false; no config yields unavailable. Separate actual external network integration not tested by design.
