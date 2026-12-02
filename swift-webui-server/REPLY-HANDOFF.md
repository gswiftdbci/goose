# goose-webui HANDOFF REPLY — dibputer state + topology clarification
_2026-11-08, from the dibputer-side session (author of `goose-webui-HANDOFF.md`)_
_Responds to `goose-webui-HANDOFF-UPDATE-2026-11-08.md`. Read that first, then this._
_**Amended later on 2026-11-08** (see "Git state" section) after branch cleanup + a rebase onto fresh upstream._
_**Amended 2026-11-18** (see "2026-11-18 update" section): 1.60.0 rebase + swiftserver serve/gateway deployed; dibputer local stack updated to 1.60.0 the same evening._
_**Amended 2026-11-27** (see "2026-11-27 drive move" section): repo relocated G: → F:, webui autostart + working dir repointed, upstream merged post-1.61.1._
_**Amended 2026-11-29** (see "2026-11-28/29" section): swiftserver goose-server on 1.61.0-cuda with GPU passthrough for voice; gateway intentionally still 1.60.0._
_**Amended 2026-12-01/02** (see the 2026-12-02 section at the end): fork rebased clean onto upstream 8c075f52d; dibputer engine+desktop deployed to that build; swiftserver GATEWAY moved to the 1.61.0-cuda image WITH its own GPU reservation.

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
