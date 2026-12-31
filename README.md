# Rancher CLI + kubectl

[![Build and publish](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml/badge.svg?branch=main)](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml)
[![GitHub release](https://img.shields.io/github/v/release/MardorZ/rancher-cli?label=release)](https://github.com/MardorZ/rancher-cli/releases/latest)
[![Docker pulls](https://img.shields.io/docker/pulls/mardorz/rancher-kubectl)](https://hub.docker.com/r/mardorz/rancher-kubectl)
[![License](https://img.shields.io/badge/license-MIT-2563eb)](LICENSE)

Run **Rancher CLI** and **kubectl** in the same CI job. The image includes
curl, jq, CA certificates and a shell on Debian stable-slim. The same tag runs
on **Linux/amd64** and **Linux/arm64**. No entrypoint overrides are needed.

[Current versions and digests](IMAGES.md) · [GitHub Packages](https://github.com/MardorZ/rancher-cli/pkgs/container/rancher-kubectl) · [Docker Hub](https://hub.docker.com/r/mardorz/rancher-kubectl/tags) · [Releases](https://github.com/MardorZ/rancher-cli/releases)

## How to use the image

Choose one public registry. Try both tools without a cluster or credentials.

```sh
IMAGE=ghcr.io/mardorz/rancher-kubectl:kubectl-1.38
# Docker Hub alternative
# IMAGE=mardorz/rancher-kubectl:kubectl-1.38

docker run --rm "$IMAGE" rancher --version
docker run --rm "$IMAGE" kubectl version --client
```

### Choose a tag

Match kubectl to your API server's minor version. Kubernetes supports
[one minor version of skew](https://kubernetes.io/releases/version-skew-policy/#kubectl)
in either direction. A Rancher CLI version alone does not determine your
cluster's Kubernetes version.

| Example | What stays fixed | What can change |
| --- | --- | --- |
| `@sha256:…` | The complete multi-platform image | Nothing. Copy a [digest reference](IMAGES.md) into your deploy job. |
| `2.16.1-kubectl-1.38.0` | Both clients | Debian packages |
| `kubectl-1.37` | The kubectl minor | Patches, Rancher CLI and Debian packages |
| `2.16.1` | Rancher CLI | Newest kubectl and Debian packages while this Rancher CLI is current |
| `latest` | Neither client | Newest stable pair and Debian packages |

We track the current kubectl minor and the previous two. When a minor leaves
this window its existing tags stop receiving updates. Check the [image list](IMAGES.md)
for active pairs. Older releases may be amd64-only.

### GitHub Actions

Use a container job on a Linux runner. This example checks rollout status with
a dedicated, self-contained kubeconfig stored as an environment secret.
Set `NAMESPACE` and `DEPLOYMENT` as environment variables in GitHub's staging
environment. The runner must be able to reach the Kubernetes API.

```yaml
name: Check staging rollout
on: workflow_dispatch
permissions: {}
jobs:
  status:
    runs-on: ubuntu-latest
    environment: staging
    container: ghcr.io/mardorz/rancher-kubectl:kubectl-1.37
    steps:
      - name: Wait for the deployment
        env:
          KUBE_CONFIG: ${{ secrets.KUBE_CONFIG }}
          NAMESPACE: ${{ vars.NAMESPACE }}
          DEPLOYMENT: ${{ vars.DEPLOYMENT }}
        run: |
          set -eu
          umask 077
          KUBECONFIG=$(mktemp)
          export KUBECONFIG
          trap 'rm -f "$KUBECONFIG"' EXIT
          printf '%s\n' "$KUBE_CONFIG" > "$KUBECONFIG"
          unset KUBE_CONFIG
          kubectl rollout status "deployment/$DEPLOYMENT" \
            --namespace "$NAMESPACE" --timeout=5m
```

### Bitbucket Pipelines

Use the image on the **deploy step** after your application build has pushed its
image. This standalone `bitbucket-pipelines.yml` example restarts an existing
Deployment on pushes to `main` and waits up to five minutes for it to become ready.

```yaml
pipelines:
  branches:
    main:
      - step:
          name: Restart staging deployment
          image: ghcr.io/mardorz/rancher-kubectl:2.16.1-kubectl-1.38.0
          deployment: staging
          script:
            - |
              set -eu
              job_home=$(mktemp -d)
              trap 'rm -rf -- "$job_home"' EXIT
              export HOME="$job_home"
              rancher login "$RANCHER_SERVER_URL" \
                --token "$RANCHER_TOKEN" \
                --context "$RANCHER_CONTEXT"
              rancher kubectl rollout restart "deployment/$DEPLOYMENT" \
                --namespace "$NAMESPACE"
              rancher kubectl rollout status "deployment/$DEPLOYMENT" \
                --namespace "$NAMESPACE" --timeout=5m
```

Set these variables under **Repository settings → Deployments → staging**.
Use a runner that can reach your Rancher server.

| Variable | Value |
| --- | --- |
| `RANCHER_SERVER_URL` | Rancher URL, e.g. `https://rancher.example.com` |
| `RANCHER_TOKEN` | **Secured variable.** Use a dedicated automation token with only the required permissions. |
| `RANCHER_CONTEXT` | Cluster and project IDs, e.g. `c-xxxxx:p-yyyyy` |
| `NAMESPACE` | Target Kubernetes namespace, e.g. `staging` |
| `DEPLOYMENT` | Deployment name, e.g. `web` |

Keep TLS verification enabled. For a private CA, mount its certificate and add
`--cacert /path/to/ca.pem` to `rancher login`. Keep Rancher credentials out of
caches, artifacts and logs.

> [!TIP]
> A restart keeps the Deployment's current image reference. If each build has
> its own tag or digest, replace the restart command with the command below
> and keep the rollout status check. Set `CONTAINER` to the container name in
> the pod spec and `APP_IMAGE` to the full application image reference.

```sh
rancher kubectl set image "deployment/$DEPLOYMENT" \
  "$CONTAINER=$APP_IMAGE" --namespace "$NAMESPACE"
```

### Use an existing kubeconfig

For direct Kubernetes access, mount a trusted, self-contained kubeconfig
read-only. The following command lists Deployments in the current namespace.

```sh
docker run --rm \
  -v "$HOME/.kube/config:/tmp/kubeconfig:ro" \
  -e KUBECONFIG=/tmp/kubeconfig \
  ghcr.io/mardorz/rancher-kubectl:kubectl-1.38 kubectl get deployments
```

### Restricted runners

The default user remains root for CI systems that mount a workspace.
An arbitrary numeric UID also works with a writable home and temporary directory.

```sh
docker run --rm --user 10001:10001 --read-only --tmpfs /tmp \
  -e HOME=/tmp ghcr.io/mardorz/rancher-kubectl:latest rancher --version
```

## Builds and releases

The [workflow](.github/workflows/docker.yml) checks the
[stable Rancher CLI release](https://github.com/rancher/cli/releases/latest) and
[stable kubectl channels](https://dl.k8s.io/release/stable.txt) every six hours.
It rebuilds on client changes and refreshes Debian packages weekly.

1. Validate upstream [versions and checksums](versions.json) for both architectures.
2. Build natively and run each client pair offline, including a non-root kubectl dry run.
3. Assemble multi-platform indexes, verify the tags locally, then publish to both registries.
4. Verify the remote digests, update [current image pins](IMAGES.md) and create one
   GitHub release per new pair. Release notes retain the original build digest.

Pull requests run the build and local checks without publishing. See
[Contributing](CONTRIBUTING.md) for local builds and recovery instructions.

## License

The build scripts and documentation use the [MIT license](LICENSE).
Bundled software retains its upstream licenses. This is an independent image.
