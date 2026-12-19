# Rancher CLI and kubectl for CI/CD

[Docker Hub tags](https://hub.docker.com/r/mardorz/rancher-kubectl/tags) · [Build and publish](https://github.com/MardorZ/rancher-cli/actions/workflows/docker.yml)

Use this Linux/amd64 image in deployment jobs that manage Rancher clusters or
Kubernetes resources. It includes curl, jq and CA certificates on Debian stable-slim.

| Image tags | Rancher CLI | kubectl |
| --- | --- | --- |
| `2.16.1`, `latest` | [v2.16.1](https://github.com/rancher/cli/releases/tag/v2.16.1) | [v1.38.0](https://kubernetes.io/releases/) |

```sh
docker run --rm mardorz/rancher-kubectl:2.16.1 rancher --version
docker run --rm mardorz/rancher-kubectl:2.16.1 kubectl version --client
```

The version tag tracks the Rancher CLI release. Pin the image digest for an
exact build. Check the [kubectl version skew policy](https://kubernetes.io/releases/version-skew-policy/#kubectl)
before switching a pipeline to `latest`. The client must be within one minor
version of the Kubernetes API server.

## Build and publish

The Dockerfile pins both client versions and verifies each download with SHA-256.
To upgrade, update the version arguments and their matching checksums from
[Rancher releases](https://github.com/rancher/cli/releases) and the
[kubectl Linux downloads](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/).
Update the table above in the same commit.

Pull requests build the image and run both clients. Changes to the Dockerfile,
build script, build context rules or workflow on `main` also publish the version
tag and `latest` from the same build. To rebuild with updated Debian packages,
select **Run workflow** on `main` in GitHub Actions. Publishing uses the
`DOCKERHUB_TOKEN` repository secret for the `mardorz` account.

For a local build with Docker and PowerShell 7, run
`./build_and_upload.ps1 -BuildOnly`. To publish locally, first sign in with
`docker login`, then run `./build_and_upload.ps1` without the switch.
