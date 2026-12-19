# Rancher CLI and kubectl for CI/CD

[Docker Hub tags](https://hub.docker.com/r/mardorz/rancher-kubectl/tags) · [Build and publish](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml)

Use this Linux/amd64 image in deployment jobs that manage Rancher clusters or
Kubernetes resources. It includes curl, jq and CA certificates on Debian stable-slim.

## Choosing an image

The [Dockerfile](Dockerfile) records the current versions and SHA-256 checksums.
The workflow publishes three tags for each build. For example, with Rancher CLI
2.16.1 and kubectl 1.38.0 the tags are as follows.

| Tag | Tracks |
| --- | --- |
| `2.16.1-kubectl-1.38.0` | Both client versions |
| `2.16.1` | Rancher CLI 2.16.1, including kubectl updates while it is current |
| `latest` | The most recent successful build |

```sh
docker run --rm mardorz/rancher-kubectl:latest rancher --version
docker run --rm mardorz/rancher-kubectl:latest kubectl version --client
```

Pin the image digest for an exact build. Check the
[kubectl version skew policy](https://kubernetes.io/releases/version-skew-policy/#kubectl)
before switching a pipeline to `latest`. The client must be within one minor
version of the Kubernetes API server.

## Automatic updates

GitHub Actions checks the [latest stable Rancher CLI release](https://github.com/rancher/cli/releases/latest)
and [stable kubectl version](https://dl.k8s.io/release/stable.txt) every six hours
at 00:17, 06:17, 12:17 and 18:17 UTC. Scheduled runs skip the build when neither
version has advanced. The updater rejects malformed metadata and changes to a
checksum for an unchanged version. It never downgrades a client.

When either version advances, the build verifies both downloads with SHA-256
and checks the installed client versions before pushing the three tags.
Only after all pushes succeed does a separate job commit the updated Dockerfile
to `main`. Failed releases are retried on the next scheduled check.

Pull requests build and test the pinned versions without publishing. Changes
to the build files or workflow on `main` and **Run workflow** on `main` also
check for updates and force a rebuild, even if only Debian packages changed.
Publishing uses the `DOCKERHUB_TOKEN` repository secret for `mardorz`.

GitHub can [disable scheduled workflows after 60 days of repository inactivity](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
If needed, re-enable the workflow in Actions and run it manually once.

## Local builds

With Docker and PowerShell 7, optionally run `./update_versions.ps1` to refresh
the local Dockerfile, then run
`./build_and_upload.ps1 -BuildOnly`. To publish locally, first sign in with
`docker login`, then run `./build_and_upload.ps1` without the switch.
