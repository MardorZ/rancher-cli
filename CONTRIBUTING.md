# Contributing

Open a pull request against `main`. Describe the behavior you changed and
include the tests you ran. Never include a Rancher token, a kubeconfig file
or unredacted login output in an issue, a commit or a build log.

## Test a change

Use PowerShell 7 from the repository root. The updater tests run offline and
use a temporary Dockerfile. Building requires Docker with Linux/amd64 support.

```powershell
./tests/update_versions.ps1
./build_and_upload.ps1 -BuildOnly
```

To test against the current upstream releases, run `./update_versions.ps1`
and review `git diff -- Dockerfile`. Keep each version next to its checksum.
The updater rejects checksum changes for a version that is already pinned.

## Publishing

Changes to the build files, tests or workflow on `main` trigger a build.
The scheduled checks run at 00:17, 06:17, 12:17 and 18:17 UTC.
Use **Actions → Rancher CLI image → Run workflow** on `main` to refresh
Debian packages or recover from a failed publish. If a registry push fails,
check both registries before retrying. Tags update individually.

GitHub Actions uses its job token for GitHub Packages and the repository
secret `DOCKERHUB_TOKEN` for Docker Hub. Only the release job can commit
new pins and create releases. To publish to both registries, use the workflow.
Running `./build_and_upload.ps1` locally without `-BuildOnly` pushes to Docker
Hub alone and requires a Docker Hub login.

GitHub may [disable scheduled workflows after 60 days of inactivity](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
Re-enable the workflow in Actions if necessary.
