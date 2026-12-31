# Contributing

Open a pull request against `main` and list the tests you ran. Never include a
Rancher token, a kubeconfig file or unredacted login output in an issue, a
commit or a build log.

## Local checks

Use PowerShell 7 from the repository root. The release tests run offline on
temporary files. For the image tests, use Docker with Linux containers.

```powershell
./tests/update_versions.ps1
./build_and_upload.ps1 -All
```

The build script defaults to your native architecture and the newest pinned
kubectl. `-All` tests all three pairs. `-Architecture arm64` or
`-Architecture amd64` selects a specific target if your Docker engine can run
it. The script now only builds locally, including when you pass `-BuildOnly`.
Pushing a local image would replace a multi-platform tag with a single CPU.

For a plain Docker build, omit `KUBECTL_VERSION` for the newest pair or use an
exact version from [versions.json](versions.json).

```sh
docker build --pull --build-arg KUBECTL_VERSION=1.37.4 -t local/rancher-kubectl .
docker run --rm local/rancher-kubectl kubectl version --client
```

To try the live lookup, run `./update_versions.ps1` and inspect
`git diff -- versions.json`. The updater uses `GH_TOKEN` if set, only for the
GitHub release request. It rejects missing assets, unexpected channels and
changed checksums for already pinned versions. Investigate these upstream
before changing pins. Both Linux architectures must pass.

## Publishing

- Pull requests test the checked-in pins on native amd64 and arm64 runners and
  rehearse tagging locally. These jobs have read-only repository access.
- On `main`, image-related changes trigger a full build. Checks at 00:17,
  06:17, 12:17 and 18:17 UTC compare the build inputs with the last successful
  publication. After seven days the next check refreshes Debian packages even
  if all clients are current.
- The [workflow](.github/workflows/docker.yml) passes tested OCI images between
  jobs as one-day artifacts. Only the publish job has package write access.
  It uses the job token for GHCR and `DOCKERHUB_TOKEN` for Docker Hub.
- The publisher checks both registries for each exact pair before updating
  minor tags, the Rancher version tag and finally `latest`. Tags move
  individually. Only the record job can update `versions.json` and `IMAGES.md`
  on `main` and create releases. Existing release notes stay unchanged.

## Recovery

If a build fails before publishing, no tags have moved. If publishing fails,
check the tag and digest lines in the job log to see how far it got.
Fix the cause, then use **Actions → Rancher CLI image → Run workflow** on
`main`. This rebuilds every active pair and reconciles the registries.
Use a previously verified digest while recovering from a partial update.

GitHub may [disable schedules after 60 days of inactivity](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
Re-enable the workflow in Actions if necessary.
