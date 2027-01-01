# Vulnerability policy

This image is meant to hold no known fixable vulnerabilities. The scan workflow
in [`.github/workflows/scan.yml`](../.github/workflows/scan.yml) enforces that
policy with Trivy 0.77.0.

## What the workflow scans

- On every pull request (and on manual `workflow_dispatch`), the `scan` and
  `scan (arm64)` jobs build the image from scratch for `linux/amd64` and
  `linux/arm64` with `--pull --no-cache` on native runners. They scan the
  operating system and library packages of each architecture, and they run
  the secret scanner. The amd64 job also scans the `Dockerfile` for
  misconfigurations with `trivy config`.
- The release workflow calls the same scan jobs for the tag. A nested
  `workflow_call` keeps the original `push` event. Both jobs run whenever
  the event is not the nightly schedule. The release publishes and signs
  only after both architecture scans ran and passed. A skipped scan fails
  the release.
- On the nightly schedule (and on manual `workflow_dispatch`), the `nightly`
  job rebuilds the image from scratch for both `linux/amd64` and
  `linux/arm64` on native runners and scans each result. The `published`
  jobs get the digest of each platform manifest from the latest published
  release. The jobs then scan `linux/amd64` and `linux/arm64` on matching
  runners. They use those published digests and do not rebuild the image.
  If no release or image exists yet, they print a notice and skip without
  failing.
- The pull request `scan` jobs upload SARIF results for the image and the
  `Dockerfile` to GitHub code scanning. A release call does not upload
  SARIF. Only those jobs have `security-events: write`.
- No repository secret is needed. The Trivy database is cached by the Trivy
  action and the Trivy version and all actions are pinned.

## What fails the build

- Any `HIGH` or `CRITICAL` image vulnerability in an OS or library package
  that has a fixed version. Trivy runs with `--ignore-unfixed` for this gate.
- Any `HIGH` or `CRITICAL` misconfiguration that `trivy config` finds in the
  `Dockerfile`.
- Any secret found by the Trivy secret scanner in the image.
- An invalid entry in [`.trivyignore.yaml`](../.trivyignore.yaml): every
  entry needs a non-empty `statement` with the reason and an `expired_at`
  date. The ignore file validation job fails the workflow otherwise.

Unfixed findings do not fail the pull request job. They are listed in the job
summary under `Unfixed HIGH/CRITICAL findings` so they stay visible.

## A CVE without a fix

Track every unfixed CVE in a GitHub issue. Include the CVE identifier, the
package and version, the affected architecture if it differs, and a link to
the advisory or the base image tracking issue. If the package comes from the
base image, report it to the base image maintainer as well, as described in
[`SECURITY.md`](../SECURITY.md). An unfixed CVE stays in the job summary and
does not fail the build. Remove the issue when a fixed package is available
and the image is rebuilt.

## How to ignore a finding

Add a temporary entry to [`.trivyignore.yaml`](../.trivyignore.yaml) only when
the finding is not exploitable in this image or a fix is not yet practical.
Each entry must have both keys, or the workflow fails:

```yaml
vulnerabilities:
  - id: CVE-2026-00000
    statement: "Not reachable: the affected code path is not used in this image."
    expired_at: 2027-01-31
```

Use the matching Trivy section (`vulnerabilities`, `misconfigurations`,
`secrets`, or `licenses`) and the finding ID from the report. `statement`
must be a non-empty reason and `expired_at` must be a `YYYY-MM-DD` date. The
date is an expiry date: keep the entry short-lived, renew it only with a new
statement and date, and remove the entry as soon as the finding is fixed or
the image changes so it no longer applies. The file starts empty.

## How a finding leads to a patch release

The nightly run is the warning that a published image is now affected by a
new CVE or a package update. When the nightly `nightly` or `published` job
fails, fix the cause and cut a patch release:

1. Update the base image digest, a pinned apk package, or another locked
   dependency. Use a version that contains the fix. Renovate opens pull
   requests for these updates. For a manual change, update `Dockerfile` or
   `requirements.txt` as necessary. See [`docs/base-image.md`](base-image.md)
   for the base image choice and the apk pins.
2. Use a Conventional Commit with the `fix:` type for the change, for example
   `fix: update the Wolfi base image digest`. With release-please enabled,
   `fix:` commits produce a patch release.
3. Merge through a pull request. The `scan` jobs must show that neither
   architecture image has a fixable `HIGH` or `CRITICAL` finding. The
   release workflow runs those scans again for the tag. It publishes and
   signs the new image only after both scans ran and passed.
4. If the next nightly run is still red, repeat. Never ignore a finding just
   to make the nightly green; add a time-limited ignore with a statement only
   when the exemption is justified.
