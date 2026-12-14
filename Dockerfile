ARG VERSION=0.0.0
ARG REVISION=unknown

FROM cgr.dev/chainguard/wolfi-base:latest@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063 AS builder

COPY requirements.txt /tmp/requirements.txt

# hadolint ignore=DL3018 # Wolfi package versions follow the pinned base digest
RUN apk add --no-cache python-3.13 py3.13-pip \
    && python3.13 -m venv /opt/venv \
    && /opt/venv/bin/pip install --require-hashes --no-deps --no-cache-dir -r /tmp/requirements.txt \
    && /opt/venv/bin/pip check \
    && /opt/venv/bin/pip uninstall -y pip \
    && find /opt/venv -name ansible.cfg -delete \
    && rm -f /tmp/requirements.txt

FROM cgr.dev/chainguard/wolfi-base:latest@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063 AS final

ARG VERSION
ARG REVISION

LABEL org.opencontainers.image.title="koreograf-ee" \
      org.opencontainers.image.description="Ansible execution environment for Koreograf with locked ansible-core" \
      org.opencontainers.image.source="https://github.com/koreograf/koreograf-ee" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.licenses="MIT"

# hadolint ignore=DL3018 # Wolfi package versions follow the pinned base digest
RUN apk add --no-cache python-3.13 git openssh-client rsync sshpass posix-libc-utils \
    && sed -i 's#:/bin/ash$#:/bin/sh#' /etc/passwd \
    && rm -f /usr/bin/bash /usr/bin/ash /usr/bin/curl /usr/bin/dash /usr/bin/ed \
              /usr/bin/less /usr/bin/more /usr/bin/vi /usr/bin/wget /usr/bin/zsh \
    && ln -sf /bin/busybox /usr/bin/sh \
    && rm -rf /usr/share/python-wheels \
              /usr/share/apk /usr/share/doc/apk /usr/lib/apk \
              /usr/lib/python3.13/ensurepip \
              /usr/bin/apk /sbin/apk /usr/lib/libapk.so* \
              /etc/apk /etc/apko.json /lib/apk /var/lib/apk /var/cache/apk \
              /var/lib/db/sbom/py3-pip-wheel-* /var/lib/db/sbom/apk-tools-* \
    && find / -xdev -perm /6000 -exec chmod ug-s {} +

COPY --from=builder /opt/venv /opt/venv

ENV PATH="/opt/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
