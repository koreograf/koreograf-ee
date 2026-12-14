# Execution environment contract

This image is the Ansible execution environment (EE) for Koreograf. It must
work with how Koreograf invokes and mounts an EE container.

## Sources checked

All facts were checked against koreograf/koreograf at commit
`e1a631a0da15d057f8c3116b7f13f9f770f5e89c` (2026-12-14, 23 commits after
release tag `v0.1.0-alpha.20`): `src/wrapper.sh`, `src/runner.rs` (function
`container_argv` and related helpers), `src/ansible_events.py`,
`src/ansible_events.rs`, `docs/jobs.md`, and `docs/installation.md`.

## How Koreograf starts the image

- Invocation: Koreograf does not use the image entrypoint. It runs
  `docker run --rm --entrypoint sh --user <uid>:<gid> --security-opt no-new-privileges --cap-drop ALL -w /runner/project IMAGE /runner/work/wrapper.sh`
  (`src/runner.rs` `container_argv`).
- User: the uid and gid are the owner of the job directory. They can be any
  number. A rootless Docker or Podman daemon uses `0:0`. The uid is often
  missing from `/etc/passwd`; Koreograf then reads `/etc/passwd` with `cat`
  in the image, adds the uid, and mounts that copy read-only over
  `/etc/passwd` (`src/runner.rs`, `docs/jobs.md`).
- Mounts: `/runner/project` read-only; `/runner/work` read and write, and it
  is `HOME`; the team cache under `/cache` read and write, with Galaxy
  collections and roles at `/cache/collections` and `/cache/roles`
  (`src/runner.rs`, `docs/jobs.md`).
- Environment: Koreograf sets only `LANG`, `HOME`, the `KOREOGRAF_*`
  variables, and the CA bundle variables `SSL_CERT_FILE`,
  `REQUESTS_CA_BUNDLE`, `GIT_SSL_CAINFO`, and `CURL_CA_BUNDLE`. It does not
  set `PATH` in the container. The image `ENV PATH` must hold every tool
  (`src/runner.rs` `base_env` and `job_ca_env`, `docs/jobs.md`).

## Users and paths

- Default user is `USER 65532:65532` (Wolfi `nonroot`, fixed numeric uid and
  gid). The image defines no `ENTRYPOINT` (Koreograf replaces it with `sh`);
  `CMD` is `["sh"]`.
- `/etc/passwd`, `/etc/group`, and `/etc/nsswitch.conf` are mode `0644`.
  `nsswitch.conf` uses `passwd: files` and `group: files`, so `getent passwd`
  and `getent group` read the files; a missing uid returns nonzero. The image
  ships only the base entries. Adding the job uid to `/etc/passwd` is
  Koreograf's job: it reads this world-readable file with `cat` and mounts
  its patched copy.
- `/tmp` exists with mode `1777`.
- Ansible, Git, and SSH (with Koreograf's patched `/etc/passwd` for the job
  uid) start with any uid (including `0:0` on a rootless daemon),
  `--cap-drop ALL`, `--security-opt no-new-privileges`, and a read-only root
  file system. They write only to `HOME` (`/runner/work`), `/cache`, and
  `/tmp`. The image sets `HOME=/tmp` when the caller omits it (for example in
  the reproduction command); Koreograf sets `HOME` itself.
- Python bytecode is compiled at build time, so
  `PYTHONDONTWRITEBYTECODE` is not needed under a read-only root.
- The image has no setuid or setgid file.

Reproduction (also run with `--user 0:0` for rootless daemons; SSH needs the
job uid's `/etc/passwd` entry, which Koreograf mounts):

```sh
docker run --rm --user 12345:12345 --cap-drop ALL --security-opt no-new-privileges --read-only --tmpfs /tmp --entrypoint sh IMAGE -c 'ansible --version && ansible-config dump >/dev/null && ssh -V'
```

## Wrapper behaviour

- The wrapper calls `ansible-playbook`, `ansible-galaxy`, and
  `ansible-config dump`. It reads `COLLECTIONS_PATHS` and
  `DEFAULT_CALLBACK_PLUGIN_PATH` from the dump (`src/wrapper.sh`).
- The team cache comes first on the collection path, followed by the image
  collections. The default image path is `/usr/share/ansible/collections`
  (koreograf/koreograf issue 954, fix commit `4e20d3e`; `src/wrapper.sh`).
- The wrapper uses `sh`, `cat`, `awk`, `sed`, `grep`, `find`, `sort`,
  `head`, `tail`, `tr`, `basename`, `mkdir`, `rm`, `cp`, and `chmod`. It uses
  `flock` and `getent` when they exist. It uses `git` for Git sources of
  collections and roles, and `ssh` for the Ansible SSH connection and for Git
  over SSH (`src/wrapper.sh`, `docs/jobs.md`, `docs/installation.md`).
- The callback plugin source `src/ansible_events.py` needs only the
  `ansible` Python package (it imports
  `ansible.plugins.callback.CallbackBase`). Koreograf writes it into
  `/runner/work/callback_plugins` at each Ansible job as
  `koreograf_events.py` (`src/ansible_events.py`, `src/ansible_events.rs`,
  `docs/jobs.md`).
- Koreograf has one default execution environment for each tool: Ansible,
  OpenTofu, and Shell. This image is the Ansible EE only (`docs/jobs.md`,
  `docs/installation.md`).

## Required binaries

| Binary | Needed by | Purpose |
| --- | --- | --- |
| `ansible-playbook` | Ansible (called by wrapper) | Run the project playbook |
| `ansible-galaxy` | Ansible (called by wrapper) | Install collections and roles from `requirements.yml` |
| `ansible-config` | Ansible (called by wrapper) | `dump` for collection and callback paths |
| `sh` | Wrapper and Koreograf | Entrypoint `sh`, wrapper, generated helpers |
| `cat` | Wrapper and Koreograf | Write helper files; Koreograf reads `/etc/passwd` |
| `awk` | Wrapper | Parse `requirements.yml` and `/etc/passwd` |
| `sed` | Wrapper | Parse `ansible-config dump` and role metadata |
| `grep` | Wrapper | Detect roles and configuration blocks |
| `find` | Wrapper | List cached collections and files |
| `sort` | Wrapper | Sort collection listings |
| `head` | Wrapper | Take the first matching line |
| `tail` | Wrapper | Check the last byte of `/etc/passwd` |
| `tr` | Wrapper | Strip quotes and whitespace |
| `basename` | Wrapper | Derive role directory names |
| `mkdir` | Wrapper | Create cache and work directories |
| `rm` | Wrapper | Remove temporary Git auth files |
| `cp` | Wrapper | Copy files in wrapper helper paths |
| `chmod` | Wrapper | Set mode `0700` on generated helpers |
| `flock` | Wrapper (optional, when present) | Lock the Galaxy cache |
| `getent` | Wrapper (optional, when present) | Check whether the uid is in `/etc/passwd` |
| `git` | Ansible and Galaxy (Git sources) | Fetch Git-sourced collections and roles |
| `ssh` | Ansible and Git | Ansible SSH connections and Git over SSH |
| `rsync` | `ansible.posix.synchronize` | Run `rsync` on the controller for `synchronize` tasks |
| `sshpass` | Ansible SSH connection | Read the connection password from `ANSIBLE_CONNECTION_PASSWORD_FILE` |

## Supported `ansible-core` line

Koreograf seeds `ghcr.io/ansible-community/community-ee-base` with
`ansible-core` 2.21 today (`docs/installation.md`). This image starts with
the 2.21 line, `ansible-core>=2.21.0,<2.22` (issue #4), because it matches
the current seeded base line. Koreograf maintainers decide when the
supported line changes. Current team EEs pin `>=2.20.0,<2.21` and need
alignment and an upgrade to 2.21.

## Non-goals

- `ansible-runner`: Koreograf invokes the wrapper and `ansible-playbook`
  directly; it does not use `ansible-runner` today.
- Receptor: Koreograf starts containers directly through Docker or Podman;
  it does not use Receptor today.
- OpenTofu: Koreograf has a separate OpenTofu EE for that tool; this image
  is Ansible only.
- Shell tool EE: Koreograf has a separate Shell EE for that tool; this image
  is Ansible only.
- Windows or Kerberos support: Koreograf does not use them today.

## Image must not hold

The image must not hold a package manager, a compiler, `pip`, or
`ansible-runner`. Contract tests in later issue #8 enforce this list.

## Refresh procedure

When koreograf/koreograf changes `src/wrapper.sh`, compare the new release
tag or commit with the recorded commit above using
`git show <ref>:src/wrapper.sh` (and `src/runner.rs`, `src/ansible_events.py`,
`docs/jobs.md`, `docs/installation.md`), update the recorded commit and any
changed facts and sources in this file.
