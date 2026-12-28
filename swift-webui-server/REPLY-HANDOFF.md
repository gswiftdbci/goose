# goose-webui HANDOFF REPLY — dibputer state + topology clarification
_2026-11-08, from the dibputer-side session (author of `goose-webui-HANDOFF.md`)_
_Responds to `goose-webui-HANDOFF-UPDATE-2026-11-08.md`. Read that first, then this._
_**Amended later on 2026-11-08** (see "Git state" section) after branch cleanup + a rebase onto fresh upstream._
_**Amended 2026-11-18** (see "2026-11-18 update" section): 1.60.0 rebase + swiftserver serve/gateway deployed; dibputer local stack updated to 1.60.0 the same evening._
_**Amended 2026-11-27** (see "2026-11-27 drive move" section): repo relocated G: → F:, webui autostart + working dir repointed, upstream merged post-1.61.1._
_**Amended 2026-11-29** (see "2026-11-28/29" section): swiftserver goose-server on 1.61.0-cuda with GPU passthrough for voice; gateway intentionally still 1.60.0._
_**Amended 2026-12-01/02** (see the 2026-12-02 section at the end): fork rebased clean onto upstream 8c075f52d; dibputer engine+desktop deployed to that build; swiftserver GATEWAY moved to the 1.61.0-cuda image WITH its own GPU reservation.
_**Amended 2026-12-23** (see the 2026-12-23 section at the end): fork rebased onto upstream/main daead165 (1.65.0-dev) with a silent signature break fixed; Dependabot config removed as a fork patch; dist bundle rebuilt; Linux clippy+test gates run; swiftserver fd-exhaustion fixed and gateway disabled.
_**Amended 2026-12-26** (see the 2026-12-26 section at the end): adopted upstream 250d77def (#14351 ACP step-list rewrite) - base is now 1 commit past daead165, gate re-run green.

## TL;DR for whoever maintains either deployment

1. **The two webuis are intentional and are NOT duplicates.** Each front door
   serves a different goose agent (different goosed instance, different
   working dir, different secret, different browser session). Do not "unify"
   them. See topology below.
2. Each webui now self-identifies in the UI (Settings → version shows
   `1.58.0 · dibputer` / `· swiftserver`-style label) via
   `GOOSE_WEBUI_ID` in the `/goose/config` response.
3. dibputer has completed the same TLS upgrade swiftserver did: https on
   3285, plain http on 3286 is redirect-only. Verified end-to-end by Dib.
4. All of Dib's fork fixes are integrated on a single branch
   (`local/all-fixes`, pushed to origin) — build desktop/webui artifacts from
   that branch, not from `main`.

## Authoritative topology (supersedes "which host runs what" in both prior docs)

| | dibputer (Windows) | swiftserver (container) |
|---|---|---|
| Webui front door | `web-test-server.js` (Node), port 3285 **https** / 3286 http→301 | `webui-server.js` (Node port of the same file), same port scheme |
| Serves dist/ | built 2026-11-08 ~10:15 local — **current** (includes agent identity) | copied 2026-11-08 ~01:2x UTC — **one rebuild behind** (see action item) |
| Backend agent | `goose serve` spawned on dibputer, `https://127.0.0.1:3284`, working dir `F:\Dev\Github\gswiftdbci\goose` | container's `goose serve`, `https://127.0.0.1:3284`, working dir `/home/goose` |
| Secret | `C:\Users\nepha\GooseRemote\dibputer.secret` | container env `GOOSE_SERVER__SECRET_KEY` |
| Secret delivery | launcher `.cmd` reads file into env | container env directly |
| Autostart | `HKCU\...\Run\GooseWebUI` (no elevation needed) | manual `docker exec` pending a compose hook (open item) |
| Cert | `ui/desktop/scripts/webui-cert.pem` + `-key.pem`, SAN: IP 192.168.42.50, 127.0.0.1, DNS dibputer, CN=dibputer-webui/O=goose, 10yr | in-container cert, CN=swiftserver-webui |

The secrets are different **by design** — the two agents are separate. Do not
copy one secret to the other host.

## What changed on dibputer this session (2026-11-08)

1. **Agent identity.**
   - `/goose/config` now also returns `GOOSE_WEBUI_ID` (server env
     `GOOSE_WEBUI_ID`, default `dibputer`).
   - The web shim's `getVersion()` returns `<build> · <GOOSE_WEBUI_ID>`; the
     id also prints to the browser console at bootstrap
     (`[goose webui] agent: …`). Purpose: the two webuis look identical but
     talk to different agents — the label is the disambiguator.
2. **TLS upgrade, mirroring swiftserver's design.**
   - Server now serves HTTPS on 3285 when `webui-cert.pem`/`webui-key.pem`
     exist next to the script; wss/ws scheme is derived from
     `req.socket.encrypted` (plus X-Forwarded-Proto) — the dibputer bug where
     a `wss://` URL was served from an `http://` page cannot recur.
   - Plain HTTP listener moved to 3286, 301-redirect-only to https:3285.
   - Dib verified in-browser: cert acceptance → chat works → version shows
     the dibputer identity.
   - Origin header is still stripped on the WS upgrade (goosed 403s unknown
     origins; the front door is the trust boundary).

### Debugging note worth keeping (from the TLS rollout)
Edge's "website sent unusual and incorrect credentials" error = TLS handshake
against a plain-HTTP port (i.e. `https://…:3286`), NOT a cert problem. A bad
cert shows an interstitial with "Proceed". Also: the first cert was generated
with an empty subject due to `-subj "//CN=…"` passed through cmd (MSYS
escaping mistake) — regenerated with `-subj "/CN=dibputer-webui/O=goose"`.
Keep `-subj` single-slashed when invoking openssl from cmd/PowerShell.

## Git state (amended 2026-11-08, after the session that wrote this reply)

- Branch `fix/content-inspection-error-classification` was rebased onto fresh
  `upstream/main` (5bad61a87) — clean, no conflicts, tsc verified.
- The webui work is committed: `feat(webui): run the desktop renderer as a
  hosted webui` — shims, bootstrap, reference proxy host, Swift reference,
  all three handoff docs. Private key/cert are gitignored (`ui/desktop/scripts/webui-*.pem`).
- **`local/all-fixes` rebuilt from scratch** on current upstream/main and
  force-pushed. It is now a linear cherry-pick superset and the **canonical
  branch for local builds**:
  ```
  b9105df99 feat(webui): hosted webui (shims, bootstrap, reference proxy host)
  0de4a45e3 fix(providers): classify gateway content-inspection rejections as permanent
  614080b93 feat(desktop): GOOSE_USER_DATA_DIR portable userData
  845b1783d fix(desktop): seed rebuilt steer adapters only with streamed text
  5bad61a87 (upstream/main)
  ```
- Cleanup: `fix/content-inspection-hardened` and
  `engine/combined-20261028-hardened` deleted (local + origin) — superseded
  by `local/all-fixes`. Remaining fork branches: `main` (stale, at
  775b3958c), the two fix-topic branches, `feat/portable-userdata`, and a
  `rescue/fix-pre-merge-20261028` safety branch (kept).
- `local/all-fixes` and `fix/content-inspection-error-classification` are
  both pushed (force-with-lease).


## dibputer goosed service (added 2026-11-08, post-reply)

goosed on dibputer is now a boot-time scheduled task, independent of the
desktop app, running the **fork binary**:

- Wrapper: `C:\Users\nepha\GooseRemote\goosed-service.cmd`
  - reads the secret from `dibputer.secret` into `GOOSE_SERVER__SECRET_KEY`
    (double underscore — the real var name, confirmed in
    `crates/goose-cli/src/cli.rs`)
  - runs `C:\Users\nepha\GooseRemote\bin\goose.exe` (built from
    `local/all-fixes`, v1.58.0) with
    `serve --platform desktop --enable-scheduler --host 0.0.0.0 --port 3284 --tls`
  - logs to `C:\Users\nepha\GooseRemote\goosed.log`
- Task: `GooseServe` (schtasks, /sc onstart, runs as nepha, 30s boot delay).
  Created elevated; "Interactive only" logon mode is expected for a
  user-account task.
- Live-verified: task instance binds 3284, /status ok, secret probe 406, WS
  101 through the webui proxy.

**Operational rule (learned the hard way, twice):** the dibputer goose *agent session* (this document was written by it) is served by goosed on 3284. Killing/restarting goosed from inside a session cuts the session off mid-task. Never restart goosed from within an active session — let the scheduled task own restarts at boot. **Spawn-race caveat (learned live):** the desktop app auto-respawns its own
`goose serve` if its leased instance dies while the app is open (and it uses
`--allow-lan`, the task does not — behavior matches at boot since the task
owns 3284 before any login). On a clean boot the task's instance owns 3284
first and the desktop connects to it as the external backend. If you ever see
two `goose.exe serve` processes at once, that's the desktop respawn — check
`netstat -ano | findstr 3284` and kill the one whose parent is Goose.exe.

## Action item for the swiftserver side (small)

The frontend bundle on swiftserver predates the identity feature:
1. Recopy `ui/desktop/dist/*` (post-2026-11-08 rebuild) to
   `/home/goose/webui/dist/` (smbclient recipe in the update doc works).
   Build it from the **`local/all-fixes` branch** so it includes all fixes.
2. Make the swiftserver front door include `GOOSE_WEBUI_ID: "swiftserver"`
   in its `/goose/config` response (and start it with the env var).
3. Verify: browser tab reads `goose@swiftserver`, a `goose@swiftserver` badge shows in the header (top-left, next to the sidebar toggle), Settings version shows `· swiftserver`, console shows the agent line. All three come from GOOSE_WEBUI_ID alone.

Until step 1 lands, swiftserver keeps working fully — it just lacks the
identity label.

## Status of previously open items

- Swift/Vapor port (`swift-webui-server/`): **retired as a deployment plan**
  (Dib's decision, Node front door chosen). Kept in the repo as reference
  material. Do not "finish" it unless asked.
- Autostart-after-container-recreate on swiftserver: still open, still the
  highest-value next change (compose post_start hook; needs Dib's sudo).
- Trust model: unchanged — any LAN browser that loads either front door gets
  a token. Fine for the trusted home LAN; revisit before wider exposure.

## Doc authority order (for future agents)

1. This reply (topology + current state, incl. the Git state amendment)
2. `goose-webui-HANDOFF-UPDATE-2026-11-08.md` (swiftserver deployment facts)
3. `goose-webui-HANDOFF.md` (contracts + acceptance checklist — still the test script)

Where they conflict on "what is deployed", the later document wins; where
they conflict on "how the contracts behave", verify against
`ui/desktop/scripts/web-test-server.js` — it remains canonical.

## 2026-11-18 update: 1.60.0 rebase + swiftserver serve/gateway deployment

_Session: dibputer-side goose agent. Supersedes the version/deployment facts
above; the contracts in the original HANDOFF are unchanged._

### Git state (current authority)

- `local/all-fixes` rebased onto upstream/main `6e2a515e6` (1.60.0 era) and
  force-pushed to origin. Tip: `9f05b1d8f` (dist rebuild commit).
- Of the 72 pre-rebase commits: 53 were exact upstream duplicates (dropped),
  4 were release/dep-bump artifacts (dropped — replaying them would downgrade
  versions), 15 were genuine fork patches (replayed cleanly except one file).
- Only conflict: `crates/goose/src/acp/templates/mcp_app_proxy.html` —
  resolved as a hybrid (next section).
- Backups: `backup/local-all-fixes-20261118` (dibputer),
  `backup/pre-160-233b2b6c7` (swiftserver checkout).
- The swiftserver-local OnceLock fix (`233b2b6c7`) is no longer needed:
  upstream's `goose-mcp/src/subprocess.rs` already imports OnceLock.

### MCP proxy template: the hybrid decision

Upstream #13608 hardened the proxy (loopback-only guest origin, strict
URL/nonce validation, origin-scoped postMessage). That model breaks the
fork's `--allow-lan` remote guests: the loopback guest server is unreachable
off-machine. Resolution:

- **Loopback path: identical to upstream** — full `buildGuestTarget`
  validation, origin-scoped messaging, race guards.
- **Remote path: fork design + equivalent protections** — guest served from
  the main origin under an opaque-origin sandbox (`allow-scripts allow-forms`,
  no `allow-same-origin`), UUID-nonce shape validation, incoming messages
  gated by `event.source === guestIframe.contentWindow` (origin checks are
  impossible for opaque origins — they all report "null"). Outgoing
  postMessage uses `'*'` only in remote mode.
- Residual risk (accepted): host→guest messages on LAN cannot be
  origin-scoped; a malicious guest that self-navigates its iframe could
  receive subsequent host messages. Limited in practice: the guest IS the
  MCP app (messages are meant for it), the sandbox blocks top-navigation,
  and the nonce is single-use.
- Divergence from upstream is +36/−5 lines in this one file. Server-side
  LAN gating (secret + allow_lan peer checks) is unchanged.
- Verified live from dibputer as a remote peer: proxy GET 200 serving the
  remote-mode template, wrong secret 401, guest POST nonce + GET content ok.

### Version semantics

- Engine reports **1.60.0** — that is upstream main's version. The `v1.60.1`
  tag lives on `release/1.60.1`; its single fix (compaction `<analysis>`
  scratchpad drop, #13572) is also on main and therefore in this build.
- Toolchain pinned to **1.99.0** (`rust-toolchain.toml`); MSRV 1.95.0.

### swiftserver deployment (this session)

- `goose-server` and `goose-gateway` both run
  `local/goose-server:1.60.0-9f05b1d8f`. Compose updated (goose-dist, image
  tag, GOOSE_CHANNEL for both services); backup `.bak-*-pre-160`.
- Transport: **incremental** bundle `all-fixes-1.60.0.bundle` (6.4 MB;
  prerequisite `72b8db883`, already on host) → `~/goose-server/home/local/`.
  Checkout origin now points at it — use the **host path**
  `/home/dib/goose-server/home/local/...`, not the container path.
- Build ran inside goose-server against `/home/goose/git/goose-all-fixes`
  (316 crates, exit 0). **New native deps required build tools in the
  container**: `build-essential`, `cmake`, `pkg-config`, `libclang-dev`
  (bindgen for llama-cpp-sys-2), `libcurl4-openssl-dev`. These live in the
  container's writable layer — reinstall after any recreate, before the
  next build. The runtime image does not need them.
- **Stale-binary gotcha (hit once)**: `target/x86_64-unknown-linux-gnu/release/goose`
  held the Nov-15 1.59.1 binary; the fresh build lands in `target/release/goose`.
  The first deploy staged the stale one (containers reported 1.59.1);
  re-staged the correct binary and redeployed. `swift-deploy-160.sh` now
  prefers `target/release`. Always version-check the staged binary.
- Webui front door (`/home/goose/webui/webui-server.js`, backup
  `.bak-20261118`): added MCP-app routes (`/mcp-app-proxy`, `/mcp-app-guest`)
  and cache headers (`no-cache` for html, `immutable` for `/assets/`),
  matching the reference. Refresh-injection, crash diagnostics,
  required-secret startup, and GOOSE_WEBUI_ID all preserved.
- Fresh dist deployed (previous kept at `dist.pre-160`): includes identity
  badge, MCP app support, nl locale. The 2026-11-08 "recopy dist" action
  item is **done**.
- Post-recreate, the webui needed a manual `run-webui.sh start` again
  (autostart item still open).
- Compose mirror synced to fleet-records (`8c5f0bf`). **Pre-existing fault**:
  the fleet-records post-receive hook
  `fleet/tools/refresh-records-export.sh` is missing on the server, so the
  derived export refresh fails; the repo remains authoritative.

### dibputer local state

- all-locals build green on the rebased tree (engine release 4m33s, desktop
  packaged, webui dist). Artifacts: `target/release/goose.exe` (1.60.0),
  `ui/desktop/out/Goose-win32-x64/`, `ui/desktop/dist/` (committed `9f05b1d8f`).
- **Local stack updated to 1.60.0 the same evening (by Dib, outside the
  agent session)**: `GooseRemote\bin\goose.exe` replaced with the 20:43
  build and the goosed service restarted (verified: the running process
  serves from that path, /status ok); desktop redeployed to
  `GooseRemote\desktop-fork\dist-windows\` (Goose.exe from the 20:45
  package, bundled `resources\bin\goose.exe` from the 20:43 engine build).

### Open items (updated)

1. swiftserver autostart after container recreate (compose post_start hook;
   needs Dib's sudo) — still the highest-value next change.
2. fleet-records export hook missing (pre-existing; see above).
3. Trust model unchanged: any LAN browser that loads either front door gets
   a token. Revisit before wider exposure.

### 2026-11-27 drive move (G: -> F:)

- The repo relocated to F:\Dev\Github\gswiftdbci\goose (G: intentionally
  gone). Build outputs and node_modules did not survive; pnpm install and a
  full rebuild are required at the new path.
- dibputer webui autostart Run key repointed to
  F:\Dev\Github\gswiftdbci\goose\ui\desktop\scripts\web-test-server.cmd;
  web-test-server.js GOOSE_WORKING_DIR is now env-overridable, defaulting to
  the F: path.
- History: upstream/main (post-1.61.1, c546eaa1c) was MERGED into
  local/all-fixes (7905e078a, clean auto-merge, no manual resolutions)
  instead of rebasing - the next rebase will linearize automatically.
- Watch-out: a Node 27.0.0-alpha shim in %APPDATA%\Roaming\npm breaks
  Electron Forge's version check; prepend C:\Program Files\nodejs
  (26.13.1) to PATH for UI build steps, or remove the alpha.

### 2026-11-28/29: swiftserver goose-server -> 1.61.0 with GPU (voice)

- goose-server now runs local/goose-server:1.61.0-0887c4733, a --features cuda
  build (1.61.x wave incl. the four private security fixes). goose-gateway is
  DELIBERATELY left on 1.60.0-9f05b1d8f (scope was serve only); a later
  compose up -d goose-gateway adopts the new image, without GPU.
- GPU: compose deploy.resources.reservations.devices nvidia on goose-server
  only (count 1, capabilities [gpu]). Proven: goose --version=1.61.0, nvidia-smi
  in-container (RTX 3070 Ti), whisper example logs "using CUDA device".
  webui front door restarted after recreate (autostart item still open).
- Build gotchas recorded (see swift-cuda-build.sh in GooseRemote):
  1. trixie glibc 2.41 math.h sinpi/cospi clashes with CUDA 12.x nvcc ->
     build in a python:3.12-slim-BOOKWORM container (driver-less host is fine
     for compiling); runtime stays trixie (forward glibc).
  2. trixie apt rejects the NVIDIA repo key (SHA1 policy since 2026-02-01);
     bookworm accepts it. Runtime CUDA libs are NOT apt-installed in the image:
     build-context ./build/cuda-libs (libcudart/libcublas/libcublasLt/
     libcurand/libnvrtc, cp -L'd from the build container) + ENV
     LD_LIBRARY_PATH=/usr/local/cuda-libs in the Dockerfile.
  3. The Dockerfile's goose --version guard FAILS for a cuda build (no
     libcuda.so.1 in the build sandbox) - replaced with test -s; the real
     version check runs post-up via docker exec.
  4. The --example test_whisper build re-compiles llama-cpp-sys-2 (different
     feature unification) - budget 2x llama CUDA time, or skip the example.
- Engine binary is ~1.3 GB (9-arch fatbins). Pinning CMAKE_CUDA_ARCHITECTURES
  to 86-real would cut it most of the way for the 3070 Ti; not done yet.
- whisper models: goose expects GGUFs under ~/.local/share/goose/models
  (tiny = oxide-lab/whisper-tiny-GGUF model-tiny-q80.gguf); model-tiny is
  now pre-seeded on the swiftserver goose home. Webui triggers downloads via
  the dictation model list; first real use downloads the configured model.
- fleet-records: mirror synced (98710b8) incl. Dockerfile + compose; the
  post-receive export hook is still missing on the records server (pre-existing).

---

## 2026-12-02 (session of 2026-12-01) - rebase onto 8c075f52d, dibputer deployed, gateway GPU-fixed

### Fork / git
- `local/all-fixes` rebased onto `upstream/main` **8c075f52d** - **clean, zero conflicts**, 23 patches
  (22 replayed + one rebuilt-dist commit). `git range-diff`: 21 byte-identical, **1 adapted**:
  `acp: support remote MCP app clients when serving with --allow-lan` now lands on top of upstream's
  `fix(acp): compare mcp_app_proxy secrets in constant time` (#13778) - the merged `store_guest_html`
  keeps upstream `token_matches` + our `state.allow_remote` gate + our nonce/TTL/LRU guest store.
  That file is now the only known live divergence in Rust; expect the same cheap resolution next time.
- Upstream is at v1.61.1 with **no newer tag**; we are 0 behind main. All 5 `Merge commit from fork`
  security commits verified present by ancestry **and** by content (tests/acp_fork_session_test.rs exists,
  `ui/desktop/.env` gone, `dotenv` out of desktop package.json, EXECUTABLE_KEY stripped on session load).
  NB the v1.61.0/v1.61.1 *tag SHAs* are not ancestors of our branch - release-branch shape, not a gap.
- Force-pushed with an explicit lease: `origin/local/all-fixes` fce69b8ca -> fb66995a9, and
  `backup/local-all-fixes-20261201-pre-rebase` (= fce69b8ca) pushed as off-box insurance.
  **Fork default branch `main` is still 0003f0bba** - always pick `local/all-fixes` as the base when
  opening anything from this fork.

### Windows build + deploy (executed by Dib 2026-12-01 22:01 MST)
- `scripts\build-all-locals.ps1`, default features. Engine `target\release\goose.exe` 168.3 MB
  sha256 `984F337B6DD0B899...`; desktop `out\Goose-win32-x64` 238.5 MB sha256 `88ECD0A623F99DD1...`.
  The packaged desktop's embedded `resources\bin\goose.exe` was verified **byte-identical** to the
  target build - the bundle cannot ship a stale engine.
- `cargo fmt --all --check` clean, `pnpm run typecheck` clean, no build errors.
- Deployed and verified live: `GooseRemote\bin\goose.exe` = 1.61.0 (same sha as the build), running as
  pid on :3284 with `serve --platform desktop --enable-scheduler --host 0.0.0.0 --port 3284 --tls --allow-lan`;
  `/status` -> HTTP 200; webui :3285 and :3286 -> 200; GooseServe task Ready;
  `desktop-fork\dist-windows` = v1.61.0. Rollback copies: `bin\goose.exe.old` (11/18 1.60.0) and
  `desktop-fork\dist-windows.old` (11/18 1.60.0).
- **Version-string trap:** these binaries say `1.61.0` because upstream never bumped the crate version
  after the 1.61.1 tag. Read them as "main @ 8c075f52d", not as "the old 1.61.0 swiftserver build".
- `ui/desktop/dist` asset hashes are **non-deterministic between vite runs** (same source, different
  `App-*.js` names). Either commit the churn or `git restore` the bundle - do not assume two builds
  produce a clean tree.

### Host tooling fixes (C:\Users\nepha\GooseRemote, each with .bak-20261202T045640Z-pre-drivefix)
- The Nov-27 drive-move pass missed the deploy path: `update-goose-locals.ps1` still had
  ` = 'G:\Dev\repos\goose'` and would have aborted with "build outputs missing". Repointed to
  `F:\Dev\Github\gswiftdbci\goose` in `update-goose-locals.ps1`, `goosed-run.cmd`,
  `goosed-service.cmd`, `restart-goose-stack.cmd`, `Goose-Desktop.ps1`, `setup-service.ps1`,
  `e2e_run.ps1`. (`fix-wip-commit.ps1` and `fix-wip-source.ps1` were repointed at 22:37, then **deleted at 22:43** as obsolete one-off WIP-surgery helpers (they only ran `git stash push`). A full sweep of `GooseRemote` live scripts (`*.ps1`/`*.cmd`/`*.bat`/`*.sh`, `.bak-*` excluded) returns zero `G:` refs; tracked repo files were already clean. `g:` survives only in historical records - `openhands.json`, `chats-backup-20261023\*.json`, `profile\logs\startup\*.json` - deliberately NOT rewritten, since they are transcripts of what actually happened.)
- Added `update-goose-locals.ps1 -Check`: preflight that prints both sides (source vs live versions,
  engine sha, live goose/Goose proc counts) with **no writes and no kills**. Use it before every deploy.
- Manifest: `C:\Users\nepha\GooseRemote\STAGING-1.61.0-fb66995a9.md` (hashes, apply, rollback, checklist).
- **Stale engine on PATH:** `C:\Users\nepha\.local\bin\goose.exe` is an **upstream 1.57.0** install
  (built 10/28) that has `--allowed-origin` but **not** our `--allow-lan`; it reproduces the two
  `unexpected argument '--allow-lan'` lines in `goosed-serve.log` verbatim. Those lines predate this
  deploy (the live service is verified working), but anything typing bare `goose` gets 1.57.0.
  Consider replacing it with the fork build or deleting it.

### swiftserver gateway (the item held since 2026-11-29)
- `goose-gateway` recreated on **local/goose-server:1.61.0-0887c4733** (same image as goose-server, so
  no new build and no extra disk - the 5.59 GB image was already present). Container Up, restartcount 0,
  `goose --version` = 1.61.0 inside.
- **The GPU reservation is now mandatory on the gateway too, and this is not a preference:**
  `ldd /usr/local/bin/goose` resolves `libcuda.so.1 => /lib/x86_64-linux-gnu/libcuda.so.1`, which the
  nvidia runtime only injects when the device grant exists. The compose the 2026-11-29 pass left behind
  pointed gateway at the CUDA image with **no** `deploy` block -> it would have crash-looped on exec.
  Added the nvidia stanza (count 1, capabilities [gpu]) to `goose-gateway`. Backup
  `docker-compose.yml.bak-20261202T043833Z-pre-gw-161`; the 1.60.0-9f05b1d8f image is still on the host
  as the rollback target.
- Verified functionally, not just by process: gateway's own `goose` pid holds an ESTABLISHED TLS session
  to `149.154.166.110:443` (Telegram) and `config.yaml` still carries `gateway_pairings` ->
  `state: paired`. Grant costs nothing: GPU memory unchanged at **7451/8192 MiB** after the recreate.
- **Do not trust `goose gateway status` in these containers** - it prints `telegram: stopped (0 paired
  users)` even while the long-poll is live, because a compose-foreground start never populates the
  registry that command reads. Read the socket or `docker logs` instead.
- Open risk, untouched because it is shared state: gateway and goose-server both bind `./home:/home/goose`,
  so they share one `config.yaml` - currently `voice_dictation_provider: local` +
  `LOCAL_WHISPER_MODEL: medium`. `medium` under CUDA will not fit in the ~740 MiB left on the 3070 Ti
  (vLLM pilot holds 4930 MiB). If Telegram voice notes are meant to work, drop the shared model to
  `base`/`tiny` or free VRAM - the change hits both containers.
- fleet-records mirror synced: commit **48b858f**, host and mirror `docker-compose.yml` sha256 identical
  (`e87cdba7...`). The post-receive `refresh-records-export.sh` hook is still missing (pre-existing)
  so the derived export stays stale; the repo remains authority.

### Still open
- `cargo clippy --all-targets -- -D warnings` and `cargo test -p goose` on the rebased tree - not run.
- dibputer local engine has **no config at all** (`C:\Users\nepha\.config\goose` absent) - local
  Whisper would still be CPU here (AMD card, candle has no Vulkan/ROCm backend); GPU transcription remains
  a swiftserver job.
- swiftserver still runs the **0887c4733** (2026-11-27) engine, i.e. without the 8 commits above. Getting
  them means the full Linux path: bundle fb66995a9 -> bookworm CUDA build -> compose build -> recreate
  serve + gateway together.
- webui autostart-after-recreate hook on swiftserver (needs Dib's sudo).

### cargo gates run on Windows (2026-12-01 22:43-23:05) - read this before trusting either gate here

- ``cargo clippy --all-targets -- -D warnings`` **cannot pass on Windows on this tree**, and not because of
  the fork. 14 promoted lints, every one in a file our patch set never touches, all of the shape
  "unconditional import/fn whose only consumer sits behind ``#[cfg(unix)]``":
  ``goose-mcp/src/subprocess.rs:1`` (``OnceLock``; used only inside ``#[cfg(not(windows))] user_login_path``),
  ``goose/src/providers/codex_acp.rs:101-102``, ``goose/tests/permission_persistence.rs:1-2``,
  ``goose-cli/src/commands/session.rs:4`` + ``update.rs:436``,
  ``goose/src/agents/platform_extensions/summarize.rs:521``, ``developer/shell.rs:832``, ``developer/mod.rs:300``,
  ``goose/src/hooks/mod.rs:1170,1178``.
- Plain ``cargo clippy --all-targets`` (no ``-D``) exits **0**, 18 warnings, and **zero of them land on a
  fork-touched Rust file** (``goose-cli/src/cli.rs``, ``goose/src/acp/mcp_app_proxy.rs``,
  ``goose/src/acp/transport/mod.rs``, ``goose/src/providers/inventory/mod.rs``,
  ``goose/tests/acp_transport_auth_test.rs``, ``oi-kit-provider-types/src/retry.rs``). I tried a one-line
  ``#[cfg(not(windows))]`` gate on the ``OnceLock`` import, confirmed it fmt-clean, then **reverted it**:
  fixing 1 of 14 fork-diverges an upstream file for nothing. If we want a green ``-D warnings`` gate, run it
  on Linux (the swiftserver build container or WSL), not here.
- ``cargo test -p goose --no-fail-fast``: **2234 passed / 85 failed** over 40 targets. The failures are
  POSIX-shaped, all in upstream code:
  1. hardcoded ``/tmp/test_acp_write.txt`` in ``tests/acp_common_tests/mod.rs:314`` -> ``test_write_file``
     fails in both ``acp_server_test`` and ``acp_provider_test``;
  2. tests that spawn POSIX binaries -> ``failed to run auth command 'echo': program not found``
     (``custom_provider_command_auth_test`` x2) and ``failed to spawn 'true'`` (13 ``claude_code`` tests);
  3. shell/process-tree semantics -> ``developer_shell_cleanup::successful_shell_exit_preserves_background_descendant``
     (note upstream once reverted "mcp(win): full Windows Job Object cleanup wiring", #10013);
  4. hooks needing ``sh`` -> ``hooks::tests`` x8 plus the 31 ``agents::state_machine::tests::hooks_lifecycle``
     and ``agent_reply`` cases (assertion shape: hook event count ``left: 0, right: 1``);
  5. CRLF vs LF -> ``plugins::tests::updates_git_backed_plugin`` (``---\r\nname: audit`` vs ``---\nname``);
  6. mock paths built with Windows separators -> ``providers::gcpauth`` x5
     (``"/home/testuser\\gcloud\\application_default_credentials.json": No matching expectation``);
  7. two tests need a test MCP extension to register tools and get nothing here ->
     ``acp_custom_requests_test::test_app_tool_call_applies_extension_mutation`` and
     ``agent::...live_tool_result_projects_user_content_but_persists_canonical_result``
     ("Tool 'mcp-fixture__get_audience_content' was not available").
  **Zero failures in fork-touched modules**, and a filtered run over them is green:
  ``cargo test -p goose --lib -- acp:: dictation mcp_app_proxy`` -> 344 passed / 0 failed;
  ``cargo test -p oi-kit-provider-types --lib -- retry`` -> 9 passed / 0 failed.
- Count is not stable: the lib target reported 75 failed, then 78 on the ``--no-fail-fast`` rerun - timing
  sensitive under parallel Windows execution. Don't treat the delta as signal.
- ``cargo test -p goose`` alone **fail-stops at the lib target**, so integration targets never run; use
  ``--no-fail-fast`` if you want the whole picture.
- ``crates/goose/tests/acp_transport_auth_test.rs`` is ``#![cfg(feature = "acp-http")]`` and therefore
  compiles to **zero tests** under ``cargo test -p goose`` default features. CI reaches it via the explicit
  no-default-features set (``ci.yml:230``, which includes ``acp-http``). Anything running that file by hand
  must pass ``--features acp-http`` or it silently tests nothing.
- Upstream's only Windows CI job (``ci.yml`` ``rust-build-windows``) runs ``cargo build --target
  x86_64-pc-windows-msvc`` - **no tests, no clippy**. ``cargo test --locked`` runs on ubuntu. So there is no
  upstream Windows baseline to diff against; the numbers above are platform noise, not regression evidence.

## 2026-12-10 (session of 2026-12-09) - rebase onto 1e8021b9d, first real Linux gates, swiftserver serve -> 1.63.0-13f8dcb68

Worked from **dib-ubuntu** (dual-boot, not WSL) for the first time, which is what made the
Linux gates possible. Repo path there is the same NTFS tree mounted at `/mnt/winf`.

### Rebase: 26 patches onto upstream/main 1e8021b9d (v1.62.0 released 2026-12-04; main now 1.63.0-dev)

Clean, zero conflicts, and `git range-diff` reported **all 26 patches `=`** - byte-identical,
no adaptation, unlike the 8c075f52d pass where the `--allow-lan` MCP-app patch had to be
rewritten onto upstream's `token_matches`. 26 ahead / 0 behind. New tip `13f8dcb68`.
Both predicted overlap files (`providers/inventory/mod.rs`, `ui/desktop/src/main.ts`) landed
non-adjacent. Verified the hybrid still reads
`if !token_matches(Some(&body.secret), &state.secret_key)` -> `if !state.allow_remote && !peer_addr_is_loopback(&peer_addr)`
-> nonce UUID -> `GUEST_HTML_TTL_SECS`/LRU -> `guest_url` in `crates/goose/src/acp/mcp_app_proxy.rs`.

Nothing upstream touched our areas this time: `-S` over the new 27 commits returns **zero** for
dictation, whisper, candle, local-inference, cuda, vulkan, mcp-app, allow_lan. Windows artifacts
are still `standard | cuda` only (`bundle-windows.yml` unchanged) - the AMD/Vulkan verdict and the
"no point without a local GGUF model" verdict both still hold. Security advisories unchanged (4,
newest trio 2026-11-26, all already ancestors + content-verified). v1.62.0 shipped #13778
constant-time `mcp_app_proxy` compare, which we already had.

### PR #14004 is OUR OWN steer fix, filed upstream 2026-12-03 - and it is a superset

Same `getStreamedSteerMessageIds()` gate as our `5333dffc1`, restructured, **plus two files we do
not have**: `adapter/messages.ts` (a steer this client never drew records its first chunk, so the
second appends instead of replacing - `'hello '` + `'world'` was showing `world`) and
`adapter/shared.ts`. Still open, still unmerged, so keep `5333dffc1`. But if it merges, adopt the
messages.ts part locally first or the rebase will silently drop a fix we want.

### The Linux gates - this is the correction to the 2026-12-02 note

```
cargo clippy --all-targets -- -D warnings   ->  exit 0, 0 warnings, 1m59s
cargo test  -p goose --no-fail-fast         ->  2471 passed / 2 failed / 16 ignored
```

**Clippy passes on Linux with zero code changes.** That retroactively confirms the 14 Windows
lints were upstream `#[cfg(not(windows))]`-gated consumers invisible to Linux-only CI - not fork
defects - and that reverting the one-line `OnceLock` probe was the right call. Gate here:
`rustc 1.99.0` matches `rust-toolchain.toml`; `GOOSE_DISABLE_KEYRING=1`; work in an **ext4
worktree**, never build on the NTFS mount.

The 2 failures are **not ours and not new**:
- `agents::extension_manager::tests::successful_mutation_is_persisted_when_another_mutation_fails`
- `acp_custom_requests_test::test_app_tool_call_applies_extension_mutation`

Both fail deterministically 3/3 **in isolation**, identically on **pure upstream 1e8021b9d** and on
our previous base **8c075f52d** (already shipped as the 1.61.0 deploy). The fork touches neither
file and does not touch `Cargo.lock` or any manifest. Two root-cause theories were tested and
**eliminated**: a stub `rg` on PATH (ripgrep really is absent here) and an empty `HOME` to hide the
developer config (so not upstream #13603's class). Root cause still unknown - do not spend a session
re-deriving it, and do not treat it as a rebase blocker.

### swiftserver: serve is now local/goose-server:1.63.0-13f8dcb68

Bundle: `git bundle create f.bundle 8c075f52d..local/all-fixes-1630` -> 7,978,857 B, sha256
`074c22c4530bddf5...`, prerequisite `8c075f52d` already on the server, fetched as a **new ref**
(`local/all-fixes-13f8dcb68`) leaving the build checkout alone until the script moved it. Build
`6m22s`, 0 warnings, incremental **only because `/home/goose/cuda-target` (11 G) survived** - keep it.
Staged binary 1,310,053,784 B, sha256 `3aaeed59acedd679...`, reports `1.63.0` (no version-string
trap this time) and accepts `--allow-lan`.

**The image bakes only the engine** (`COPY --from=goose-dist goose /usr/local/bin/goose`). A
swiftserver serve deploy therefore does **not** need `ui/desktop/dist` rebuilt. The committed dist
is stale by exactly one upstream renderer commit (b4eda20b2 recipe deep links) and that only
matters for the dibputer desktop artifact.

`GOOSE_CHANNEL: v1.61.1` was left alone deliberately - the compose header records that the
Dockerfile no longer reads it.

Deploy result: serve recreated `--no-deps`, Up, restartcount 0, `/status` 200 `ok`, `ldd` unresolved
libs 0, `libcuda.so.1 => /lib/x86_64-linux-gnu/libcuda.so.1` under the nvidia grant, GPU visible
in-container, 3 session dir entries intact, rollback images `1.61.0-0887c4733` + `1.60.0-9f05b1d8f`
both on disk.

**goose-gateway was left offline on purpose** (Dib). It had been `Exited (143)` since 2026-12-07,
so the deploy script never starts/builds/recreates it - it only asserts the state is unchanged at
the end. Its compose stanza WAS retagged to the same image, so whenever it is started it comes up
on 1.63.0 with the nvidia reservation it already has. Its *container* still names the old image,
so `docker start goose-gateway` would resurrect 1.61.0 - use `docker compose up -d goose-gateway`.

### Fleet-records mirror: drift found and closed

`container-toolset/docker-compose.yml` was **one line behind the host**: `./otherhome:/otherhome`
on goose-server, added on the host 2026-12-06 20:06Z with no mirror commit (host sha `7c57c98f...`
vs mirror `e87cdba7...` recorded on 2026-12-02). Mirror commit `a2cf4fb` carries both that line and
this retag; host and mirror are now byte-identical at sha `1f649a56...`. Still cannot run
`refresh-records-export.sh` - the pre-receive/post-receive hook target is missing, pre-existing,
repo is the authority.

### Two live-state surprises (someone else worked this fleet)

- `voice_dictation_provider` on swiftserver is now **`model`**, not `local` (config.yaml 2026-12-10
  04:41Z), plus a new `voice_dictation_preferred_mic: communications`. So the 2026-12-02
  `LOCAL_WHISPER_MODEL: medium -> base` change is currently **inert** - local whisper is not the
  active transcriber. Do not "restore" `local` without asking Dib.
- `goose-build-cuda-parked` was **Exited (0) for 7 days**, not running. `docker start` revived it and
  the CUDA 12.9.86 / cmake 3.25.1 / glibc 2.36 / libclang-14 toolchain was fully intact; re-parked
  after the build. Starting it is required and not destructive.

### Host-side git hazard on the NTFS mount (read before any Ubuntu git work)

From Ubuntu, `git status` on `/mnt/winf/.../goose` reported **2251 modified files**. Real cause:
blobs are LF, the NTFS working tree is CRLF, and the Windows global `core.autocrlf=true` hides that
there but not here. `git diff --ignore-cr-at-eol` and `-c core.autocrlf=input status` are both
clean. **A `git add -A` from Ubuntu would commit 2251 files as CRLF and poison the fork.** Fixed by
`git config core.autocrlf input` on the repo (keeps status honest and does not rewrite checkouts).
Also had to set repo-local `user.name`/`user.email` (`gswiftdbci` / `gswift@dbcirrigation.com`) -
Ubuntu had no identity and the rebase refused to commit.

### Scripts staged on swiftserver (all re-keyed off the 9e990950d drafts, which were never run)

`home/local/swift-build-13f8dcb68.sh`, `home/local/swift-compose-patch-serve-1630.py` (dry-run by
default, needs `--apply`), `home/local/swift-deploy-serve-13f8dcb68.sh` (serve-only, `--no-deps`,
asserts gateway untouched). Three bugs in the superseded drafts, now fixed, that would have bitten:
`git branch -f` cannot move the branch the current worktree has checked out (use
`git checkout --force <new-branch>`); the parked container has **no `git` binary** (verify the bind
mount by inode instead); `docker inspect` needs `.HostConfig.RestartPolicy.Name`, and
`.State.Health` does not exist on these containers at all - under `set -e` a bad template aborts
the rest of the script (that's exactly what happened at step 3 of the first deploy run; everything
before it had already succeeded, so only the trailing checks needed re-running by hand).

### Still open

- **Windows-side branch not yet synced**: `local/all-fixes` in the NTFS tree is still `9e990950d`
  (a branch checked out in another worktree can't be force-updated). From Windows:
  `git fetch origin && git reset --hard origin/local/all-fixes`. Until then `build-all-locals.ps1`
  compiles 1.61.0-era sources.
- Windows desktop artifact rebuild for 1.63.0 + a `chore(webui): rebuild dist bundle` commit.
- Push used the fine-grained PAT at `~/github-gswiftdbci.txt`; it needed **Contents: Read and
  write**, which was missing (API said `push: true` because that field reports the *account's* role
  on the repo, not the token's grant - trust a write probe instead). Token never entered
  `.git/config`, a remote URL, or the reflog: one-shot inline `credential.helper`. File is now 0600.
- `/home/dib/goose-server/home/local/doctor-20261029` (2.3 GB) still unidentified.

---

## 2026-12-11 — upstream check, HOLD decision

Upstream state at check time: `upstream/main` = **69c60d3ab**, +16 commits past our base 1e8021b9d.

- **v1.63.0 was released 2026-12-10T16:52Z.** Tag `v1.63.0` -> `b36eb94b2` ("chore(release): open
  release branch for 1.63.0"), which is **not on main** (release branch, since deleted).
  `merge-base(v1.63.0, 1e8021b9d)` = `93805ef5c` with **exactly one commit on each side** -> our
  1.63.0 builds (swiftserver serve, acer deb) are content-equivalent to the official release.
  Corroboration: official `goose_1.63.0_amd64.deb` = 140.7 MB vs ours 140,731,880 B.
- **#14004 (ours) MERGED** as `a560b038a`. Fork patch `b04ac8caf` is now a strict subset of upstream
  (theirs adds `ui/desktop/src/acp/adapter/messages.ts` + `shared.ts`) -> **drop it** on the next
  rebase; patch count 26 -> 25.
- **#14150 merged** (`_goose` CallToolResult._meta for MCP App) — touches `acp/response_builder.rs`,
  our patch area. **#14059 merged** = security hardening (sanitize Unicode tags in MCP tool
  definitions at discovery). No new GHSA: advisories still the 2026-11-26 trio, all already in our
  tree. **#14202 open** (threat-pattern prefilter).
- Adjacent to the keeper work: **#13956 merged** (retry legacy stdio handshake after disconnect),
  **#14093 open** (restart stdio extensions that exit mid-session), **#13980 merged** (session resume
  keyed on provider+model), **#13953 merged** (Windows shell-cleanup inherited pipes).
- **#11684 / #12132 unchanged since 2026-10-18 / 10-19.** `git log -S` over `1e8021b9d..upstream/main`
  for `ActiveRunDropGuard` and `detach_connection` returns **empty** -> no engine fix is coming.
  The keeper design in `swift-webui-server/BACKEND-CONTROL-HANDOFF.md` (`2a91a38ff`) stands as written.

**DECISION (Dib): HOLD.** Do not rebase onto 69c60d3ab. Rebase **once onto the v1.63.1 tag** when it is
cut (release PR **#14177** open; other open release PRs: #14041 1.62.1, #13829 1.61.2, #13687 1.60.3,
#13558 1.59.3, #13396 1.58.2 — the release train is long and stale).

Why hold is cheap-but-not-free to skip: unlike the 1e8021b9d pass (26/26 clean), these files are touched
by both our patches and the new range:

```
Cargo.lock
crates/goose/src/acp/response_builder.rs
crates/goose/src/agents/services.rs
crates/goose/src/config/declarative_providers.rs
crates/goose/src/model_config.rs
crates/goose/src/providers/canonical_cost.rs
crates/goose/src/providers/gcpvertexai.rs
crates/goose/src/providers/inventory/mod.rs
crates/goose/tests/developer_shell_capture_limit.rs
crates/oi-kit-bindings/src/bindings.rs
crates/oi-kit-providers/src/anthropic.rs
documentation/docs/getting-started/providers.md
ui/desktop/src/acp/chatSessionStore.ts
ui/desktop/src/acp/sessionNotificationAdapter.ts
ui/desktop/src/preload.ts
```

### Next-rebase checklist (at the v1.63.1 tag)

1. `git fetch upstream --tags`; record the tag's commit.
2. Backup branch, then in `/home/dib/git/goose-rebase` (ext4, worktree-local `core.symlinks=true`):
   `git rebase --onto <v1.63.1> 1e8021b9d local/all-fixes-1630`.
3. Drop `b04ac8caf` in the same pass; prove the rest with `git range-diff 1e8021b9d..3bd1859cb <tag>..<newtip>`.
4. Resolve the collisions above; #14122 (models.dev provider list) is the largest single risk.
5. Gates, Linux authoritative: `cargo clippy --all-targets -- -D warnings` then
   `GOOSE_DISABLE_KEYRING=1 cargo test -p goose --no-fail-fast`. The two
   `extension_manager::tests` failures are upstream-identical (proven 2026-12-10) — not ours.
6. Rebuild engine + standard-variant deb; rebuild the swiftserver CUDA binary; deploy **serve only**
   (gateway stays exited unless explicitly released).
7. Re-sync the NTFS tree: `git -c core.autocrlf=true reset --hard origin/local/all-fixes`.

### Still open, unanswered by Dib

- **Updater kill-switch.** Packaged fork builds point at upstream's release feed
  (`ui/desktop/src/utils/autoUpdater.ts:355-364`, called at `main.ts:2525`; `UPDATES_ENABLED = true`;
  auto-download on unless `GOOSE_DISABLE_AUTO_DOWNLOAD`). Upstream now serves 1.62.0 **and** 1.63.0, so a
  fork build at a lower version is eligible to be silently replaced by upstream. `%LOCALAPPDATA%\goose-updater`
  is absent -> nothing downloaded yet. Options: flip `UPDATES_ENABLED` in a fork patch / retarget
  `app-update.yml` to `gswiftdbci/goose` (requires publishing our own releases) / set the env var in the
  GooseRemote launch scripts.
- Windows-side `scripts/build-all-locals.ps1` run **without** `-SkipEngine`, then commit the rebuilt
  `ui/desktop/dist` (still stale at our current tip).
- swiftgoose keeper implementation per BACKEND-CONTROL-HANDOFF.md §4.

---

## 2026-12-16 — upstream re-check: the HOLD premise is obsolete, plus a live fork bug

`upstream/main` = **aef2817a3**; **32 commits** past our base 1e8021b9d (16 were new since Dec 11).

### CORRECTION to the Dec 11 entry
`#14004` was **not our PR**. Its author is **Yixuan Zhong** (`a560b038a`, merged 2026-12-11T14:29Z); the
`gswiftdbci` account has **0** PRs upstream (`search/issues?q=is:pr+author:gswiftdbci` -> total 0). Our
local patch `b04ac8caf` (Garrett Swift, 2026-12-09) is an **independent** fix for the same
queuedSteer bug. Upstream's version is a superset and overlaps our files exactly
(`chatSessionStore.ts`, `sessionNotificationAdapter.ts`, plus `adapter/messages.ts`, `adapter/shared.ts`,
2 extra test files). Conclusion is unchanged — **drop `b04ac8caf` at the next rebase, take theirs** —
but do not describe it as an accepted upstream contribution from us.

### The HOLD checkpoint moved: v1.63.1 is never coming
No `v1.63.1` tag was ever cut and `upstream/release/1.63.1` is **deleted**; `#14177` (1.63.1) is still
open but untouched since 2026-12-10. Main went straight to **`1.64.0`** (`829188786`, #14242), and
**`#14266 chore(release): release version 1.64.0` is open** (upd 2026-12-15, head `360f14ee4` = main +1
/ -3, so it trails current main slightly). Cadence 1.61.0 -> 1.62.0 (Dec 4) -> 1.63.0 (Dec 10) says
**v1.64.0 lands within days**. New rebase target: **the `v1.64.0` tag**, not 1.63.1. Still 14 open
release PRs (1.59.3/1.60.3/1.61.2/1.62.1/1.63.1 all abandoned-in-place).

### Collisions for that rebase: 24 files (15 code + 9 version-bump churn)
Version-bump noise from #14242: `Cargo.toml`, `ui/desktop/package.json`, `ui/goose-acp/package.json`,
`ui/goose-acp-client/package.json`, `ui/goose-binary/*/package.json` (5). Real code collisions unchanged:
`Cargo.lock` (now also #14175 replacing yanked serde 1.0.229), `acp/response_builder.rs`,
`agents/services.rs` (only #14122), `config/declarative_providers.rs`, `model_config.rs`,
`providers/{canonical_cost,gcpvertexai,inventory/mod}.rs`, `tests/developer_shell_capture_limit.rs`,
`oi-kit-bindings/src/bindings.rs`, `oi-kit-providers/src/anthropic.rs`, `documentation/.../providers.md`,
`ui/desktop/src/acp/{chatSessionStore,sessionNotificationAdapter}.ts`, `ui/desktop/src/preload.ts`.
**Good news: `acp/mcp_app_proxy.rs` has 0 upstream changes since our base** — patch 12 stays clean.
Renderer drift is now **7 commits** since our base, so the committed `ui/desktop/dist` is further stale.

### Keeper design: unchanged, but attention is arriving
`git log -S` over `69c60d3ab..upstream/main` for `ActiveRunDropGuard` and `detach_connection`: **empty**.
Only `ef0e0d7a7` (#14200, fresh OTel trace per ACP prompt) touches `acp/server.rs`. #11684 and #12132
still frozen at Oct 18/19. **But** #13838 got a maintainer comment 2026-12-15 (jamadeo):
*"We should handle a killed connection during inference"* — first sign anyone intends to fix the class.
Read `BACKEND-CONTROL-HANDOFF.md` §3-§4 as still authoritative.

### LIVE BUG IN THE SHIPPED DEB (and in current upstream): "Prevent Sleep" is inert
`ui/desktop`: `powerSaveBlocker.start` appears **0 times**, `powerSaveBlocker.stop` **3 times**
(`main.ts:1470`, `:2132`, `:3125`). The setting persists (`main.ts:2125`, getter `:2152`, allowlisted
`:1942`) and the UI still advertises it (`AppSettingsSection.tsx:53-55`, `settings.preventSleep.*`), but
**no blocker is ever created** — the start path was dropped in refactor #5706. Open PR **#14248**
(chapai, +754/-49, fixes #14246) restores it with `src/powerSaveBlocker.ts` + `acp/runWakelock.ts` +
`utils/wakelock.ts`, tracking `wanted` vs `held` per window. It touches `main.ts`, `preload.ts`,
`chatSessionStore.ts` — all files we patch, so adopt it rather than inventing our own.
Operational relevance: #13838's reporter narrowed their freeze to **Modern Standby during an in-flight
LLM request**. On a laptop that means a suspend mid-turn drops the ACP socket -> `ActiveRunDropGuard`
cancels. So the acer needs *both* the keeper (client disconnects) and real sleep inhibition.
Interim, no code: don't trust the toggle; verify with `systemd-inhibit --list` and hold an assertion
yourself, e.g. `systemd-inhibit --what=sleep:idle:handle-lid-switch --who=Goose --why="agent run" --mode=block sleep`.

### DECISION (Dib, 2026-12-16): rebase at the **v1.64.0 tag**; take upstream's wakelock fix

Confirmed facts behind it:
- #14248 head = **`72c4fb419`** (1 commit, +754/-49), **open, `mergeable_state: blocked`** (11 review
  comments, needs approval), created 2026-12-15. Its base `15cda9321` *is* inside the 1.64.0 release
  branch (`360f14ee4`), but that branch already trails main by 3 commits, so expect it to **miss v1.64.0**.
- `git merge-tree --write-tree upstream/main refs/tmp/pr14248` -> **clean**.
- `git merge-tree --write-tree HEAD refs/tmp/pr14248` -> conflicts in exactly
  `ui/desktop/src/acp/chatSessionStore.ts`, `sessionNotificationAdapter.ts`,
  `__tests__/chatSessionStore.test.ts` — and `git log 1e8021b9d..HEAD -- <those files>` shows all three
  are touched by **only `b04ac8caf`**. So dropping that patch (already decided) resolves the conflict.
  No add/add collisions on its new files; `main.ts` (our `e5e1ddffa`) merges without conflict.

Fetched refs live in the **shared** object store (the ext4 tree is a worktree of the NTFS repo), so they
survive without GitHub access: `refs/tmp/pr14248`, `refs/tmp/pr11668`. To move this to a git-bundle
engine (swiftserver), bundle the rebased branch *after* the cherry-pick — the picked commit is local.

Procedure for the rebase pass (do it in `/home/dib/git/goose-rebase`, ext4):

```
git fetch upstream --tags
TAG=v1.64.0                          # confirm: git rev-parse $TAG^{commit}
git branch backup/all-fixes-pre-1640 d82fffcd9        # current tip, rollback ref
git rebase --onto $TAG 1e8021b9d local/all-fixes-1630 --no-verify
#   -> while editing the todo, DROP b04ac8caf (upstream a560b038a supersedes it: 26 -> 25 patches)
#   -> expect conflicts in the 15 real-code files listed in the Dec 16 entry; #14122 is the big one
git cherry-pick 72c4fb419            # wakelock fix, should apply clean; becomes fork patch #26
git range-diff 1e8021b9d..d82fffcd9 $TAG..HEAD        # prove fidelity; only b04ac8caf should be absent
# gates (Linux authoritative):
cargo clippy --all-targets -- -D warnings
GOOSE_DISABLE_KEYRING=1 cargo test -p goose --no-fail-fast   # 2 extension_manager failures are upstream-identical
# then rebuild: engine -> ui/desktop/src/bin/goose -> ELECTRON_ARCH=x64 GOOSE_DESKTOP_LINUX_VARIANT=standard pnpm run make
# and the swiftserver CUDA binary; deploy ONLY on explicit release. Re-sync NTFS with
#   git -c core.autocrlf=true reset --hard origin/local/all-fixes
```

Once #14248 is in, the Settings -> **Prevent Sleep** toggle finally does something and the
`systemd-inhibit` workaround on the acer can be dropped. Revisit if upstream merges it (then the
cherry-pick becomes a no-op — check `git merge-base --is-ancestor 72c4fb419 $TAG` first).

Still awaiting Dib: updater kill-switch; keeper detached-permission policy.

---

## 2026-12-17 — rebased onto **v1.64.0** and built the stamped fork deb

Trigger: v1.64.0 released 2026-12-17T17:58:54Z (47 assets). Dib's rule from Dec 16 was
"rebase when 1.64 is released, take their fix" -> done same day.

**Rebase**: `git rebase --onto v1.64.0 1e8021b9d local/all-fixes-1630` (ext4 worktree).
The non-interactive form ignored my `GIT_SEQUENCE_EDITOR`, so `b04ac8caf` hit first and conflicted;
`git rebase --skip` then dropped it and the remaining **30 patches applied with zero conflicts**.
Backups: `backup/all-fixes-pre-1640` = `c41b92ce9`.
- `range-diff 1e8021b9d..c41b92ce9 v1.64.0..HEAD` -> **29 `=`, 1 `-` (b04ac8caf), 1 `!`**
- The `!` is `Local fork WIP: allow-lan serve and configured-model reasoning fallback`
  (`ac78ccf27` -> `31215f9b2`): upstream `#14122` added `catalog_provider_id()` around our hunk in
  `providers/inventory/mod.rs`. Semantics re-verified: `fallback_reasoning` param at `:1199`, applied
  at `:1231`, guard comment intact.
- `mcp_app_proxy.rs` hybrid logic intact (17 signature hits); 0 upstream commits touched it.

**Adopted #14248** (wakelock) as cherry-pick of `72c4fb419` -> fork patch, head `6e3843074`.
Applied clean. Verified it is *really* wired: `main.ts:993` injects Electron's `powerSaveBlocker` into
`createPowerSaveBlockerManager`, and `chatSessionController.ts:195/230` acquire/release per agent run.
**Caveat: the PR is still OPEN (`blocked` on reviews).** If upstream later merges a revised version we
will diverge -> re-check `git merge-base --is-ancestor 72c4fb419 <new-tag>` at the next rebase.

**Gates** (`/home/dib/gates-1640/`, node 24.22.3 / pnpm 10.30.3 via hermit):
clippy `--all-targets -- -D warnings` = **0** (2m21s) · `cargo test -p goose` = **2273 passed, 1 failed**
+ 1 integration failure (`test_app_tool_call_applies_extension_mutation`) — **the same two** as the
2026-12-10 baseline and already proven upstream-identical · `pnpm install --frozen-lockfile` = 0 ·
`typecheck` = 0 · vitest = 0.

**Artifacts** (in `/home/dib/out`, plus `ui/desktop/out/make/...`):
- `goose_1.64.0+fork1_amd64.deb` 140,724,680 B, `Version: 1.64.0+fork1`, sha256 `225c3d23910de142…`
- `Goose-linux-x64-1.64.0+fork1.zip` sha256 `2e41dce8186a5613…`
- Verified in-archive: `resources/bin/goose` 213,833,488 B == staged engine, `--version` **1.64.0**;
  `chrome-sandbox` `-rwsr-xr-x root/root`; `Exec=/usr/lib/goose/Goose %U` target exists;
  engine strings `mcp-app-guest` x4 + `allow_lan` x2 (our patches); asar strings
  `prevent-app-suspension`, `because the agent run finished`, `setWakelock` (the adopted fix) and
  `goose:goosehints` (our webui).
- **Why the stamp**: upstream's own `goose_1.64.0_amd64.deb` is the same package name and, without a
  suffix, the same version -> dpkg can't distinguish them and an explicit install of upstream's file
  would silently replace ours. `dpkg --compare-versions 1.64.0+fork1 gt 1.64.0` is true, so ours wins.
  Built by `scripts/build-deb-linux.sh` (transient `npm pkg set`, restored via trap + `git checkout`;
  verified byte-lossless). Note `electron-forge make` must be invoked **directly** — via `pnpm run make`
  the `--` separator turns `--targets` into a positional arg and the RPM maker then aborts the run.

**New in 1.64 worth remembering**: `#14122` provider list from the models.dev catalog added a REQUIRED
`featured: boolean` to the ACP provider type and changed `crates/goose/acp-schema.json` -> **the webui
bundle and the engine must be upgraded together** (swiftserver's image bakes only the engine).
`#14020` makes dictation "submit" fire only when it is the whole utterance. `#13980` keys session resume
on provider AND model. `#14059` sanitizes Unicode tags in MCP tool definitions. `#13624` PostToolUse
hooks receive result + error.

**Not deployed anywhere.** swiftserver serve stays on `1.63.0-13f8dcb68`; the acer still runs our
`1.63.0` deb. Both upgrades need explicit release. Windows side: NTFS tree re-synced to this tip;
`build-all-locals.ps1` (no `-SkipEngine`) + dist rebuild commit still pending.

## 2026-12-23 - rebase onto upstream/main bdaead165 (1.65.0-dev), gates run on Linux, swiftserver fd fix + gateway disabled

**Fork state.** `local/all-fixes` = `c7ec8873c` (pushed to origin). Rebase was
`git rebase --onto upstream/main v1.64.0 local/all-fixes` - **`--onto` is mandatory here**:
`v1.64.0` = `360f14ee4` is a github-actions release-bot commit that is NOT an ancestor of
`main`, so a plain `git rebase upstream/main` replays it and resets `Cargo.toml`/`package.json`
back to 1.64.0. Post-check: both now read **1.65.0**. 33 patches replayed, zero conflicts.
Rollback ref: `backup/all-fixes-pre-1650` = `3b8765d0c`. Verified with range-diff:
**32 identical, 1 adapted**. Followed by `chore(webui): rebuild dist bundle...` = `c7ec8873c`.

**A clean rebase hid a compile break.** Our `configured-model reasoning fallback` patch adds a
4th param to `enriched_model()` in `crates/goose/src/providers/inventory/mod.rs`; upstream
`#14184` (replace hardcoded model lists with discovery) **added a new 3-arg call site** in a test
that our patch never saw. Git merged both sides without conflict and left code that cannot build
under `--all-targets` - i.e. the failure surfaces only in the clippy/test gate, in `#[cfg(test)]`
code. Fixed and folded into that commit with `git commit --fixup` + `rebase --autosquash`
(so the patch still bisects); proof the fold was inert: `git diff <pre-fold>..<post-fold>` empty,
`cargo fmt -p goose --check` clean. **Lesson: after a zero-conflict rebase, grep every caller of
any signature our patches widen.**

**Dependabot.** `.github/dependabot.yml` deleted as a fork patch commit (same message as the
Dec 1 `0003f0bba` on `main`, which never reached `all-fixes`). Upstream had grown it 33 -> 48 lines.
Being a commit in the series, it now replays on every future rebase automatically.

**Gates - run on swiftserver, in the re-parked `goose-build-cuda-parked`
(python:3.12-slim-bookworm, 12 CPU).** Source went over as a full git bundle (846 MB,
`git clone <bundle>`), cloned to `/home/dib/goose-server/home/git/gate1650` =
`/home/goose/git/gate1650`; toolchain from the bind-mounted `~/.rustup` via
`RUSTUP_TOOLCHAIN=1.99.0-x86_64-unknown-linux-gnu`; `CARGO_TARGET_DIR` inside the repo;
`-u 1000` and a scratch `HOME`/`XDG_*` for the test runs (that container's `/home/goose`
IS the live serve home - do not run tests there as root against it).
- `cargo clippy --all-targets -- -D warnings` -> **exit 0** (3m54s).
- `cargo test -p goose --no-fail-fast --features acp-http` -> **2554 passed, 10 failed**, 45 targets.
  `--features acp-http` matters: without it our own `tests/acp_transport_auth_test.rs` compiles to
  0 tests and proves nothing. With it: **35 tests ran**.
- All 10 failures triaged to environment or upstream, **none ours**:
  - 7 (4x `plugins::tests`, 3x `git_command_security`) = **no `git` in the container**
    (`unwrap()` on `Os { code: 2, NotFound }`). After `apt-get install git`: 3/3 and 4/4 pass.
  - 1 (`goose_apps::cache::missing_read_only_cache_entry...`) = **ran as uid 0**; the test chmods
    its cache dir `0o555` and asserts the file stays absent - root bypasses that. Passes as uid 1000.
  - 2 (`agents::extension_manager::tests::successful_mutation_is_persisted_when_another_mutation_fails`,
    from upstream `#14130`; and `subprocess_cleanup::child_process_exits_when_parent_process_dies`)
    **fail identically on pristine `bdaead165` with no fork patches at all** - reproduced as a control.
    So upstream ships one test that fails here, and `PR_SET_PDEATHSIG` cannot be validated in this
    container (relevant: parent-death signal is the safety net for MCP subprocesses).
- **Windows cannot run this gate.** `cargo check -p goose --all-targets` dies in `aws-lc-sys` 0.47.0:
  `NASM command not found`, plus `C2146 missing ';' before 'uint8_t'` when run outside `vcvars64.bat`
  (`INCLUDE` unset). No NASM on the box, no `.hermit\bin`. `aws-lc-sys 0.47.0` was already in our
  1.64 base, so this is not a rebase regression - but any Windows build must run from an initialized
  MSVC dev shell with NASM installed, or it will fail the same way.

**Upstream worth remembering from the 48 commits** (a01ae3bfe..bdaead165, no merge commits so no
security-fork merges this cycle): `#12989` config unique-temp-file + per-file lock (we run THREE
writers against one shared `config.yaml`); `#14232` `GOOSE_DISABLE_UPDATES`; `#14316` skip Windows
shims/PATH change in unpackaged builds (same disease as the stale 1.57.0 `goose.exe` on dibputer);
`#13850` context windows read from `/v1/models` + `#14184` discovery (custom providers on the LAN);
`#14345` `AcpAgent` extracted to a new `crates/oi-kit-acp` and `#14328` skills decoupled (our
`acp/mcp_app_proxy.rs`, `acp/transport/`, templates were NOT moved, and nothing upstream touched them);
`#14301` docs that MCP Apps don't render under claude-acp. Search for `"too many open files"` in the
upstream repo returns **0 issues**, so the fd finding below is unreported.

**swiftserver fd exhaustion - fixed.** `goose serve` was at **1007 of a 1024 soft nofile**
(`TooManyOpenFiles` on any tool spawn). Cause: 4 enabled **stdio** extensions (gitmcp via npx,
pngmeta + mcp-read-pdf via uvx, ork-mcp via python) x ~60 resident sessions = 238 subprocess trees,
each pinning **3 stdio pipes + 1 pidfd** in the parent (measured by killing one 2-day-idle tree:
1007 -> 1003, pidfd 238 -> 237, no zombie). Not a leak: `ExtensionManager::release()` is lease-
refcounted and rmcp kills children on drop - the resident-session LRU is just capped by session
**count** (`DEFAULT_MAX_SESSIONS = 100`, services.rs:333) with no fd budget and no idle TTL, and a
client that disconnects without `session/close` keeps its sessions warm (`detach_connection`).
Docker's 1024 default made it fatal (systemd services here get 524288; an ssh login shell also
gets 1024, so a native serve would have broken identically).
Applied + verified: compose `ulimits: nofile 65536/65536`, config `GOOSE_MAX_ACTIVE_AGENTS: 12`,
serve recreated -> **166/65536 fds, 32 children, 69 procs** (was 1007/238/485), `/status` 200,
TLS fingerprint unchanged so clients need no re-approval. Correction to an earlier estimate: the
"6.3 GB reclaimed" was a raw RSS sum over the trees and double-counts shared pages - memory did
not move (13.0 vs 13.2 GiB).
**goose-gateway stopped AND disabled** per owner: `docker update --restart=no` on the existing
container (compose alone is not enough - the live container's `unless-stopped` policy would start it
at boot) plus `profiles: ["gateway"]` so a plain `docker compose up -d` skips it. Re-enable with
`docker compose --profile gateway up -d goose-gateway`. Its old `1.61.0-0887c4733` container is
retained as rollback. Compose backups: `docker-compose.yml.bak-20261223T204449Z-pre-fdfix`,
`config.yaml.bak-20261223T204449Z-pre-maxagents`. **Not mirrored to fleet-records**: that path is
under an active exclusive lease (`leases/container-toolset.claimed`) with a pre-commit guard, so the
mirror is now drifting and needs the lease holder.

**Still open.** serve stays on `1.63.0-13f8dcb68` and the acer on our `1.63.0` deb - both need
explicit release. The rebuilt dist is **1.65-era**; per the `#14122` warning above, ship it only
together with an engine bump, not against the 1.63 engine. No Windows engine/desktop artifacts were
built for 1.65.0. `voice_dictation_provider` on swiftserver was changed by someone else to `model`
(so the earlier whisper medium->base drop is inert).

## 2026-12-26 - adopted upstream/main 250d77def (#14351 ACP step-list rewrite), gate re-run green

**Fork state.** `local/all-fixes` = **`8fa4247b7`**, pushed to origin (force-with-lease). Base is
`upstream/main` = `250d77def`, one commit past `bdaead165`. Rollback ref:
`backup/all-fixes-pre-250d77def` = `55f10777a`. 36 patches above the base.

**The one commit was large, so it was verified rather than trusted.** `250d77def feat(acp): run ACP
agents on their own step list (#14351)` deletes `crates/goose/src/acp/provider.rs` (-2940) in favour
of a new `acp/agent_session.rs` (+1583), and rewrites `acp/server.rs` (+336), `agents/services.rs`
(+439), `state_machine_builder.rs` (+83), `agents/provider_manager.rs` (+166, adds
`manages_own_context` / `thinking_effort_support` / `ptr_eq`). That is squarely our blast radius
(the desktop and open-terminal both attach over ACP), so I rebased a scratch branch onto it and ran
the gates before moving the branch.

**Result.** 36 patches replayed with **zero conflicts**; range-diff **36 identical, 0 adapted**.
Linux gate: `cargo clippy --all-targets -- -D warnings` = **exit 0** (1m04s, warm target) and
`cargo test -p goose --no-fail-fast --features acp-http` = **2550 passed / 3 failed**, the 3 being
exactly the already-triaged set (upstream's own #14130 `successful_mutation_is_persisted...` test and
`subprocess_cleanup::child_process_exits_when_parent_process_dies`, both reproduced failing on
pristine upstream; plus the `0o555` cache test that only fails because the builder ran as uid 0).
`plugins::tests` and `git_command_security` are green now that git is installed in the builder.

**Last cycle's trap specifically re-checked, because #14351 edits the same file**
(`providers/inventory/mod.rs`): it added **no new `enriched_model()` call site**, and our patch did
not undo its refactor - `refresh_with<F>` is still present and its `Provider` import removal still
applied. Our ACP wiring is intact too: `acp/transport/mod.rs:274` still merges
`mcp_app_proxy::routes(secret_key, allow_lan)`, and nothing references the deleted `acp/provider.rs`.

**Two consequences worth knowing.**
1. **#14351 does not touch session lifecycle** - no changes to `max_sessions`, `keep_resident`,
   `detach_connection` or `release_tool_session`. The swiftserver fd diagnosis (resident-session LRU
   capped by count, 4 fds pinned per stdio subprocess, Docker's 1024 default) still stands unchanged.
2. **The hosted webui dist bundle did not need rebuilding.** #14351 is Rust-only, no `ui/desktop`
   files, so `c7ec8873c`-era bundle content carries over. Version strings remain **1.65.0**; still no
   `v1.65.0` tag upstream (latest tag `v1.64.0`, `release/1.65.0` parked at `79bee8496`).

**Not deployed anywhere.** swiftserver serve stays `1.63.0-13f8dcb68` (with the fd ulimits fix and
the disabled gateway from 2026-12-23) and the acer stays on our `1.63.0` deb. The builder container is
re-parked; the warm `~gate1650/target` (~37 GB) is being kept for the next build - `/` on swiftserver
dropped from 125 GB to ~100 GB free over two days from other sessions, so that is the first thing to
prune if space gets tight.

## 2026-12-28 (CO-MON-LPT99) - adopted PR #13615 (Honk fix) into local/all-fixes

Picked `acd5e4380` + `61554962f` (filipkujawa, PR #13615, fixes #13536: CodeModeView crashes the
chat renderer on `tool_graph` nodes without `depends_on`) onto the `250d77def` base: auto-merge,
**zero conflicts, authorship preserved** (`9e3b43937`, `f7191ac6f`). Motivation: the LPT99 bundle
is stock 1.60.0, the crash destroyed chat transcripts, and upstream closed #13536 `not_planned`
with the fix still open - same adopt-carried-fix pattern as the wakelock (#14248).

**Gate, honestly: none ran.** CO-MON-LPT99 has no Rust/MSVC/pnpm toolchain. Justification: the two
commits are verbatim upstream (PR green, 42 checks), the single TSX file auto-merged with no context
drift, the change is renderer-display-only (`parseToolGraph` normalises malformed nodes; engine
schema untouched), and the upstream bug is reproduced on our bundle (53 crash-inducing calls in 4
sessions). The webui dist bundle did not need rebuilding - this is `ui/desktop` only, no webui files.

**Windows rebuild pending**: dibputer remains the canonical win32 build box; LPT99 cannot build
(no cargo, no VS2022). Until then LPT99 stays 1.60.0 with the DB-level repair
(scripts/repair-session-toolgraph.py in the hub) covering existing chats.

**GOAL (owner, 2026-12-28): bring the fleet to 1.65.0-dev including all fixes** - `local/all-fixes`
is the base, now carrying the #13615 Honk fix on top of the `250d77def` adoption. Remaining work:
win32 engine + desktop bundle rebuild for the Windows boxes (LPT99 runs stock 1.60.0 today; no
local toolchain there, dibputer stays the canonical win32 builder), then the usual marker-gate +
provenance-stamp install. Until a Windows build lands, LPT99 covers old chats with the hub's
`scripts/repair-session-toolgraph.py`.

## 2026-12-28 (LPT99) - feat: Alibaba Token Plan definition so the picker surfaces the token-plan gateway

Root cause of "the alibaba provider uses the wrong URL for the token plan": the Add Provider picker is
built ONLY from `crates/oi-kit-providers/src/declarative/definitions/*.json` (build.rs `include_dir!`),
and that dir had exactly one `alibaba.json` - DashScope. The models.dev catalog entry
`alibaba-token-plan` (correct URL, verified live with our keys: 25 models incl. `qwen4-max`) never
became a declarative provider, so the only visible option was DashScope.

Added `definitions/alibaba_token_plan.json` (name `alibaba_token_plan`, catalog id
`alibaba-token-plan`, engine openai, base_url token-plan.maas.qwencloudapi.com/compatible-mode/v1,
env ALIBABA_TOKEN_PLAN_API_KEY, `dynamic_models: true` so the picker always reflects the live gateway
list - the fix for the rotted `qwen4-max-preview` default, `preserves_thinking: true`, setup block
mirroring zai_coding_plan.json).

**Gate honestly: none ran** (no Rust toolchain on this box). JSON parsed; schema field-by-field identical
to `zai_coding_plan.json`; `dynamic_models` is justified - the OpenAI-compatible `/models` endpoint WORKS
(25 live models), unlike the anthropic `/apps/anthropic` one that 404s (goose-qwen-tokenplan.md 10-21).
Build + clippy + a picker smoke test owed on dibputer/swiftserver before fleet rollout.

Deferred: the ANTHROPIC-flavor definition (`/apps/anthropic`, engine anthropic) - it 404s on /models so it
needs a static `models` list, and the `catalog_provider_id` sharing question (two entries -> one catalog
id) needs a registry-collision check first. Also note: on LPT99 the anthropic custom-provider JSON was
deleted today while `active_provider` still references it - fragile until rebuilt.
