# AI native metadata adapters, Smooth 0.7.1 upstream parity

Existing CLI `--ai-status`, opt-in `~/.config/smooth-plasma/ai-status.json`.
No change to existing --quotas adapter. Per account config:
```json
{"enabled":true,"accounts":[{"provider":"copilot","account_label":"Work","limits_format":"orca_history","limits_export":"/absolute/approved-orca-history.json","status_format":"copilot_event_metadata","status_export":"/absolute/approved-copilot-metadata.json"}]}
```

All input paths explicitly selected, bounded regular non-symlink files, no scans, no direct provider API/CLI/DB connections, no model invocation. This program never opens a native transcript. The metadata export producer is separately supplied by the user/workflow: the adapter does not generate or scan it. Do not select any file containing prompts, credentials, titles, arguments, or full conversation/tool content. Unknown formats unavailable. The exported data is not authenticated, so treat source timestamps as declared observations.

## Limits
- Existing `codex_rate_limits`: native Codex app-server account/rateLimits/read JSON reply export. No actual RPC call.
- `codex_event_metadata`: standalone **sanitized** native event shape:
  `{"type":"event_msg","timestamp":1700000000,"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":30,"window_minutes":300,"resets_in_seconds":500}}}}`.
  Not JSONL; no raw session file. Only account limit ID accepted, no token counts or prompt text.
- Existing `claude_status`: Claude status-line rate_limits.five_hour/seven_day.
- `claude_usage_report`: one sanitized usage_report.rate_limits JSON object with limits array, group=session/weekly/monthly, percent, resets_at, optional scope.model/surface.display_name (not emitted), optional extra_usage allowance. No /usage command or raw stdout history.
- `claude_app_usage`: native desktop usage snapshot shape `{"samples":[{"t":1700000000000,"u":{"fh":15,"sd":32}}]}` (t milliseconds), picks newest. Reset not provided: no extrapolated reset, remaining becomes unknown once full duration elapsed after observation.
- Existing `t3_usage_cache`: native usageLimits.windows + checkedAt for explicit T3 cache.
- `orca_history`: native Orca `{"series":{"host|provider|account|weekly":{"windowMinutes":10080,"points":[[seen,used,resets_at]]}}}`; matches configured provider, selects most recently observed account as upstream, omits host/account identity, latest valid point for each series, independent observation timestamp per window. Standard labels and anonymous scoped ordinal labels only. Orca is an aggregator, not an actual provider: set provider=codex,claude,opencode,copilot,gemini,antigravity,t3 or other (exact native Orca key). No guarantee each provider is present. If not, unavailable. Generic antigravity scope labels intentionally omit actual model group names.
- Provider-agnostic `smooth_summary_v1` unchanged.

The actual output is existing account/window/schema with additional window.observed_at, stale reset-free snapshots produce remaining:null. Pace only if timestamp, known reset/duration, freshness and elapsed-data thresholds are satisfied. No fabricated zero at reset. Limit shapes based on upstream crates/core/src/usage.rs, usage/asked.rs, usage/orca.rs.

## Agent status
All metadata outputs are aggregated counts, no IDs/titles/text/links, do not claim new per-session completion from count changes. producer must supply timestamps and liveness as indicated. Existing `smooth_agent_status_v1` works for all providers. New status formats:

### T3: `t3_projection_metadata`
```json
{"schema":"smooth-t3-projection-metadata-v1","observed_at":1700000000,"rows":[{"id":"local-opaque-a","parent_id":null,"status":"running","request":"","queued":false,"background":[]},{"id":"local-opaque-b","parent_id":"local-opaque-a","status":"running","request":"user_input","queued":false,"background":[]}]}
```
This is a user-selected export of **metadata columns** based on upstream crates/platform/src/agents.rs THREADS SQL:
thread_id, parentThreadId (only subagent), run.status, queued existence, pending runtime request.kind, pendingBackgroundTasks projected to only needsUserAction/awaited/kind. Omit title/project/run ID/message data and all other task fields. Parent/child relation internally propagates waiting child to working root as crates/core/src/agents.rs. completed + queued/awaited/subagent/background task is working; unknown state remains unknown. Exporter should filter active/nonarchived/nondeleted threads in recent two days, as upstream.

### OpenCode v2: `opencode_v2_metadata`
```json
{"schema":"smooth-opencode-v2-metadata-v1","observed_at":1700000000,"rows":[{"id":"opaque-a","parent_id":null,"time_updated":1699999999000,"time_busy":1699999998000,"time_idle":null,"idle_outcome":"","time_archived":null,"question_running":true}]}
```
Export only native session_v2 id/parent_id/time_updated/time_busy/time_idle/idle_outcome/time_archived and boolean question_running. Source upstream crates/platform/src/opencode.rs SESSIONS SQL (question_running computed by EXISTS on session_part where type=tool, JSON name=question, state.status=running; no text output). Lifecycle uses native milliseconds, busy for recent half-day only, archived and >2-day rows excluded, parent propagation. Older pre-v2 OpenCode DB inferred lifecycle via message data; not supported here because it would need last-message inspection. No automatic DB connection.

### GitHub Copilot: `copilot_event_metadata`
```json
{"schema":"smooth-copilot-event-metadata-v1","observed_at":1700000000,"sessions":[{"alive":true,"complete":true,"events":[{"type":"assistant.turn_start"},{"type":"assistant.message","data":{"hasToolRequests":false}},{"type":"assistant.turn_end"}]}]}
```
Metadata-only projection of native events.jsonl state machine (crates/core/src/copilot.rs). Exporter supplies actual liveness (alive bool based on authoritative process/session metadata) and whether events include complete history. Strip raw content, prompt, args, tool output, workspace, title; allowed event fields type/id/agentId/data, data fields requestId/toolCallId/toolName/hasToolRequests/alreadyInUse; toolRequests reduced to boolean only. Models completion, waiting permission/question, subagent caveat, abort/error/shutdown/resume. Unknown liveness never implies waiting/working. Never open raw events.jsonl here. 
All three new metadata projection formats reject extra fields rather than interpreting arbitrary objects. No direct Codex/Claude native session-completion metadata format verified in supplied upstream. Canonical exporter required for those two. Orca has usage history only; no direct session completion source.

## Tests
Synthetic tests for latest Orca account/provider/filter/timestamps, native Codex/Claude report/history, T3 waiting propagation, OpenCode v2 lifecycle, Copilot state machine and refusal of raw-content fields. No live user file accessed during development/tests.

## Explicit local target navigation and aggregate export (KDE extension)
The AI pane's "Choose task export" is independent from the periodic aggregate --ai-status feed. It accepts a manually selected, dedicated metadata-only JSON file. Smooth does not create, discover, scan, query or authenticate provider history, account data, workspaces, databases or sessions. The producer must supply already-known local workspace paths and native IDs from its own authorized metadata workflow. Do not select raw logs, transcripts or app databases. The selection stays in memory only until the AI pane is closed or reset.

Example (replace synthetic values and observation timestamp yourself):
```json
{"schema":"smooth-agent-targets-v1","observed_at":1800000000,"rows":[{"provider":"t3","task_id":"01234567-89ab-cdef-0123-456789abcdef","environment_id":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","local_workspace":"/home/example/authorized-project","local":true,"status":"waiting"},{"provider":"opencode","task_id":"ses_abcdef012345","local_workspace":"/home/example/authorized-project","local":true,"status":"working"}]}
```
Only those exact keys; no labels/titles, URLs, credentials, command or prompt fields. observed_at is Unix seconds, must not be >30 seconds in the future; action tokens expire when observation is older than 24h. At most 64 rows / 128KiB source. File must be a regular non-symlink .json owned by the current non-root user and not writable by group/others; path chain cannot contain symlinks. Workspace directory must exist at an absolute non-symlink path owned by this user, not group/world writable. local:true is an explicit producer assertion (not independently authenticated). Accepted statuses working/waiting/done/failed/idle/unknown. Native task/environment UUIDs for T3; OpenCode ses_ ID; other provider formats deliberately conservative. Scope of validation is supplied snapshot identity, provider-specific ID syntax, local folder and known system launcher, not a live check that the provider still has the task. Revalidation on every open compares a source content + inode/mtime/ctime fingerprint and row token; changes require reload.

CLI path arguments are hex-encoded absolute UTF-8 paths, using existing apps::unhex length limits.
- --ai-targets SOURCEHEX [GENERATION]: return provider/status/ordinal + opaque freshness token, no raw workspace, task/environment ID, title or URI.
- --ai-target-open SOURCEHEX TOKEN task|workspace: only after explicit selection/confirmation. Native task route limited to T3 Code (t3code://threads/ENV/THREAD) and OpenCode (opencode://session/ID); no URL query, prompt, resume, send, API or model invocation. Requires exact known system Desktop Entry ID in /usr/share/applications with scheme MIME and Exec of expected provider executable + %u/%U only, canonical root-owned executable and no writable components, invoked directly with one generated URI argument (never shell). Unsupported/older/other-provider/flatpak or user-only launchers fail closed. Alternative: explicitly open verified directory with known system Dolphin, if available. App's actual navigation/focus not claimed from process spawn.
- --ai-target-export SOURCEHEX DESTHEX: explicit aggregate-only JSON save, schema smooth-agent-counts-v1, observation timestamp + counts grouped by provider/status; no IDs, paths, tokens or user labels. Creates new .json with mode 0600, refuses to overwrite.

Verified contracts: original Smooth 0.7.1 crates/platform/src/agents.rs link and opencode.rs link, crates/shell/src/acts.rs Act::Agent; T3 official https://github.com/pingdotgg/t3code/blob/main/packages/shared/src/promptLinks.ts (thread path, no new-thread or prompt route used), OpenCode project issue https://github.com/anomalyco/opencode/issues/6232 and Linux navigation limitation https://github.com/anomalyco/opencode/issues/75900. Some installed versions lack/fail native navigation; manual workspace fallback remains. No real provider app launched during tests.

## Optional completion capsule (0.23)

The local capsule supports completion events only from an explicitly selected
`smooth_agent_status_v1` metadata export. Set `"completion_pill":true` for the
account in ai-status.json and enable **Завершения ИИ в капсуле** in the AI page.
Both gates default off. No external API or system notification is sent.

The same selected normalized status file may include:
```json
{"schema":"smooth-agent-status-v1","observed_at":1700000002,"sessions":[],"completion_events":[{"id":"opaque-event-0001","status":"done","at":1700000001}]}
```
Event IDs must be unique stable opaque identifiers (8–64 ASCII alphanumeric,
hyphen or underscore). Publish only distinct **actual completion transitions**;
status must be done or failed, timestamp at or before observed_at. Do not send
titles, prompts, content, commands, account IDs or credentials. At most 64
events per account snapshot. Export producer supplies accurate timestamps.
The adapter emits only a non-reversible-to-the-UI local hash token, status and
time; hashing is a local dedup convenience, not a privacy boundary, so use opaque
IDs. No raw ID or path emitted.

First healthy snapshot, toggling on, or recovered source establishes baseline
without replay. Only fresh events strictly newer than the last observation can
show in the capsule; stale/out-of-order snapshots and repeated IDs are
suppressed. Poll interval 30s; acceptance window 120s; display timeout 15s.
Dedup bounded in memory, no storage or history on disk. Existing priority
of timers, privacy, notifications, downloads, updates and waiting agents
is preserved. A completion click opens the AI page. Only aggregate count shown.
Native provider status snapshots without explicit normalized events continue
their existing aggregate display; no completion is invented for them.

## Optional balance and quota presentation (0.26)

Balance data is display-only, from the **same already selected** provider-neutral
summary file. For `smooth_summary_v1` in ai-status.json, or `user_export` in
quotas.json, use e.g.:
```json
{"schema":"smooth-ai-limits-v1","observed_at":1700000000,"windows":[{"label":"Session","used_percent":42,"window_minutes":300},{"label":"Weekly","used_percent":78,"window_minutes":10080}],"balance":{"amount":"12.40","currency":"USD"}}
```
Scalar `"balance":12.4,"currency":"USD"` also accepted. A balance-only normalized
summary is valid; no fake percentage. Currency code is three ASCII letters or
explicit credits/tokens. Finite signed amount, absolute value under 1e10. No
credential fields, provider-specific billing shapes, currency conversions or live
requests. The existing user-provided local limits.json may display similarly
validated balance metadata in UI. Snapshot balance is not a verified live
balance; last explicitly exported value only. Nothing new is scanned.

AI quota settings (collapsed by default): current per-account rings; nested
rings, separate marked rings, numbers, marks+numbers, names+numbers; first/most
used/shortest known period/nearest known weekly period, optionally both; used or
remaining. Actual period labels are retained; unknown durations do not invent
a session/week and expired snapshots remain unknown until renewed. Outer ring
is shortest period, inner nearest weekly period (deduplicated if same).
Per-account display seat Bar/Panel/Hidden is presentation-only, stored as
bounded opaque hash of adapter/provider/user-provided display label; duplicate
identical labels in same adapter share preference. No account IDs, paths, or
balance stored in presentation prefs. Original agent waiting/completion and
target navigation logic independent, unchanged.
