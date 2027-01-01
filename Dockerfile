# x-release-please-start-version
ARG VERSION=0.1.1
# x-release-please-end
ARG REVISION=unknown

FROM cgr.dev/chainguard/wolfi-base:latest@sha256:cfff18f50a493b2187d38f35387a4ba2c906ecbc9fc80c3434fdb526837ed063 AS builder

WORKDIR /tmp
COPY requirements.txt requirements.yml ./

# Pin every package this stage adds, including dependencies. The base
# digest does not freeze versions from the apk repository.
RUN apk add --no-cache \
      gdbm=1.26-r10 \
      libbz2-1=1.0.8-r31 \
      libexpat1=2.11.0-r0 \
      libffi=3.8.3-r0 \
      libstdc++=16.2.0-r5 \
      libuuid=2.42.4-r4 \
      mpdecimal=4.0.1-r7 \
      ncurses=6.6.20261219-r0 \
      ncurses-terminfo-base=6.6.20261219-r0 \
      py3-pip-wheel=26.3.1-r0 \
      py3.13-pip=26.3.1-r0 \
      py3.13-pip-base=26.3.1-r0 \
      py3.13-setuptools=84.2.1-r1 \
      python-3.13=3.13.18_git20261215-r0 \
      python-3.13-base=3.13.18_git20261215-r0 \
      readline=8.3-r4 \
      sqlite-libs=3.55.0-r0 \
      xz=5.8.5-r0 \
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

# Pin every package this stage adds, including dependencies. The base
# digest does not freeze versions from the apk repository.
RUN apk add --no-cache \
      bash=5.3-r15 \
      cyrus-sasl-heimdal-libs=2.1.28-r59 \
      gdbm=1.26-r10 \
      git=2.98.0-r1 \
      glibc-2.44-iconv-common=2.44-r39 \
      heimdal-libs=7.9.0-r0 \
      keyutils-libs=1.6.3-r42 \
      krb5-conf=1.0-r11 \
      krb5-libs=1.22.5-r0 \
      libacl1=2.4.0-r6 \
      libbz2-1=1.0.8-r31 \
      libcom_err=1.47.4-r6 \
      libcurl-openssl4=8.24.0-r0 \
      libedit=3.1-r21 \
      libexpat1=2.11.0-r0 \
      libffi=3.8.3-r0 \
      libidn2=2.3.8-r13 \
      libldap-2.7=2.7.2-r2 \
      liblz4-1=1.12.0-r0 \
      libnghttp2-14=1.72.0-r0 \
      libpcre2-8-0=10.50-r0 \
      libpsl=0.23.3-r5 \
      libselinux=3.12.1-r0 \
      libsepol=3.12.1-r0 \
      libstdc++=16.2.0-r5 \
      libunistring=1.5-r1 \
      libuuid=2.42.4-r4 \
      libverto=0.3.2-r12 \
      libzstd1=1.6.0-r0 \
      lmdb=0.9.35-r4 \
      mpdecimal=4.0.1-r7 \
      ncurses=6.6.20261219-r0 \
      ncurses-terminfo-base=6.6.20261219-r0 \
      nghttp3=1.20.0-r0 \
      ngtcp2=1.27.0-r0 \
      openssh-client=10.6_p2-r0 \
      popt=1.19-r14 \
      posix-libc-utils-2.44=2.44-r35 \
      posix-libc-utils-bin-2.44=2.44-r35 \
      py3-pip-wheel=26.3.1-r0 \
      python-3.13=3.13.18_git20261215-r0 \
      python-3.13-base=3.13.18_git20261215-r0 \
      readline=8.3-r4 \
      rsync=3.5.2-r2 \
      sqlite-libs=3.55.0-r0 \
      sshpass=1.10-r8 \
      xxhash-libs=0.8.4-r3 \
      xz=5.8.5-r0 \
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
