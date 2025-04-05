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

COPY --chmod=755 bin/hello.sh /usr/local/bin/hello.sh
COPY units/hello.service /etc/systemd/system/hello.service
# Same as "systemctl enable hello" on a running system: creates the
# multi-user.target.wants/ symlink. Works at build time, no systemd needed.
RUN systemctl enable hello.service
