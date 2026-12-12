# Poseidon Starter

Template deployment repository for self-hosting [Poseidon](https://github.com/RapidataAI/poseidon-core) without forking `poseidon-core`.

Click **Use this template** to create a private repository in your GitHub organization (for example `acme/poseidon`). It holds only what is specific to your organization:

| Path | Purpose |
| --- | --- |
| `image/Dockerfile` | Your org vessel image (`FROM ghcr.io/rapidataai/poseidon-core-os:<tag>` + Claude Code + your org's toolchains). |
| `image/which.golden` | Commands your org image puts on `PATH`, verified in CI on every build. |
| `image/init.d/` | Optional executable boot hooks copied to `/opt/org/init.d/` (export env vars via `$POSEIDON_ORG_ENV`). |
| `.github/workflows/build-image.yml` | Builds, verifies `which.golden`, and pushes `ghcr.io/<your-org>/poseidon-vessel` to GHCR. |
| `deploy/values.yaml` | Production Helm values for `oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon`. |
| `deploy/values-quickstart.yaml` | 5-minute evaluation values for `kind`, `minikube`, `k3s`, or Docker Desktop. |
| `.github/workflows/render-values.yml` | Renders every `deploy/values*.yaml` with `helm template` against the chart of the pinned release, and checks that `image/Dockerfile` and `global.imageTag` name the same release. |
| `renovate.json` | Opens one PR per `poseidon-core` release that bumps `OS_IMAGE` and every `global.imageTag` together. |

> **Where do org skills, rules, secrets, and MCP servers live?**  
> Manage them in the Poseidon dashboard under **Settings → What sessions get** (stored in PostgreSQL's versioned pack store, so changes take effect on new sessions without rebuilding images or redeploying).

---

## Get started

**With your coding agent (recommended).** Clone this repo (or your copy of it), open Claude Code, Codex or Cursor in it, and ask it to *set up Poseidon*. It follows [`.claude/skills/setup-poseidon/SKILL.md`](.claude/skills/setup-poseidon/SKILL.md) and works with you step by step:

- it asks what it cannot detect;
- it checks every prerequisite before using it;
- it verifies each step;
- it never asks you to paste a secret into the chat.

In Claude Code, run `/setup-poseidon`.

**By hand.** Pick one of the two paths, which share nothing:

- **[Try it locally](https://poseidon.codes/start/quickstart/)**: about 5 minutes on `kind`, `minikube` or Docker Desktop with `deploy/values-quickstart.yaml`. It is for evaluating Poseidon, not for a team.
- **[Deploy for your team](https://poseidon.codes/self-host/kubernetes-helm/)**: click **Use this template** to make a private copy. Then CI builds your org image, and you install with `deploy/values.yaml` on your cluster with OIDC, external PostgreSQL and Envoy Gateway.

---

## Upgrading to a new `poseidon-core` release

With [Renovate](https://docs.renovatebot.com/) installed on your copy, each release arrives as a PR that CI renders against the new chart; on a red render, the release changed a Helm key you set. After it merges, set `images.vessel.tag` to the SHA `build-image.yml` pushed.

### CI credentials

`poseidon-core`'s images and chart are private GHCR packages, so both workflows log in to `ghcr.io` before pulling them. Give them read access in one of two ways:

- **Package access (no secret):** in the package settings of `poseidon-core-os` and `poseidon-core-charts/poseidon`, under **Manage Actions access**, add this repository with the **Read** role. `GITHUB_TOKEN` then reads them.
- **`GHCR_READ_TOKEN` secret:** a token with `read:packages` from an account that can read both packages. It takes precedence over `GITHUB_TOKEN`.

Renovate needs the same read access to see new tags: store a `read:packages` token as the Renovate secret `GITHUB_PACKAGES_TOKEN` (used in `renovate.json`'s `hostRules`).

### By hand

1. Bump `OS_IMAGE` in `image/Dockerfile` to the new `vX.Y.Z` tag and push to `main` so CI builds your updated org image.
2. Bump `global.imageTag`, `images.vessel.tag`, and the Helm `--version` (`X.Y.Z`) together, then run `helm upgrade`.

Running vessels stay on their current images until they sleep; sleeping vessels repin automatically on their next wake.

---

## Adding custom Go or React modules later

You only need Go or TypeScript code in this repository if you want custom integrations beyond org packs and boot hooks (for example, a chat bot, VCS webhook, or custom dashboard tab). When you do, add a `go.mod` importing `github.com/RapidataAI/poseidon-core/pkg/moduleapi` and a `frontend/package.json` importing `@poseidon/dashboard` right alongside `image/` and `deploy/`—still without forking core.
