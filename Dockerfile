# x-release-please-start-version
ARG VERSION=0.1.0
# x-release-please-end
ARG REVISION=unknown

FROM cgr.dev/chainguard/wolfi-base:latest@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063 AS builder

WORKDIR /tmp
COPY requirements.txt requirements.yml ./

# hadolint ignore=DL3018 # Wolfi package versions follow the pinned base digest
RUN apk add --no-cache python-3.13 py3.13-pip \
    && python3.13 -m venv /opt/venv \
    && /opt/venv/bin/pip install --require-hashes --no-deps --no-cache-dir -r requirements.txt \
    && /opt/venv/bin/pip check \
    && /opt/venv/bin/pip uninstall -y pip \
    && /opt/venv/bin/ansible-galaxy collection install -r requirements.yml -p /usr/share/ansible/collections \
    && find /usr/share/ansible/collections -type l -exec sh -c 'for l; do t=$(readlink "$l"); rm "$l"; cp -p "$(dirname "$l")/$t" "$l"; done' sh {} + \
    && chown -R root:root /usr/share/ansible/collections \
    && chmod -R u+rwX,go+rX,go-w /usr/share/ansible/collections \
    && /opt/venv/bin/python -m compileall -q /opt/venv/lib /usr/share/ansible/collections \
    && chmod -R u+rwX,go+rX,go-w /opt/venv /usr/share/ansible/collections \
    && find /opt/venv -name ansible.cfg -delete \
    && rm -f requirements.txt requirements.yml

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
    && sed -i -e 's/^passwd:.*/passwd: files/' -e 's/^group:.*/group: files/' /etc/nsswitch.conf \
    && chmod 0644 /etc/passwd /etc/group /etc/nsswitch.conf \
    && mkdir -p /tmp \
    && chmod 1777 /tmp \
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

COPY --from=builder --chown=0:0 /opt/venv /opt/venv
COPY --from=builder --chown=0:0 /usr/share/ansible/collections /usr/share/ansible/collections

ENV PATH="/opt/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
ENV HOME="/tmp"

USER 65532:65532
ENTRYPOINT []
CMD ["sh"]
