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

> **Where do org skills, rules, secrets, and MCP servers live?**  
> Manage them in the Poseidon dashboard under **Settings → What sessions get** (stored in PostgreSQL's versioned pack store, so changes take effect on new sessions without rebuilding images or redeploying).

---

## 5-minute local quickstart (`kind` / `minikube` / Docker Desktop)

No external Postgres, OIDC, DNS, TLS, or Ingress controller required:

```bash
# 1. Build your local org vessel image (non-:latest tag so Kubernetes uses IfNotPresent)
docker build -t poseidon-vessel:local ./image

# 2. Load it into your local cluster (skip on Docker Desktop)
kind load docker-image poseidon-vessel:local
# or: minikube image load poseidon-vessel:local

# 3. Install Poseidon from the official OCI Helm chart
helm upgrade --install poseidon oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon \
  --version 0.1.43 \
  --namespace poseidon --create-namespace \
  -f deploy/values-quickstart.yaml

# 4. Forward the gateway and read the generated local admin password
kubectl -n poseidon logs deploy/poseidon-gateway | grep -i "local authentication"
kubectl -n poseidon port-forward svc/poseidon-gateway 8080:8080
```

Open `http://localhost:8080` and sign in as `admin@poseidon.local`.

---

## Production deployment

1. **Customize `image/Dockerfile`** with any compilers, SDKs, or internal CLIs your repos need (under `/usr/local/bin`), list them in `image/which.golden`, and push to `main`. GitHub Actions will publish `ghcr.io/<your-org>/poseidon-vessel:<sha>`.
2. **Create the required Kubernetes Secrets** in the `poseidon` namespace:
   ```bash
   kubectl create namespace poseidon

   kubectl -n poseidon create secret generic poseidon-gateway-db-url \
     --from-literal=DATABASE_URL='postgres://poseidon:CHANGE_ME@pg.example.internal:5432/poseidon?sslmode=require'

   kubectl -n poseidon create secret generic poseidon-oidc-cookie \
     --from-literal=OIDC_COOKIE_SECRET="$(openssl rand -hex 32)"

   kubectl -n poseidon create secret generic poseidon-oidc-client \
     --from-literal=OIDC_CLIENT_SECRET='CHANGE_ME'
   ```
   If your org vessel image is private, also create an image pull secret (`ghcr-pull-secret`) and uncomment `images.pullSecrets` in `deploy/values.yaml`.
3. **Edit `deploy/values.yaml`** to replace `YOUR_ORG`, `acme`, `example.com` hosts, `images.vessel.tag` (pin to the built git SHA), storage class, and optional blob storage / VCS config.
4. **Install with Helm (or point an ArgoCD multi-source Application at the OCI chart + this repo):**
   ```bash
   helm upgrade --install poseidon oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon \
     --version 0.1.43 \
     --namespace poseidon \
     -f deploy/values.yaml
   ```

---

## Upgrading to a new `poseidon-core` release

1. Bump `OS_IMAGE` in `image/Dockerfile` to the new `vX.Y.Z` tag and push to `main` so CI builds your updated org image.
2. Bump `global.imageTag`, `images.vessel.tag`, and the Helm `--version` (`X.Y.Z`) together, then run `helm upgrade`.

Running vessels stay on their current images until they sleep; sleeping vessels repin automatically on their next wake.

---

## Adding custom Go or React modules later

You only need Go or TypeScript code in this repository if you want custom integrations beyond org packs and boot hooks (for example, a chat bot, VCS webhook, or custom dashboard tab). When you do, add a `go.mod` importing `github.com/RapidataAI/poseidon-core/pkg/moduleapi` and a `frontend/package.json` importing `@poseidon/dashboard` right alongside `image/` and `deploy/`—still without forking core.
