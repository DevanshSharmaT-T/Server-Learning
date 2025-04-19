# Debian 13 with systemd as PID 1 and Podman from the distribution. Lab image only:
# see docs/01-install.md. Same first lines in every setup of this section, so Docker builds them once.
FROM debian:13

ENV container=docker
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus dbus-user-session libpam-systemd procps \
      podman crun catatonit aardvark-dns nftables passt uidmap \
      ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*

# Units that need real hardware or a console: nothing to do in a container.
RUN systemctl mask \
      getty.target console-getty.service \
      systemd-udevd.service systemd-udevd-control.socket systemd-udevd-kernel.socket \
      systemd-firstboot.service systemd-remount-fs.service

# alice: an ordinary user for rootless Podman, with 65536 subordinate IDs.
# Her container storage is a volume (docker-compose.yml): the directory must exist
# and belong to her before it is mounted. The linger file is what
# "loginctl enable-linger alice" creates: her systemd user manager starts at boot.
RUN useradd --create-home --uid 1000 --shell /bin/bash alice \
 && (grep -qs '^alice:' /etc/subuid || echo 'alice:100000:65536' >> /etc/subuid) \
 && (grep -qs '^alice:' /etc/subgid || echo 'alice:100000:65536' >> /etc/subgid) \
 && mkdir -p /home/alice/.local/share/containers /home/alice/.config /var/lib/systemd/linger \
 && chown -R alice:alice /home/alice/.local /home/alice/.config \
 && touch /var/lib/systemd/linger/alice \
 && echo 'export XDG_RUNTIME_DIR=/run/user/1000' >> /home/alice/.bashrc

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]

# alice's Quadlet file and the site it serves. Both belong to her.
COPY --chown=alice:alice quadlet/ /home/alice/.config/containers/systemd/
COPY --chown=alice:alice site/ /home/alice/site/
# COPY creates the missing parent directories as root.
RUN chown -R alice:alice /home/alice/.config
# Clean image: no state from the build in /var/lib/systemd.
RUN rm -rf /var/lib/systemd/linger
