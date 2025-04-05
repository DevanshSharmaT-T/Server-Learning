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

# The "package": unit in /usr/lib/systemd/system, as apt would install it.
COPY --chmod=755 bin/greeter.sh /usr/local/bin/greeter.sh
COPY vendor/greeter.service /usr/lib/systemd/system/greeter.service
RUN systemctl enable greeter.service

# Your changes: drop-ins in /etc, never edits of the package's file.
COPY overrides/ /etc/systemd/system/greeter.service.d/
