# Contributing

Issues and pull requests are welcome. Read `SECURITY.md` before sending anything that might be a vulnerability.

## Commits

Write commit messages in English. Use Conventional Commits. Keep the subject and each body line within 72 characters.

Work on a branch from the latest `origin/main` (`feat/…`, `fix/…`, `docs/…`, `chore/…`, lowercase, hyphens), and open a pull request that references the issue. Do not commit or push directly to `main`. Use a squash merge only when the checks are green. The pull request title becomes the squash commit, so it must follow Conventional Commits as well. Delete the branch after the merge.

Do not use `git add -A`. Do not commit secrets or build output.

## Checks

This repository holds only the execution environment image. It does not run the Cargo or Node application checks of Koreograf.

Run the pre-commit hooks before you push:

```bash
pre-commit run --all-files
```

The project checks are Hadolint, Shellcheck, actionlint, pre-commit, and the contract tests once they exist. See `.pre-commit-config.yaml` for the hooks.
