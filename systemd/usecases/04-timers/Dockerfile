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

COPY --chmod=755 bin/backup.sh /usr/local/bin/backup.sh
COPY units/backup.service units/backup.timer /etc/systemd/system/
# Enable the timer, not the service: the timer starts the service.
RUN systemctl enable backup.timer
