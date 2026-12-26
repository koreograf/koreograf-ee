# Base image choice

The base image decides most of the vulnerability count and the final image
size. This image must be small, rebuildable, and work on `linux/amd64` and
`linux/arm64`. The contract is in [contract.md](contract.md).

## Measurement

Measured on 2026-12-14 UTC on a clean `linux/amd64` host with Docker 29.9.3,
Buildx 0.39.0, crane 0.22.1, and Trivy 0.77.0. Trivy vulnerability database:
version 2, updated 2026-12-14 19:30 UTC (downloaded 2026-12-14 22:42 UTC).
The cache was refreshed first:

```sh
trivy image --download-db-only
```

Candidates and resolved references at measurement time:

- Baseline: `ghcr.io/ansible-community/community-ee-base:2.21.5-2`
  (`@sha256:d42f2597080e8e34ce4d1f70f66f987fc841bd0bbeb680f8d234e94ef1afc60a`)
- Wolfi: `cgr.dev/chainguard/wolfi-base:latest`
  (`@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063`)
- Alpine: `alpine:3.25.0`
  (`@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc`)
- Debian: `debian:trixie-slim`
  (`@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0`)
- UBI minimal: `registry.access.redhat.com/ubi9/ubi-minimal:latest`
  (`@sha256:969c614c9128a36df6652a1b2a4e8cd20f3bb8ee0e95b4a2942389d374e82d74`)

Vulnerability counts (HIGH and CRITICAL, os and library packages):

```sh
trivy image --image-src docker --scanners vuln --severity HIGH,CRITICAL \
  --format json --output all.json IMAGE
trivy image --image-src docker --scanners vuln --severity HIGH,CRITICAL \
  --ignore-unfixed --format json --output fixable.json IMAGE
```

`all` counts every HIGH/CRITICAL finding; `fixable` counts only findings with a
fixed version (the `--ignore-unfixed` run). Counts are for `linux/amd64`.

Compressed size is the sum of compressed layer sizes plus the image config
size, read from the platform manifest:

```sh
for arch in amd64 arm64; do
  crane manifest --platform "linux/$arch" IMAGE | python3 -c \
    'import json,sys; d=json.load(sys.stdin); print(sum(l["size"] for l in d.get("layers",[])) + d.get("config",{}).get("size",0))'
done
```

Package counts were taken inside the `linux/amd64` image: `rpm -qa | wc -l`
(Fedora, UBI), `dpkg-query -W -f='${Package}\n' | wc -l` (Debian), or
`apk info | wc -l` (Alpine, Wolfi). Python and tool package availability was
read with the distribution package manager after refreshing its index:
`apt-cache policy`, `apk policy`/`apk search`, `dnf`/`rpm`, or
`microdnf repoquery`. `flock` is in `util-linux` or the `flock` package except
on Alpine, where it is the BusyBox applet in `busybox` (and `util-linux` also
exists). OpenSSH client on Alpine is `openssh-client-default`.

## Results

HIGH/CRITICAL is shown as `HIGH/CRITICAL`. Sizes are compressed MiB on amd64
and arm64. Python is the version available as a package (the baseline ships
3.14.8 installed). Tool column: G = git, S = OpenSSH client, P = sshpass,
R = rsync, F = flock; all are available as packages in every candidate.

| Candidate | HIGH/CRIT all | HIGH/CRIT fixable | Packages | amd64 MiB | arm64 MiB | Python | Tools | libc |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| community-ee-base 2.21.5-2 | 0/1 | 0/1 | 168 | 212.14 | 212.14 | 3.14.8 | G S P R F | glibc 2.43 |
| Wolfi base (latest) | 0/0 | 0/0 | 20 | 7.81 | 6.70 | 3.13.6, 3.14.3 | G S P R F | glibc 2.44 |
| Alpine 3.25.0 | 0/0 | 0/0 | 16 | 3.69 | 4.01 | 3.14.11 | G S P R F | musl |
| Debian 13 trixie-slim | 53/0 | 7/0 | 78 | 28.46 | 28.80 | 3.13.5 | G S P R F | glibc 2.41 |
| UBI 9 minimal | 0/0 | 0/0 | 109 | 38.76 | 36.92 | 3.12, 3.14 (default 3.9) | G S P R F | glibc 2.34 |

The baseline's fixable finding is `CVE-2026-144304` in `certifi`. Debian's
seven fixable findings are HIGH severity. UBI 9 also offers Python 3.12 and
3.14 packages, though its default `python3` package is 3.9.

## Choice rule

The rule is applied in this order:

1. Zero fixable HIGH or CRITICAL findings.
2. Images for both `linux/amd64` and `linux/arm64`.
3. Python wheels work (glibc preferred over musl).
4. Required tools exist as distribution packages.
5. Free anonymous pull without a login.
6. The base is rebuilt often.

community-ee-base and Debian fail rule 1. Alpine has no fixable findings but
uses musl and loses on rule 3. UBI 9 minimal meets rules 1-6 but is 109
packages, about 38 MiB, and its default Python is older than 3.12. Wolfi base
meets every rule with 20 packages, under 8 MiB, glibc, Python 3.13/3.14, all
required tools, anonymous pull, and a build dated the measurement day.

## Chosen base

Use `cgr.dev/chainguard/wolfi-base:latest` pinned by digest:

```text
cgr.dev/chainguard/wolfi-base:latest@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063
```

Platform manifest digests at measurement time:
`linux/amd64` = `sha256:82b9256bd68ff9fe705d55c60f4775679cf25b3f901c11f4429d5d26bad301e4`,
`linux/arm64` = `sha256:26a96ad96947edfd9fa8722691df842f1b10803cc6e723ed4fba35d9ba4d090c`.
Verify a digest for both architectures with
`docker buildx imagetools inspect` before changing it. The Wolfi base only
publishes the `latest` tag, so the digest is the pin of the base layers;
Renovate updates the digest and the tag stays `latest`.

The digest does not freeze packages installed later with `apk add`. The
`Dockerfile` pins every package those instructions add, including
dependencies, as `package=version`. The image reads
`https://apk.cgr.dev/chainguard`, which keeps earlier versions, so a rebuild
of the same commit installs the same package set on `linux/amd64` and
`linux/arm64`. Renovate updates those pins from that repository. The final
image still removes the package manager after installation. CI fails when an
`apk add` package has no version pin.

## If the base stops getting updates

Switch to the next candidate in rule order: UBI 9 minimal pinned by digest,
installing `python3.12` explicitly and keeping the `python3` symlink on
`PATH` ahead of the system 3.9. If UBI also stops getting updates, use Alpine
3.25 and accept musl only after checking Python wheels for every locked
package; Debian becomes an option again only after its fixable findings reach
zero. Record the new measurement and digest in this file in the same change.
