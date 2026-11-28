# @oh-my-pi/ompweb-runner

Self-maintained `ompweb-omp` runner package built on upstream `can1357/oh-my-pi` release tags.

## Branch & Patch Policy

- **`runner`** (default branch): tracks upstream `can1357/oh-my-pi` release tags (`vX.Y.Z`) cleanly.
- Kept delta over upstream is strictly limited to:
  1. `packages/ompweb-runner/` and `packages/coding-agent/test/main-session-host.test.ts`
  2. `runSessionHost` / `SessionHostContext` launch hook in `packages/coding-agent/src/main.ts`
  3. `./ui/extensions/render-output` export in `packages/coding-agent/package.json`
  4. `.github/workflows/{runner-release.yml,upstream-sync.yml}` and `.github/scripts/`

## Automated CI & Upstream Sync

- **`.github/workflows/runner-release.yml`**: triggers on push to `runner` or manual `workflow_dispatch`.
  - Downloads prebuilt `@oh-my-pi/pi-natives-*` tarballs from npm for all 5 targets (`linux-x64`, `linux-arm64`, `darwin-x64`, `darwin-arm64`, `windows-x64`), stamps native add-ons & package versions to `<base>-int.<UTC-stamp>.g<sha7>`, typechecks/tests, cross-compiles standalone binaries, signs macOS binaries ad-hoc, verifies `--runner-info` (`protocol: 1`) + `--smoke-test`, and publishes a public GitHub Release (`ompweb-omp.json`, `ompweb-omp.sha256`, `SHA256SUMS.txt`, and all 5 binaries).
- **`.github/workflows/upstream-sync.yml`**: runs daily (`17 3 * * *` UTC) or manually with an optional `tag` input.
  - Merges the latest `can1357/oh-my-pi` release tag once its npm `@oh-my-pi/pi-natives-*` packages are published, reconciles `bun.lock`, runs typechecks and runner tests, pushes `runner`, and invokes `runner-release.yml`. Opens or comments on a `sync-failed` issue if manual conflict resolution is needed.

## Pointing `ompweb` to This Repository

To have `ompweb` build/update checks read from `telagod/oh-my-pi` instead of `ompweb-dev/oh-my-pi`:

1. Set `ompweb/omp-runner.json` `"repo": "telagod/oh-my-pi"` and `"tag"` to a published `v<ver>-int.<stamp>.g<sha7>` release tag.
2. Run `bun scripts/fetch-runner.ts --latest` in `ompweb` before building/packaging.

## Local Build & One-Command Rollback

```bash
# Place prebuilt linux-x64 native addon, stamp, and compile locally:
.github/scripts/fetch-npm-natives.sh linux-x64 19.2.1
bun packages/ompweb-runner/scripts/build-binary.ts linux-x64

# Roll back live ompweb pointer override (falls back to bundled runner):
rm -f "${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}/omp-web/omp/0.7.4/current.json"
```
