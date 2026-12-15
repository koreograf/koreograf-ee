# Contributing

Issues and pull requests are welcome. Read `SECURITY.md` before sending anything that might be a vulnerability.

## Commits

Write commit messages in English. Use Conventional Commits. Keep the subject and each body line within 72 characters. CI lints the commits of a pull request with commitlint.

Work on a branch from the latest `origin/main` (`feat/…`, `fix/…`, `docs/…`, `chore/…`, lowercase, hyphens), and open a pull request that references the issue. Do not commit or push directly to `main`. Use a squash merge only when the checks are green. The pull request title becomes the squash commit, so it must follow Conventional Commits as well. The `title` check requires a lowercase subject without a final period and at most 72 characters. Delete the branch after the merge.

Do not use `git add -A`. Do not commit secrets or build output.

## Releases

release-please reads the Conventional Commits on `main` and opens one release pull request. Merging that pull request creates the `v<version>` tag and calls the release workflow, which publishes and signs the image. Do not edit versions by hand and do not push release tags.

Commit types determine the next version:

- `fix:` (and `perf:`) makes a patch release.
- `feat:` makes a minor release.
- A breaking change, written `feat!:` or with a `BREAKING CHANGE:` footer, makes a major release. It needs a maintainer decision; never merge a pull request labeled `needs-human` for a breaking change without maintainer approval.
- `docs:`, `chore:`, `ci:`, `test:`, `refactor:`, and `style:` do not make a release.

The pull request title becomes the squash commit and is checked by the `title` workflow and by commitlint. The first release is `0.1.0`. See [docs/verify.md](docs/verify.md) for checking a published image.

## Checks

This repository holds only the execution environment image. It does not run the Cargo or Node application checks of Koreograf.

Run the pre-commit hooks before you push:

```bash
pre-commit run --all-files
```

The project checks are Hadolint, Shellcheck, actionlint, pre-commit, and the contract tests once they exist. See `.pre-commit-config.yaml` for the hooks.
