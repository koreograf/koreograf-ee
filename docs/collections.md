# Bundled Galaxy collections

The image ships a small set of Ansible Galaxy collections so a project can use
them without a `requirements.yml`. Collections are pinned to exact versions in
[`requirements.yml`](../requirements.yml).

## Collections

| Collection | Version | Reason |
| --- | --- | --- |
| `ansible.posix` | 2.2.2 | Used by the Koreograf demo (`examples/demo/requirements.yml` in koreograf/koreograf) and by the koreograf/koreograf issue 954 reproduction (`ansible.posix.sysctl`). |
| `community.general` | 14.1.0 | Broad set of community modules and filters used by team playbooks, such as `community.general.json_query` and `community.general.htpasswd`. Also listed in the `lablabs.rke2` role requirements. |
| `community.library_inventory_filtering_v1` | 1.1.5 | Collection dependency of `community.general` (`>=1.0.0`); pinned here so the installed set matches the requirements file. |
| `kubernetes.core` | 7.0.0 | Kubernetes and Helm modules (`k8s`, `helm`, `k8s_info`, and related modules). |
| `ansible.utils` | 6.1.1 | Network address tests and filters, IP validation, and data validation plugins. Also listed in the `lablabs.rke2` role requirements. |
| `community.crypto` | 3.6.1 | TLS and certificate modules (`x509_certificate`, `openssl_*`, `acme_*`). |

All versions were checked against the Galaxy API on 2026-12-15 as the newest
release compatible with the image's `ansible-core` 2.21 line: their
`requires_ansible` values are `>=2.16.0` (`ansible.posix`), `>=2.19.0`
(`community.general`), `>=2.9.10` (`community.library_inventory_filtering_v1`),
`>=2.16.0` (`kubernetes.core`), `>=2.16.0` (`ansible.utils`), and `>=2.17.0`
(`community.crypto`). The demo pins `ansible.posix` 1.6.2 only because it ran on
Debian's older `ansible-core` 2.14; 2.2.2 is the current compatible release.

### Dropped: `netbox.netbox`

`netbox.netbox` is not installed. Koreograf reads NetBox itself on the
controller for its inventory integration, and no playbook in the demo needs the
collection. There is no project requirement to bake it into the image, so
projects that use the collection add it to their own `requirements.yml`.

### Roles are not baked

Roles are installed per project from the team cache or project requirements,
not baked into this image. The `lablabs.rke2` role was inspected at
`https://raw.githubusercontent.com/lablabs/ansible-role-rke2/master/meta/main.yml`
and `requirements.yml`: `meta/main.yml` has `dependencies: []` and
`requirements.yml` lists only the collections `community.general` and
`ansible.utils`. Those collections are already included for their own reasons;
the role itself is not installed in the image.

## Python dependencies

Packages required by the bundled collections are listed in
[`requirements.in`](../requirements.in) and pinned with hashes in
[`requirements.txt`](../requirements.txt):

| Collection | Source | Packages |
| --- | --- | --- |
| `kubernetes.core` | `requirements.txt` in collection 7.0.0 | `kubernetes>=24.2.0`, `requests-oauthlib`, `jsonpatch` |
| `ansible.utils` | `requirements.txt` in collection 6.1.1 | `jsonschema`, `textfsm`, `ttp`, `xmltodict`, `netaddr>=0.10.1` |
| `community.crypto` | `meta/ee-requirements.txt` in collection 3.6.1 | `PyYAML` (already required by `ansible-core`) |
| `community.general` | `json_query` filter and `htpasswd` module requirements docs in collection 14.1.0 | `jmespath`, `passlib>=1.6` |
| `ansible.posix` | `requirements.txt` in collection 2.2.2 | none |

`pynetbox` is not added because `netbox.netbox`, the collection that needs it,
is dropped. Other optional libraries from `community.general`'s tests are not
added; only the two libraries used by the documented modules and filters above
are included.

`ansible-core>=2.21.0,<2.22` stays in `requirements.in`. Re-lock after changing
it with:

```sh
uv pip compile --generate-hashes --python-version 3.13 requirements.in -o requirements.txt
```

The builder installs the lock with
`pip install --require-hashes --no-deps --no-cache-dir`, runs `pip check`, and
removes `pip` before the final stage copies `/opt/venv`.

## Build and runtime details

- The builder runs
  `/opt/venv/bin/ansible-galaxy collection install -r requirements.yml -p /usr/share/ansible/collections`.
  The final stage copies `/usr/share/ansible/collections` from the builder.
- Collection and Python package files are owned by `root` and are not writable
  by the job user (`chmod -R u+rwX,go+rX,go-w`). Symlinks in the collection
  tarballs are replaced with copies during the build so every entry is a
  regular file or directory with no group or other write bits. The image works
  with any uid.
- Python bytecode is compiled at build time with
  `python -m compileall -q /opt/venv/lib /usr/share/ansible/collections`, so a
  read-only root file system works without bytecode write warnings.
- `ansible-config dump` lists `/usr/share/ansible/collections` in
  `COLLECTIONS_PATHS`. No `ansible.cfg` or `ANSIBLE_*` environment variable is
  added.
- The team cache at `/cache` comes before the image path on
  `ANSIBLE_COLLECTIONS_PATH`. A collection in `/cache/ansible_collections` of a
  different version wins over the image copy. A project `requirements.yml`
  installed into the cache can also override a bundled collection version.

## Updating a collection

Check the current official Galaxy release and its `requires_ansible` value
against the image's `ansible-core` line, then update the exact version in
`requirements.yml`. If the new version changes its Python requirements, update
`requirements.in`, inspect the collection tarball requirements, and re-lock
`requirements.txt` with the command above. Rebuild and verify that
`ansible-galaxy collection list` matches `requirements.yml` exactly.
