# Poseidon deployment repo

This repo holds one organization's Poseidon deployment and nothing else:
- the org vessel image in `image/`;
- its CI in `.github/workflows/build-image.yml`;
- the Helm values in `deploy/`.

Poseidon itself is `RapidataAI/poseidon-core`. Never fork it or vendor it here.

**Setting up, checking or upgrading Poseidon?** Read and follow
`.claude/skills/setup-poseidon/SKILL.md` before running anything. In Claude Code it is the
`/setup-poseidon` skill.

- `deploy/values-quickstart.yaml` is only for a local evaluation (kind, minikube, Docker Desktop).
  `deploy/values.yaml` is the team deployment. Never mix the two.
- Never commit a secret. Kubernetes Secrets are created with `kubectl`, and local overrides go
  in `*.local.yaml`, which is gitignored.
- Keep one `poseidon-core` release tag in all three places: `image/Dockerfile` (`OS_IMAGE`),
  `global.imageTag`, and the chart version.
- `render-values.yml` renders every `deploy/values*.yaml` against that release's chart; run the same
  `helm template` locally before pushing a values change. `values-quickstart-*.yaml` are overlays on
  `values-quickstart.yaml` and render on top of it.
