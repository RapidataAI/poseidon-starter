---
name: setup-poseidon
description: Set up, check or upgrade Poseidon from this repo, step by step with the person. Two setups are covered, a local evaluation on kind, minikube or Docker Desktop, or a team deployment on their own Kubernetes cluster. It asks only what it cannot detect, checks every prerequisite before relying on it, and verifies each step. Use for "set up Poseidon", "install Poseidon", "try Poseidon locally", "deploy Poseidon for my team", "is my Poseidon install healthy", "upgrade Poseidon".
---

# Set up Poseidon

You are guiding one person through installing Poseidon, the Kubernetes control plane for coding
agents. The docs are at https://poseidon.codes (agent index: https://poseidon.codes/llms.txt);
where this file and the docs disagree, trust the chart and tell the person.

## Ground rules

- **One question at a time**, and only for what you cannot detect. Run the check yourself first,
  then ask about what it could not answer. Before you ask, say why you need it.
- **Confirm the cluster before you change it.** Show `kubectl config current-context` and get a yes
  before the first command that writes to a cluster. On a non-local context, confirm every
  `helm upgrade --install`, `kubectl create` and `kubectl delete` separately.
- **Never take a secret through the chat.** Do not ask the person to paste a password, client secret,
  token or database URL to you. Give them the command and have them run it in their own terminal
  (`read -rs VAR` and then the command). Never print a Secret's contents, and never commit one:
  `*.local.yaml` is gitignored for local overrides.
- **Pin versions.** Use one release tag everywhere: the `OS_IMAGE` in `image/Dockerfile`,
  `global.imageTag`, and the chart `--version` (the tag without its `v`). Never use `:latest`.
- **Check every step before the next one.** If a check fails, read events and logs before you
  retry. After two failed fixes, stop and report what you saw, the command you ran and its output.
- **Report progress as a short checklist.** It shows what passed, what failed and what is next.

## 1. Find out what they want

If the person has not said, ask which of these four they want:

1. **Try it locally.** This is one person on kind, minikube or Docker Desktop, with bundled Postgres
   and a local admin login, in about 5 minutes. Nothing from it carries over to a team deployment.
2. **Deploy for a team.** This is their own cluster with OIDC sign-in, external PostgreSQL, Envoy
   Gateway with DNS and TLS, and a CI-built org image.
3. **Check an existing install.** Run read-only health checks (section 5).
4. **Upgrade an existing install** (section 6).

If they cannot decide, recommend 1. It takes minutes, and it shows whether they want 2.

## 2. Pick the release

Find the latest tag, using the first source that works:

```bash
gh release view -R RapidataAI/poseidon-core --json tagName -q .tagName
curl -fsS https://api.github.com/repos/RapidataAI/poseidon-core/releases/latest | jq -r .tag_name
```

If neither works, ask the person for the tag. Then confirm the tag is installable:

```bash
export POSEIDON_TAG=v0.1.57   # the tag you found
helm show chart oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon --version "${POSEIDON_TAG#v}"
docker buildx imagetools inspect "ghcr.io/rapidataai/poseidon-core-os:${POSEIDON_TAG}" >/dev/null && echo os image ok
```

## 3. Try it locally

### 3.1 Preflight

Run these checks and show the results as a checklist. Fix or ask only about the ones that fail.

| Check | Command | Passes when | If not |
| --- | --- | --- | --- |
| Docker daemon | `docker info --format '{{.ServerVersion}}'` | prints a version | Start Docker Desktop or the daemon. |
| Helm | `helm version --short` | v3.19+ or v4 | Upgrade Helm. |
| kubectl | `kubectl version --client` | prints a version | Install kubectl. |
| Cluster | `kubectl config current-context` | `kind-*`, `minikube` or `docker-desktop` | See below. |
| Nodes ready | `kubectl get nodes` | every node `Ready` | Wait, or recreate the cluster. |
| StorageClass | `kubectl get storageclass` | one marked `(default)` | The vessel volume stays `Pending` without one. kind, minikube and Docker Desktop ship one, so a missing default means the cluster is unusual: ask. |
| Room for a vessel | `kubectl describe nodes \| grep -A6 'Allocated resources'` | about 1 CPU and 2 GiB still free | The vessel pod requests 500m CPU and 1 GiB for the agent, plus its Docker sidecar. Raise Docker Desktop's resources or minikube's `--cpus`/`--memory`. |
| Port 8080 | `lsof -iTCP:8080 -sTCP:LISTEN` | nothing listening | Use another local port in 3.4 (`18080:8080`). |

**Which cluster to use.** If there is no local cluster, offer to create one with
`kind create cluster --name poseidon` (kind must be installed) and wait for it to be ready. If the
context looks like a shared or cloud cluster, stop. The quickstart values run a privileged Docker
sidecar and a single local admin, so they are not for shared clusters. Ask whether they meant
option 2.

**The credential.** Ask whether they will sign in to Claude with a subscription or with an API key.
For a subscription, they create an OAuth token in their own terminal with `claude setup-token`
(it starts `sk-ant-oat`). For a key, they use an Anthropic API key. Either way they paste it into
the dashboard in 3.5, never into this chat.

### 3.2 Build the vessel image

No public Poseidon image ships Claude Code, so build one from this repo's `image/`:

```bash
docker build --build-arg OS_IMAGE="ghcr.io/rapidataai/poseidon-core-os:${POSEIDON_TAG}" \
  -t poseidon-vessel:local ./image
```

Load the image into the cluster:

- **kind:** `kind load docker-image poseidon-vessel:local --name <name>`. The name is the context
  without its `kind-` prefix.
- **minikube:** `minikube image load poseidon-vessel:local`.
- **Docker Desktop:** skip this step; the cluster sees local images.

Check the image arrived. On kind, run
`docker exec <name>-control-plane crictl images | grep poseidon-vessel`.

### 3.3 Install

```bash
helm upgrade --install poseidon oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon \
  --version "${POSEIDON_TAG#v}" \
  --namespace poseidon --create-namespace \
  -f deploy/values-quickstart.yaml \
  --set global.imageTag="${POSEIDON_TAG}" \
  --set images.vessel.repository=poseidon-vessel \
  --set images.vessel.tag=local

kubectl -n poseidon rollout status statefulset/poseidon-postgresql --timeout=5m
kubectl -n poseidon rollout status deploy/poseidon-operator --timeout=5m
kubectl -n poseidon rollout status deploy/poseidon-gateway --timeout=5m
```

If a rollout times out, run `kubectl -n poseidon get pods` and then `kubectl -n poseidon describe pod`
on the failing pod, and check its logs. The usual causes are an image pull failing (a wrong tag)
and Postgres stuck `Pending` (no default StorageClass).

### 3.4 Open the dashboard

```bash
kubectl -n poseidon get secret poseidon-local-auth -o jsonpath='{.data.POSEIDON_LOCAL_AUTH_PASSWORD}' | base64 -d
kubectl -n poseidon port-forward svc/poseidon-gateway 8080:8080
```

Run the port-forward in the background, or ask the person to keep it running in a terminal. Check
that `curl -fsS http://localhost:8080/health` succeeds. Then give them the URL
`http://localhost:8080`, the email `admin@poseidon.local`, and the generated password from the
`poseidon-local-auth` Secret, which survives gateway restarts and upgrades.

### 3.5 First vessel

Walk the person through these steps, then verify each one yourself:

1. They sign in, open **Settings › API keys**, and add their Claude credential.
2. They click **New chat** and send a small task, for example "list the tools on your PATH and run
   `docker run hello-world`".
3. You watch the vessel boot with `kubectl -n poseidon get vessels,pods -w`. It should reach
   `Running` within a minute or two.

If the vessel pod stays `Pending`, run `kubectl -n poseidon describe pod <vessel>`. The usual
causes are no room on the node or an unbound volume. If it shows `ErrImageNeverPull` or
`ImagePullBackOff`, the image from 3.2 is not in the cluster under `poseidon-vessel:local`.

Tell the person what this local install does **not** do:

- Only one person can sign in, through the local admin login.
- There are no session subdomains or exposed ports, because there is no ingress. Section 3.6 adds
  them on `*.poseidon.localhost` if they want an agent to serve them a page.
- Pull requests don't open. Core ships no VCS provider module.
- There is no file dump or Salvage, because there is no blob storage.

### 3.6 Optional: session hosts and exposed ports

Offer this once the first vessel works: it lets an agent hand them a link to a dev server it runs
(`http://<name>.<vessel>.poseidon.localhost`). Their browser resolves every `*.localhost` name to
their own machine, so it needs no DNS, certificate or CA. Port 80 is bound to `127.0.0.1` only,
because the traffic is unencrypted.
It needs a release whose chart ships `values-quickstart-exposures.yaml`; on an older one, stop.

1. **Browser.** It works in Chrome or Firefox. Safari refuses the sign-in cookies on
   `http://*.localhost`, so say so before they start.
2. **Port 80.** Check `lsof -iTCP:80 -sTCP:LISTEN` shows nothing. Then route it to Envoy:
   - **kind:** an existing cluster cannot gain a port mapping. Confirm they are fine recreating it,
     then create it with this config and reload the image (3.2):

     ```yaml
     kind: Cluster
     apiVersion: kind.x-k8s.io/v1alpha4
     nodes:
       - role: control-plane
         extraPortMappings:
           - containerPort: 30080
             hostPort: 80
             listenAddress: 127.0.0.1
     ```

   - **k3d:** create the cluster with `-p "127.0.0.1:80:80@loadbalancer" --k3s-arg "--disable=traefik@server:*"` (k3s's bundled Traefik would hold port 80), load the image with
     `k3d image import poseidon-vessel:local -c <name>`, and add
     `--set ingress.envoy.service.type=LoadBalancer` to the install in step 4.
   - **Anything else** (Docker Desktop, minikube): stop. Their load balancers bind every interface,
     and this traffic is unencrypted.
3. **Envoy Gateway.**

   ```bash
   helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 \
     -n envoy-gateway-system --create-namespace --wait
   ```

4. **Install** with the 3.3 command plus `-f deploy/values-quickstart-exposures.yaml` after
   `-f deploy/values-quickstart.yaml`. Then check:

   ```bash
   kubectl -n poseidon wait gateway/poseidon gateway/poseidon-sessions --for=condition=Programmed --timeout=3m
   curl -fsS --resolve poseidon.localhost:80:127.0.0.1 http://poseidon.localhost/health
   ```

5. **Open `http://poseidon.localhost`** instead of the port-forward and sign in again. The dashboard
   moves there because the terminal must share its site.
6. **First page.** In a new chat they ask: "Serve a small example website on port 4000 and give me
   its link." The link opens after one sign-in hop. If it shows a wake page, the dev server is not
   listening yet; if it loops back to the login page, they are on Safari.

### 3.7 Finish

Offer to clean up when they are done:

```bash
helm uninstall poseidon --namespace poseidon
kubectl delete namespace poseidon
kind delete cluster --name poseidon   # only if you created it
```

When they want a team deployment, start section 4 from a clean namespace.

## 4. Deploy for a team

Work in three phases. First interview the person and collect a fact sheet. Then verify every fact
against the real system. Only then write files and install. Keep the fact sheet in the chat as a
table that you update as you go.

### 4.1 This repo

1. The repo must be **private** and live in their organization. It publishes an image that
   contains Claude Code. Check with `gh repo view --json visibility,owner`. If it is still the
   public `RapidataAI/poseidon-starter`, have them click **Use this template** and clone their
   copy.
2. Add any toolchains their repos need to `image/Dockerfile` under `/usr/local/bin`, and list each
   command in `image/which.golden`. Ask which languages and CLIs their engineers' repos need.
3. Set the release: update `OS_IMAGE` in `image/Dockerfile` and `global.imageTag` in
   `deploy/values.yaml` to `POSEIDON_TAG`. Commit and push to `main`.
4. Wait for CI with `gh run watch` on the newest `build-image.yml` run. Note its commit SHA; that
   SHA is `images.vessel.tag`.

### 4.2 Interview and verify

Go through this table in order, one item at a time. Detect what you can, ask about the rest, then
verify. Every row fills one or more keys in `deploy/values.yaml`.

| Fact | Detect or ask | Verify | Values key |
| --- | --- | --- | --- |
| Target cluster | `kubectl config get-contexts`, then ask which one | `kubectl get nodes` | — |
| Cloud | Node labels (`eks.amazonaws.com`, `cloud.google.com`, `kubernetes.azure.com`) | — | `ingress.provider` (`gke` on GKE, otherwise `generic`) |
| Envoy Gateway | `kubectl get crd gateways.gateway.networking.k8s.io` and `kubectl get gatewayclass` | the CRD exists and a GatewayClass is `Accepted` | `ingress.enabled: true`. If it is missing, they install Envoy Gateway first (gateway.envoyproxy.io). |
| cert-manager | `kubectl get clusterissuers` | a public issuer is `Ready` | `ingress.clusterIssuer` |
| Internal CA issuer *(optional)* | Same list; ask which issuer is the internal CA | it is `Ready` and is not ACME | `vessel.sessionCertIssuer`. Leave it `""` to skip exposed ports for now. |
| Hostnames | Ask for the dashboard host, for example `poseidon.acme.com` | — | `ingress.host`, `gateway.oidc.redirectURL`, `cookieDomain` (`.` + host), `vessel.baseDomain` (= host) |
| DNS | — | `dig +short <host>` and `dig +short test123.<host>` both resolve to the Envoy Gateway load balancer (`kubectl get svc -A \| grep envoy`) | Re-check this after install if the load balancer address only appears then. |
| StorageClass | `kubectl get storageclass` | it supports ReadWriteOnce, and the vessel nodes can attach it | `vessel.storage.storageClass` |
| Docker isolation | `kubectl get runtimeclass gvisor` | it exists | `vessel.dind.mode: gvisor`. Otherwise use `privileged`, only on a dedicated vessel node pool (`vessel.nodeSelector`). |
| PostgreSQL | Ask for the host and database. The person creates the URL Secret themselves. | They run `psql "$DATABASE_URL" -c "select name from pg_available_extensions where name in ('vector','ltree')"` and both names come back | `gatewayDb.urlSecretName`. Add `gatewayDb.caSecretName` for `sslmode=verify-full`. |
| OIDC | Ask for the issuer URL and client ID | `curl -fsS <issuer>/.well-known/openid-configuration \| jq .issuer` returns the same URL; the client allows redirect `https://<host>/auth/callback` | `gateway.oidc.*`. `clientAuth` is `secret` unless they use a public client. |
| Roles | Ask for the admin emails and IdP group names | — | `gateway.authz.admins`, `gateway.authz.roleMap`, `groupsClaim`. Keep `defaultRole: none`. |
| Org image pull | Is the registry private to the cluster? | `kubectl -n poseidon get secret ghcr-pull-secret` after 4.3 | `images.vessel.repository`, `images.vessel.tag` (the SHA from 4.1), `images.pullSecrets` |
| Secrets backend | `kubectl get crd externalsecrets.external-secrets.io` | — | `secrets.mode: existing` unless they want External Secrets |
| Blob storage *(optional)* | Ask: S3, GCS, filesystem, or none | the bucket exists and the gateway's ServiceAccount can reach it (IRSA, Workload Identity or a key Secret) | `storage.*`. Without it there is no file dump, transcript archive or Salvage. |
| VCS *(optional)* | Explain that core ships no VCS provider module | — | Leave `vcs.*` commented out unless they have a provider module. |

### 4.3 Write and validate

1. Edit `deploy/values.yaml` from the fact sheet and show the person the diff.
2. Render the chart. Fix every error before going on:

   ```bash
   helm template poseidon oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon \
     --version "${POSEIDON_TAG#v}" -f deploy/values.yaml > /dev/null
   ```

3. Create the namespace and the Secrets. The person runs the commands that contain secrets:

   ```bash
   kubectl create namespace poseidon
   read -rs DATABASE_URL; kubectl -n poseidon create secret generic poseidon-gateway-db-url --from-literal=DATABASE_URL="$DATABASE_URL"
   kubectl -n poseidon create secret generic poseidon-oidc-cookie --from-literal=OIDC_COOKIE_SECRET="$(openssl rand -hex 32)"
   read -rs OIDC_CLIENT_SECRET; kubectl -n poseidon create secret generic poseidon-oidc-client --from-literal=OIDC_CLIENT_SECRET="$OIDC_CLIENT_SECRET"
   # Private org image: a pull secret named as in images.pullSecrets
   read -rs GHCR_TOKEN; kubectl -n poseidon create secret docker-registry ghcr-pull-secret --docker-server=ghcr.io --docker-username=<user> --docker-password="$GHCR_TOKEN"
   ```

   Verify that each Secret exists, without printing its contents:
   `kubectl -n poseidon get secrets`.
4. Commit `deploy/values.yaml`. It holds no secrets.

### 4.4 Install and verify

Ask how they deploy: with Helm directly, or with Argo CD.

- **Helm:** after confirming the context, run
  `helm upgrade --install poseidon oci://ghcr.io/rapidataai/poseidon-core-charts/poseidon --version "${POSEIDON_TAG#v}" --namespace poseidon -f deploy/values.yaml`.
- **Argo CD:** write a multi-source `Application` and have them apply it through their GitOps
  repo.
  - Source 1 is the chart: `repoURL: ghcr.io/rapidataai/poseidon-core-charts`, `chart: poseidon`,
    `targetRevision` set to the tag without its `v`, and
    `helm.valueFiles: [$values/deploy/values.yaml]`.
  - Source 2 is this repo, with `ref: values`.

Then verify, in this order:

1. Run `kubectl -n poseidon rollout status deploy/poseidon-gateway` and the same for
   `deploy/poseidon-operator`. Check the gateway logs for errors.
2. Run `kubectl get certificate -A | grep -i poseidon`. Every certificate should be `Ready`.
3. Run `curl -fsS https://<host>/health`.
4. The person signs in through their IdP as an admin. Then they add their Claude credential under
   **Settings › API keys** and start a chat.
5. Watch the vessel with `kubectl -n poseidon-sessions get vessels,pods -w` until it reaches
   `Running`. Then have them open the browser terminal from the chat.
6. Point them at **Settings › What sessions get** to start the org pack. A good first file is
   `rules/00-org.md`, with their repo catalog and PR conventions. Org rules never go into the
   image.

Finish with a summary covering:

- what is deployed: the release, the hosts and the enabled modules;
- what was left optional: blob storage, exposed ports, VCS;
- how to upgrade, which is section 6.

## 5. Check an existing install

Run these checks read-only and report a checklist. Change nothing without asking.

- Release and values:
  - `helm -n poseidon list` shows the release and its chart version.
  - The `global.imageTag` in `helm -n poseidon get values poseidon` matches the chart version.
  - `OS_IMAGE` in `image/Dockerfile` names the same release.
- Pods:
  - `kubectl -n poseidon get pods` shows every pod `Running`, with no recent restarts.
  - The gateway and operator logs from the last hour have no `"level":"ERROR"` lines (the logs are JSON).
- Health: `/health` answers. Certificates are `Ready`. The Envoy Gateway `Gateway` is
  `Programmed` (`kubectl get gateway -A`).
- Vessels:
  - `kubectl get vessels -A` shows no vessel stuck outside `Running` or `Sleeping`.
  - `kubectl get pvc -A | grep -c Bound` gives the retained volume count. Compare it with
    `vessel.retentionDays`.
- Releases: compare the deployed tag with the latest release (section 2) and say how far behind it is.

## 6. Upgrade

1. Find the new tag (section 2) and read its notes with
   `gh release view <tag> -R RapidataAI/poseidon-core`. Point out any change to Helm keys or CRDs.
2. Bump `OS_IMAGE` in `image/Dockerfile`, push, and wait for CI. Note the new image SHA.
3. Bump `global.imageTag` and `images.vessel.tag` in `deploy/values.yaml`, along with the chart
   version, which is `--version` or `targetRevision`. The gateway, operator and platform images must
   stay on one tag.
4. Render it with `helm template` and fix any errors. The chart fails with a message naming the
   replacement key when a key was renamed.
5. Offer **Settings › Maintenance** and a Postgres snapshot before upgrading.
6. Run `helm upgrade`, or merge for Argo CD. Then verify as in 4.4. Running vessels stay on their
   images until they sleep; a sleeping vessel moves to the new images on its next wake.
