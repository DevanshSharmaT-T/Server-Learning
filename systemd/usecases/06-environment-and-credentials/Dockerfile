# Debian with systemd as PID 1. Lab image only: see docs/01-install.md.
FROM debian:13

ENV container=docker
RUN apt-get update \
 && apt-get install -y --no-install-recommends systemd systemd-sysv dbus procps \
 && rm -rf /var/lib/apt/lists/*

# Units that need real hardware or a console: nothing to do in a container.
RUN systemctl mask \
      getty.target console-getty.service \
      systemd-udevd.service systemd-udevd-control.socket systemd-udevd-kernel.socket \
      systemd-firstboot.service systemd-remount-fs.service

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]

COPY --chmod=644 etc/api.env /etc/default/api
# The secret: readable by root only. The service reads a copy that systemd
# places in its own credentials directory.
RUN mkdir -p -m 700 /etc/credstore
COPY --chmod=600 etc/db-password /etc/credstore/db-password
COPY --chmod=755 bin/api.sh /usr/local/bin/api.sh
COPY units/api.service /etc/systemd/system/api.service
RUN systemctl enable api.service
