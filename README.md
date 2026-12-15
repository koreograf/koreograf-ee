# koreograf-ee

An Ansible execution environment (EE) image for [Koreograf](https://github.com/koreograf/koreograf).

AWX development has stalled. Koreograf needs an EE that fits its job runner, and a small image keeps the attack surface small.

Current image version: 0.1.0. <!-- x-release-please-version -->

## Install

```bash
docker pull ghcr.io/koreograf/koreograf-ee:vX.Y.Z
```

Replace `vX.Y.Z` with the release tag you want to run. Set the image in Koreograf under Settings, Jobs.

## Documentation

- [Usage](docs/usage.md): Koreograf setup, private mirrors, derived images, and limits.
- See [docs/](docs/) for all other details.
