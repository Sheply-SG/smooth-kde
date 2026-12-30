# Explicit provider metadata folders
This extends 0.31's filename-only candidate discovery and per-file approve list.
Nothing reads provider configuration, credentials, email, user IDs, transcripts,
or a provider API. Files must be user-authorized, dedicated projections under
a chosen local directory, not actual provider configs. Filename alias is chosen
by the user and is not an account identifier.
- `codex--demo.smooth-codex-account.json`: schema smooth-codex-account-v1,
  observed_at epoch, account null or type and optional planType only.
  Uses the safe subset of the official GetAccountResponse; omit email,
  workspaceName, userId, routing information. A profile snapshot is not a
  confirmation of live login or billing entitlement.
- `codex--demo.smooth-codex-limits.json`: schema smooth-codex-limits-v1,
  observed_at epoch, rateLimits with limitId codex and primary/secondary
  objects (usedPercent, windowDurationMins, resetsAt). Do not include
  accountId, credits, model names, or other fields. No live API.
- `claude--demo.smooth-claude-statusline.json`: schema smooth-claude-statusline-v1,
  observed_at epoch, rate_limits with five_hour and/or seven_day, each
  used_percentage and resets_at. No raw statusline input, no session information.
  An already trusted statusline exporter can intentionally emit only these
  fields. Missing windows aren't inferred. No exporter is installed or run.
Unknown fields reject the entire source. Existing summary format takes
precedence over a native quota projection for the same provider/alias.
Only Codex profile metadata is supported; other native account identities
are unavailable without a user-authorized metadata interface. No automatic
sign-in, auth profile scan, or wide OAuth scopes.

Provider references:
- https://github.com/openai/codex/blob/main/codex-rs/app-server-protocol/schema/json/v2/GetAccountResponse.json
- https://github.com/openai/codex/blob/main/codex-rs/app-server-protocol/schema/json/v2/GetAccountRateLimitsResponse.json
- https://code.claude.com/docs/en/statusline

## Music
The explicit two-step Spotify search opens its web player search URL with
only the currently selected title and artist. It does not retrieve any
lyrics, load provider data, start playback or call any API. The user can
view lyrics in Spotify where offered; the Smooth LRC renderer remains
limited to approved user-provided files. No submission/network before the
second explicit click, no account configuration, no tracking history.
- https://support.spotify.com/us/article/search/
- https://support.spotify.com/uk/article/lyrics/
