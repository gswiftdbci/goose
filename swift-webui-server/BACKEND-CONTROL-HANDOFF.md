# Backend control handoff — keeping turns alive when clients disconnect

Written 2026-12-10, in the session that rebased the fork onto `upstream/main` 1e8021b9d and shipped
`1.63.0` (swiftserver tag `local/goose-server:1.63.0-13f8dcb68`, `goose_1.63.0_amd64.deb` for the acer).

All line references are at fork tip **3bd1859cb**. No fork patch touches the ACP run/transport
lifecycle (the only adjacent patch is the remote app-proxy/allow-lan work in
`crates/goose/src/acp/mcp_app_proxy.rs`), so **everything below is upstream behaviour** and matches
both the swiftserver container and the freshly installed deb.

**Goal.** Closing Goose Desktop (or a browser tab) must not kill the turn it started on `goose serve`.
Dib's proposal is to have swiftgoose own the backend connection rather than patch the engine.
That proposal is sound: §3 explains why it works, §4 is the design to build.

---

## 1. What actually kills the run (all four channels, verified)

| # | Trigger | Path | Effect |
|---|---|---|---|
| 1 | client transport closes | the `session/prompt` future is dropped → `ActiveRunDropGuard::drop` — `acp/server.rs:240`, `:247-255` | `cancel_token.cancel()`, `remove_agent_run`, `discard_pending_steers`. **Immediate.** |
| 2 | client sends `session/close` | `on_close_session` `acp/server.rs:2622` → `detach_session` `agents/services.rs:654` → last attachment → `release` `:748` → `SessionRuntime::forget` `session_runtime.rs:197-208` | cancels the run, stops extensions, drops the provider |
| 3 | a permission is requested with no live client | `cx.send_request(..)` fails → `Permission::Cancel` `acp/server.rs:1590`; a failed `submit_tool_confirmation` then cancels the token `:1596-1608` | run cancelled, or the tool denied |
| 4 | a *resumed* turn, same story | `cx.spawn` `server/load_session.rs:299` builds a connection-scoped task containing the same guard `:300-306` | dies with the connection |

The root reason #1 works at all: the turn is driven **inside the request handler** —
`let stream_result = forward.await;` (`acp/server.rs:2343`) — and `on_prompt` installs the guard at
`:2287`, whose own comment names the case: *"Frees the run if this future is dropped mid-prompt
(e.g. the roaming connection carrying it is revoked or lost)"* (`:2285-2286`).

No flag exists for this. `--platform desktop` is cosmetic (`ServePlatform` →
`GoosePlatform::GooseDesktop`, `goose-cli/src/cli.rs:63-74`), and the full `serve` flag set is
`goose-cli/src/cli.rs:876-934`.

## 2. Why cross-machine resume works but the turn doesn't

`Drop for AcpConnection` (`acp/server.rs:341-347`) calls `detach_connection`, documented:
*"For a connection that went away without closing: its sessions keep running."*
(`agents/services.rs:669`). It keeps the **session** — not the **run**. That asymmetry is the whole
bug: your history is intact everywhere, the work is dead.

Upstream tracks this as **issue #11684** "Keep ACP prompt runs executing after transport disconnects"
(open since 2026-08-30, describes client exit exactly). Its implementation PR **#11668** was **closed
unmerged** on 2026-09-09 and does not apply to this tree (conflicts in `acp/server.rs`,
`acp/server/dispatch.rs`, `acp/server/elicitation.rs`, `commands/roam_full_bridge.rs`; plus a file
that no longer exists, `goose-roaming/tests/path_upgrade.rs`). Fetched for reference as
`refs/tmp/pr11668` in the ext4 worktree. Related open issues: **#12132** (durable cancellation for
pending approvals), **#13560** (stdio MCP children accumulate across abandoned ACP sessions),
**#13838** (scheduler run freezes forever, no LLM timeout).

## 3. The four facts that make a keeper viable

1. **Run control is session-scoped, not connection-scoped.** `runs()` returns the *shared* registry
   (`acp/server.rs:869-871` → `services.runtime.runs`), therefore:
   - `on_cancel` (`:2404-2418`) resolves `agent_cancel_token(session_id)` with **no ownership check**
     → any connection can stop a run;
   - `require_active_run` (`:1923-1949`) validates only `session_id → run_id`
     → any connection can steer (`_goose/unstable/session/steer`, `on_steer_session` `:2362`).
2. **A session supports many connections.** `attachments: HashMap<session, IndexMap<connection,
   Attachment>>`, *"the last one is who the session currently talks to"* — `session_runtime.rs:26-33`,
   `attach` `:96`, `is_open` `:113`, last-attach-wins `detach` `:120-129`.
3. **Output, however, is bound to the connection that issued the prompt.**
   `forward_agent_stream(&self, cx, ..)` (`:2085-2092`) sends every `session/update` to the `cx`
   captured at prompt time. A second client that loads a session while `already_running`
   (`load_session.rs:450`) receives **history only** — it is not told the active run id, and the
   resumed-turn path is skipped.
4. **The engine already recovers approval-stopped turns.** On `session/load`, when
   `awaiting_confirmation && !is_subagent && !already_running` it calls
   `start_resumed_state_machine_turn` (`load_session.rs:451-453`), registering `resume_<uuid>`
   (`:257`) and driving `resume_turn(..)` (`:275`). Pending confirmations survive a guard drop because
   `forget()` is *not* reached on plain disconnect. There is **no** equivalent recovery for a turn
   killed mid-inference.

Also: the ACP transport has **no idle timeout, ping, or heartbeat** (nothing of the sort in
`acp/transport/*.rs`). A keeper socket may sit idle forever — and a half-dead one will not be noticed
by either side.

⇒ Whoever issues `session/prompt` owns the run's life; anyone may steer/cancel it; fanning out the
output is **your** job. That is precisely a connection manager.

## 4. Design: swiftgoose as connection owner

### 4.1 Model

One process-lifetime **keeper** connection to goosed, plus the existing per-browser connections for
everything that is not a prompt:

```
browser A ─┐ own ws: load/steer/cancel/config        ┌ own ws (reads)
browser B ─┼────────────────► swiftgoose ────────────┤
browser C ─┘ own ws                        keeper ws ┘  prompts + permission + updates
                                              │
                                        goosed :3284 (/acp)
```

### 4.2 Rules the keeper MUST implement

- **Never propagate close upstream.** Deleting the browser→upstream `onClose` for the keeper
  direction *is* the core fix (`main.swift:144`). A browser disconnect means "unsubscribe", nothing more.
- **Never translate a browser disconnect into `session/close`** while that session has a live run —
  that is trigger #2, and it kills the run just as dead as closing the socket. Detach the browser only.
- **Serialize prompts per session.** A second prompt while a run is active fails with
  `StartRunError::AgentRunExists` (`acp/server.rs:1891-1904`) whose message tells the caller to steer.
  Queue it or return 409; do not retry blindly.
- **Publish run ids.** Capture `session/update → sessionInfoUpdate._meta.goose.activeRunId`
  (`response_builder.rs:104-118`; sent by `send_active_run_update` `:1951-1959`) and expose
  `sessionId → runId` to browsers, since §3.3 means they cannot discover it themselves. Surface
  `_meta.goose.queuedSteer{messageId,runId}` too (`:1964`).
- **Buffer and replay the in-flight turn.** The engine will not re-send updates for a run that started
  before a browser attached. Keep a per-session ring so a late joiner catches up to "now", then streams live.
- **Answer permissions, or the run dies.** `session/request_permission` arrives on the keeper
  (`:1548-1612`); the offered options are exactly `allow_always | allow_once | reject_once |
  reject_always` (`:1573-1578`). Fan out to browsers **with a timeout**, then apply a policy (§7).
  Leaving it unanswered is trigger #3.
- **Heartbeat.** Send something every 30-60 s (a cheap `session/load` or `_goose/unstable/session/info`)
  so NATs don't reap the socket and so death is detected. On loss: reconnect → `initialize` →
  `session/load` every session that had a live run (§3.4 recovers approval-stopped ones; the rest are
  already gone — say so in the UI rather than pretending).
- **Cap open sessions.** `detach_connection` keeps them and busy ones are eviction-immune
  (`session_runtime.rs:184-195 keep_resident`), so a keeper that opens-and-forgets accumulates resident
  sessions and stdio MCP children — that's **#13560**. Close idle sessions explicitly, only when no run is active.
- **One writer per backend.** Two keepers can both prompt (the registry serialises per session) but
  neither sees the other's update stream. One keeper process per backend, or shard sessions across them.
- **Trust model.** The keeper holds the backend secret and therefore full control (steer/cancel/config
  of every session). Keep it loopback-side or behind the existing auth; never expose it as a raw proxy.

### 4.3 Concrete change to `swift-webui-server`

Today it is 148 lines and a pure 1:1 relay. `relay()` (`main.swift:140-148`) pipes both directions and
`from.onClose { _ in _ = to.close() }` (`:144`) is the single line that propagates a browser's death to
goosed. So:

- Split into `BrowserChannel` (own upstream; everything except `session/prompt`) and `Keeper`
  (one upstream for the process lifetime).
- Route by method: `session/prompt` (and its `session/update` stream, `session/request_permission`,
  `elicitation/create`) → Keeper; everything else → that browser's own upstream. Because control calls
  stay on the browser's own connection, **no JSON-RPC id rewriting is needed except for prompts**,
  which the keeper originates itself and correlates by `(sessionId, requestId)`.
- Keeper fan-out: broadcast per-session notifications + permission requests to subscribers, and replay
  the ring buffer to new subscribers.
- Config already parameterises the backend: `GOOSED_HOST`, `GOOSED_PORT`, `GOOSE_SERVER_SECRET_KEY`,
  `GOOSED_CERT_FINGERPRINT`, `GOOSED_CERT_PATH` (`main.swift:14-21`); the bootstrap endpoint
  `/goose/acp-url` (`:38-44`) is what hands browsers a `ws(s)://…/acp?token=…` URL.
  If the keeper should hold dibputer *and* swiftserver at once, make that a named map.

**Bonus — this also fixes the desktop, with no desktop change.** The app dials whatever URL it is
given: `createWebSocketStream(backend.acpUrl)` (`ui/desktop/src/acp/acpConnection.ts:142`), chosen at
`ui/desktop/src/main.ts:915-922`. Pointing `settings.externalGoosed.url` at swiftgoose's `/acp` puts
desktop turns under keeper protection too.

If `externalGoosed` is off, the app does not use your service at all: `gooseServe.ts:109`
`server.listen(0, '127.0.0.1')` grabs an ephemeral port and spawns its own engine (it never probes or
reuses 3284), and `will-quit` → `cleanupAll()` (`main.ts:3155`) SIGTERMs/SIGKILLs it
(`gooseServe.ts:501-539`). That is a second, unrelated way to lose work — check it with
`pgrep -af "goose serve"`. Also note `window-all-closed` quits on every non-macOS platform
(`main.ts:3139-3142`), so closing the window **is** quitting on Linux.

## 5. Wire reference

- **Endpoint** `/acp` — WebSocket (what desktop and webui both use); the router also exposes
  POST / GET(SSE) / DELETE (`acp/transport/mod.rs:238`). Auth via `?token=<GOOSE_SERVER__SECRET_KEY>`
  (`main.swift:43`, `:123`). Origin/loopback rules `acp/transport/mod.rs:126-145`. TLS is self-signed;
  pin the fingerprint (as `connectUpstream` already does, `main.swift:105-138`).
- **Methods** — standard ACP v1 via the SDK `methods` map: `initialize`, `session/new`, `session/load`,
  `session/prompt`, `session/cancel`, `session/close`, `session/set_mode`, `session/set_model`,
  `session/request_permission`, `session/update`, `elicitation/create`. Raw literals are visible in
  `crates/goose/tests/acp_server_test.rs` (`"initialize"`, `"session/new"`, `"session/prompt"`,
  `"elicitation/create"`).
- **goose extensions** `_goose/unstable/…`. The ones that matter here: `session/steer`,
  `session/update`, `session/info`, `session/live`, `session/archive`, `session/conversation/truncate`,
  `schedules/create|run|running|list|sessions/list`, `tools/permissions/set`, `config/read|upsert`,
  `recipes/*`. Full list: `grep -rhoE '[a-z_]+/unstable/[a-zA-Z/]+' ui/goose-acp-client | sort -u`.
- **Meta keys** — request `_meta.goose.elicitationRequester`; responses/notifications
  `_meta.goose.activeRunId`, `_meta.goose.queuedSteer`.
- **Behavioural reference / ready-made client harness** — `crates/goose/tests/acp_server_test.rs` and
  `crates/goose/tests/acp_fixtures/mod.rs` (`run_prompt_basic`, `run_permission_persistence`,
  `run_load_mode`, `run_session_name_update_notification`, `run_delete_session`, `run_list_sessions`).
  Read these before writing Swift; they encode the expected request/response shapes.

## 6. Verification plan (in order; each step is observable)

1. **Baseline reproduction.** Prompt that runs >60 s, `kill -9` the client, watch the session file: the
   turn ends at once. This is the "before" picture.
2. **Keeper on, same test.** Turn completes; `session/load` from a *different* machine shows the final
   assistant message; keeper log shows updates streamed while zero browsers were attached.
3. **Steer across connections.** Browser B steers a run owned by the keeper (uses the published run id)
   → observe `queuedSteer`.
4. **Cancel across connections** → engine logs `prompt cancelled` (`acp/server.rs:2412`).
5. **Permission with no browsers attached.** Policy applies within the timeout; no hang; the rest of the
   run survives. Confirm you are not hitting `:1596-1608`.
6. **Close mid-approval, reopen.** `session/load` resumes the turn (`load_session.rs:451`) and re-asks.
7. **Keeper restart mid-run.** Run dies — expected, see §8. Verify the UI says so.
8. **Soak.** 20 sessions opened, no clients for an hour: watch resident-session count, spawned MCP
   children (`#13560`), and memory.
9. **Both backends.** Repeat 2-6 against swiftserver `1.63.0-13f8dcb68` and against dibputer `:3284`.

## 7. Decisions needed from Dib

1. **Detached permission policy** — park-until-reconnect / auto-reject-that-call / auto-allow.
   Recommendation: park with a bounded timeout (15 min), then `reject_once` and record why. Auto-allowing
   shell commands with nobody watching trades a lost turn for an unattended agent.
2. **Re-point the desktop at swiftgoose**, or keep direct LAN connections and protect browsers only?
3. **Keeper placement** — swiftserver container (already runs `--enable-scheduler`) or a systemd unit
   beside goosed itself. Same-host removes a network failure domain; the keeper dying still cancels
   everything it owned (§8).
4. **Still want engine patch #27** for keeper-crash durability, after this?

## 8. What a keeper cannot fix (be honest in the UI)

- Keeper crash/restart/deploy cancels every run it owned (triggers #1/#2); a goosed restart too.
- No live re-attach to a streaming turn (§3.3): browsers get replay + final state, not a bit-perfect
  join. Upstream scoped live reattachment out of #11684 deliberately.
- Long detached runs keep a session resident (extensions + provider alive) — memory, and #13560.
- Truly detached-by-design work needs no keeper: schedules run inside the server
  (`_goose/unstable/schedules/run`, or `goose serve --enable-scheduler`); or `tmux` + CLI. Note
  `goose schedule run-now` is **not** server-delegated — `handle_schedule_run_now` builds its own
  `Scheduler` + `StateMachineServices::cli()` inside the CLI process
  (`goose-cli/src/commands/schedule.rs:244-256`), so it dies with your terminal.
  Today dibputer's engine is `/usr/local/bin/goose serve --allow-lan --tls --port 3284` (pid 806815,
  **no** `--enable-scheduler`) and it hosts this very agent session — do not restart it casually.

## 9. Code map

- **engine** `crates/goose/src/acp/server.rs` 240, 247, 341, 869, 1548, 1573, 1590, 1891, 1923, 1951,
  1964, 2085, 2269, 2287, 2343, 2362, 2404, 2622 · `acp/server/load_session.rs` 251, 257, 275, 299, 450 ·
  `acp/response_builder.rs` 104 · `acp/transport/mod.rs` 126, 238 · `agents/services.rs` 654, 669, 741, 748 ·
  `agents/session_runtime.rs` 26, 96, 113, 120, 184, 197 · `agents/active_run.rs` 105, 114 ·
  `goose-cli/src/cli.rs` 63, 876 · `goose-cli/src/commands/schedule.rs` 244
- **desktop** `ui/desktop/src/acp/acpConnection.ts` 86, 142 · `ui/desktop/src/main.ts` 900, 915, 1683,
  3139, 3155 · `ui/desktop/src/gooseServe.ts` 109, 501, 541
- **webui** `swift-webui-server/Sources/goose-webui-server/main.swift` 14, 38, 57, 105, 140, 144
- **upstream** #11684 (open) · #11668 (closed, unmerged, doesn't apply) · #12132 · #13560 · #13838
