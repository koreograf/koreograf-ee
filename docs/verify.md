# Verifying a published image

Each release publishes `ghcr.io/koreograf/koreograf-ee` for `linux/amd64` and
`linux/arm64` with an SBOM, a provenance attestation, and a keyless cosign
signature over the manifest list digest. This page shows how to check them.

## Tags and digests

A release `0.1.0` publishes exactly two tags:

- `ghcr.io/koreograf/koreograf-ee:0.1.0` (`<version>`)
- `ghcr.io/koreograf/koreograf-ee:v0.1.0` (`v<version>`)

There is no `latest` tag. Both tags point to the same manifest list digest.
The image label `org.opencontainers.image.version` holds the release version
without the leading `v` (`0.1.0`).

Read the manifest list and its digest:

```sh
docker buildx imagetools inspect ghcr.io/koreograf/koreograf-ee:v0.1.0
docker buildx imagetools inspect ghcr.io/koreograf/koreograf-ee:v0.1.0 \
  --format '{{json .Manifest}}'
```

The manifest list contains the platform manifests and the attestation
manifests for the SBOM and provenance. Pin deployments by the manifest list
digest instead of a tag:

```text
ghcr.io/koreograf/koreograf-ee@sha256:<digest>
```

## Verify the signature

Verification uses the public Sigstore trust root; no private key is needed.
Set `DIGEST` to the manifest list digest from the previous command, for
example `sha256:<digest>`:

```sh
DIGEST='sha256:<digest>'
cosign verify \
  --certificate-identity-regexp '^https://github\.com/koreograf/koreograf-ee/\.github/workflows/release\.yml@refs/(heads/main|tags/v.*)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  "ghcr.io/koreograf/koreograf-ee@${DIGEST}"
```

The certificate identity is the release workflow:

- A push of a `v*` tag signs as
  `https://github.com/koreograf/koreograf-ee/.github/workflows/release.yml@refs/tags/v<version>`.
- When release-please calls the reusable release workflow from `main`, the job
  signs as
  `https://github.com/koreograf/koreograf-ee/.github/workflows/release.yml@refs/heads/main`.

The OIDC issuer is GitHub Actions
(`https://token.actions.githubusercontent.com`). `cosign verify` checks the
signature on the digest and fails if the identity or issuer does not match or
if the image was changed. You can also pass `ghcr.io/koreograf/koreograf-ee:v0.1.0`
instead of the digest, but verify the digest you deploy.

## Read the SBOM and provenance

`docker buildx imagetools inspect` extracts the attestations stored with the
manifest list. The output is JSON keyed by platform:

```sh
docker buildx imagetools inspect ghcr.io/koreograf/koreograf-ee:v0.1.0 \
  --format '{{json .SBOM}}'
docker buildx imagetools inspect ghcr.io/koreograf/koreograf-ee:v0.1.0 \
  --format '{{json .Provenance}}'
```

`--format '{{json .SBOM}}'` prints the SPDX SBOM documents for `linux/amd64`
and `linux/arm64`. `--format '{{json .Provenance}}'` prints the SLSA
provenance for both platforms, including the source repository and commit.
The plain `docker buildx imagetools inspect ghcr.io/koreograf/koreograf-ee:v0.1.0`
output also lists the platform and attestation manifests.

## Mirror to a private registry

Copy the image together with its signature and attestations. Do not use a
plain `docker pull` and `docker push`, which drops the signature and
attestation artifacts. Log in to both registries first, then copy the digest
to a tag in the private registry:

```sh
cosign copy -f ghcr.io/koreograf/koreograf-ee@sha256:<digest> \
  registry.example.com/koreograf/koreograf-ee:0.1.0
```

`cosign copy` copies the manifest list, all platform images, the signature,
and the attestations. The manifest list keeps the same digest, and the
signature travels as an OCI artifact attached to that digest, so it is
verified against the same `@sha256:<digest>` in the private registry. Confirm
the digest with
`docker buildx imagetools inspect registry.example.com/koreograf/koreograf-ee:0.1.0 --format '{{json .Manifest}}'`.

Skopeo can also mirror all platforms with `skopeo copy --all`; make sure the
signature and attestation artifacts are copied as well (for example with
`cosign copy -f` or `oras copy -r`). Newer cosign versions print a
deprecation notice for `cosign copy` and suggest `oras copy -r`, which copies
the image and its referrers.

Verify the copy with the same identity and issuer flags against the private
registry:

```sh
cosign verify \
  --certificate-identity-regexp '^https://github\.com/koreograf/koreograf-ee/\.github/workflows/release\.yml@refs/(heads/main|tags/v.*)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  "registry.example.com/koreograf/koreograf-ee@sha256:<digest>"
```

This verifies that the mirrored digest still carries the keyless signature
from the release workflow. Check the SBOM and provenance against the mirrored
reference with the same `docker buildx imagetools inspect` commands.
