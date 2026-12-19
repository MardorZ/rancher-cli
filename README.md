# Rancher CLI + kubectl

[![Build and publish](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml/badge.svg?branch=main)](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml)
[![GitHub release](https://img.shields.io/github/v/release/MardorZ/rancher-cli?label=release)](https://github.com/MardorZ/rancher-cli/releases/latest)
[![Docker pulls](https://img.shields.io/docker/pulls/mardorz/rancher-kubectl)](https://hub.docker.com/r/mardorz/rancher-kubectl)
[![License](https://img.shields.io/badge/license-MIT-2563eb)](LICENSE)

Run deployments against Rancher-managed Kubernetes clusters without installing
tools in every CI job. This **Linux/amd64** image bundles Rancher CLI, kubectl,
curl, jq and CA certificates on Debian stable-slim.

[GitHub Packages](https://github.com/MardorZ/rancher-cli/pkgs/container/rancher-kubectl) ·
[Docker Hub](https://hub.docker.com/r/mardorz/rancher-kubectl/tags) ·
[Releases](https://github.com/MardorZ/rancher-cli/releases) ·
[Bitbucket example](#bitbucket-pipelines)

## How to use the image

Choose either registry. Both serve the same image, and public pulls need no credentials.

```sh
docker pull ghcr.io/mardorz/rancher-kubectl:latest
# Or use Docker Hub
docker pull mardorz/rancher-kubectl:latest
```

Check the tools locally without connecting to a cluster.

```sh
IMAGE=ghcr.io/mardorz/rancher-kubectl:latest
docker run --rm "$IMAGE" rancher --version
docker run --rm "$IMAGE" kubectl version --client
```

### Choose a tag

| Example | Use it when you want |
| --- | --- |
| `2.16.1-kubectl-1.38.0` | Both CLI versions pinned for a pipeline |
| `2.16.1` | Rancher CLI 2.16.1 with kubectl updates while that Rancher release is current |
| `latest` | The newest published build for a quick test |

For a byte-for-byte pin, use the `@sha256:…` reference in the
[release notes](https://github.com/MardorZ/rancher-cli/releases/latest).
Version tags can receive Debian rebuilds. Choose a kubectl version
[within one minor version of your API server](https://kubernetes.io/releases/version-skew-policy/#kubectl).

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
  ghcr.io/mardorz/rancher-kubectl:latest kubectl get deployments
```

## Builds and releases

The [workflow](.github/workflows/docker.yml) checks the
[stable Rancher CLI release](https://github.com/rancher/cli/releases/latest) and
[stable kubectl version](https://dl.k8s.io/release/stable.txt) every six hours.
Scheduled checks skip the build when neither version advances.

1. Validate release metadata, verify SHA-256 checksums and test both clients.
2. Push the three tags to both registries and compare the reported digests.
3. Save updated pins in the [Dockerfile](Dockerfile) and create one GitHub
   release per client pair. Rebuilds preserve the original release notes.

Pull requests run tests without publishing. See [Contributing](CONTRIBUTING.md)
for local builds and manual releases.

## License

The build scripts and documentation use the [MIT license](LICENSE).
Bundled software retains its upstream licenses. This is an independent image.
