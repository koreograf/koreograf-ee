# Using the image
This image is the Ansible execution environment (EE) for
[Koreograf](https://github.com/koreograf/koreograf). It is the Ansible EE only;
OpenTofu and Shell use their own EEs (see [contract.md](contract.md)).

## Add it to Koreograf
1. Sign in as an administrator and open **Settings → Jobs**.
2. Create a **Global** execution environment with:
   - **Name**: `koreograf-ee`
   - **Tool**: Ansible
   - **Image**: `ghcr.io/koreograf/koreograf-ee@sha256:<digest>`
   - **Pull policy**: `if_not_present`, `always`, or `never`
3. Under **Settings → Jobs**, set this environment as the **default
   execution environment** for Ansible.

Only administrators can change a global environment. Templates without an
environment use the Ansible default; a template can still choose another
visible one. Use the mirror reference in **Image** for a mirror.

## Pull and verify by digest
Pin the manifest list digest; do not rely on a tag.

```sh
DIGEST='sha256:<digest>'
docker pull "ghcr.io/koreograf/koreograf-ee@${DIGEST}"
```

Check the keyless signature as described in
[Verifying a published image](verify.md):
```sh
cosign verify \
  --certificate-identity-regexp '^https://github\.com/koreograf/koreograf-ee/\.github/workflows/release\.yml@refs/(heads/main|tags/v.*)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  "ghcr.io/koreograf/koreograf-ee@${DIGEST}"
```

## Copy to a private registry
Log in to both registries. Copy with signature and attestations; a plain
`docker pull` and `docker push` drops them.

```sh
docker login ghcr.io
docker login registry.example.com
cosign copy -f "ghcr.io/koreograf/koreograf-ee@${DIGEST}" \
  registry.example.com/koreograf/koreograf-ee:0.1.0
```

`cosign copy` keeps the manifest list digest. Confirm the digest and run
`cosign verify` against
`registry.example.com/koreograf/koreograf-ee@sha256:<digest>` with the same
flags ([verify.md](verify.md)). Newer cosign suggests `oras copy -r`.

## Extend with a derived image
The final image has no package manager, `pip`, or compiler, and no `curl`,
`wget`, editors, or extra shells. Start from the digest-pinned release, switch
to `USER 0:0` only for install steps, and switch back to `USER 65532:65532`.

Add a collection with a `requirements.yml`:

```dockerfile
FROM ghcr.io/koreograf/koreograf-ee:<version>@sha256:<digest>
USER 0:0
COPY requirements.yml /tmp/requirements.yml
RUN /opt/venv/bin/ansible-galaxy collection install \
      -r /tmp/requirements.yml -p /usr/share/ansible/collections \
    && /opt/venv/bin/python -m compileall -q /usr/share/ansible/collections \
    && chown -R 0:0 /usr/share/ansible/collections \
    && chmod -R u+rwX,go+rX,go-w /usr/share/ansible/collections \
    && rm /tmp/requirements.yml
USER 65532:65532
```

Add Python packages a collection needs in a separate builder stage and copy
the result in; there is no `pip` or compiler in the final image. For a system
tool, build in a pinned Wolfi stage and copy it in:

```dockerfile
FROM cgr.dev/chainguard/wolfi-base:latest@sha256:<wolfi-digest> AS tool
RUN apk add --no-cache <tool-package>
FROM ghcr.io/koreograf/koreograf-ee:<version>@sha256:<digest>
USER 0:0
COPY --from=tool --chown=0:0 /usr/bin/<tool> /usr/local/bin/<tool>
RUN chmod 0755 /usr/local/bin/<tool>
USER 65532:65532
```

Copy shared libraries the tool needs from the same builder stage, or copy a
static binary with `COPY --chown=0:0`. Test the derived image as
`65532:65532` with a read-only root file system.

The scan workflow and nightly scan this repository's image only, not derived
images. Every added package, collection, or tool needs its own scan, and
derived images must be rebuilt for new releases or digests. See
[Vulnerability policy](vulnerabilities.md).

## Collection order
Koreograf puts the team cache first on `ANSIBLE_COLLECTIONS_PATH`, then the
image collections at `/usr/share/ansible/collections` (plus project
`ansible.cfg` paths). The cache wins when both have a collection. A project
`requirements.yml` installs into the team cache, so it can override a bundled
collection version. Roles are not baked. See
[Bundled collections](collections.md) and [contract.md](contract.md).

## Releases, tags, and security fixes
A release `0.1.0` publishes exactly two tags, `0.1.0` and `v0.1.0`, pointing
to the same manifest list digest. There is no `latest` tag; always deploy by
`@sha256:<digest>`. release-please opens the release pull request from
Conventional Commits. `fix:` commits, including Renovate updates of the base
image and dependencies, make a patch release; the release workflow builds,
scans, publishes both architectures, and signs the image. The scan must run
and pass; a skipped scan fails the release before anything is published.
A patch release is the normal way to get a security fix. See
[verify.md](verify.md) and [Vulnerability policy](vulnerabilities.md).

## Known limits
- Ansible EE only: no OpenTofu, no Shell EE, no `ansible-runner`.
- No Windows or Kerberos support.
- Supported `ansible-core` line: `2.21` (`>=2.21.0,<2.22`).
- No package manager, `pip`, or compiler; no `curl`, `wget`, editors, or extra
  shells ([contract.md](contract.md)).
