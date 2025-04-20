# Resources

Deep links on docs.podman.io follow the latest release. For the version on a machine, the man pages are always right: `man podman-run`, `man podman-systemd.unit`, `man containers-registries.conf`.

## Official documentation

- [Podman documentation](https://docs.podman.io/): commands, tutorials, man pages
- [podman-systemd.unit (Quadlet)](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html): every Quadlet key
- [podman-run](https://docs.podman.io/en/latest/markdown/podman-run.1.html), [podman-auto-update](https://docs.podman.io/en/latest/markdown/podman-auto-update.1.html), [podman-kube-play](https://docs.podman.io/en/latest/markdown/podman-kube-play.1.html), [podman-unshare](https://docs.podman.io/en/latest/markdown/podman-unshare.1.html)
- [Basic networking tutorial](https://github.com/containers/podman/blob/main/docs/tutorials/basic_networking.md)
- [Rootless tutorial](https://github.com/containers/podman/blob/main/docs/tutorials/rootless_tutorial.md) and [rootless limitations](https://github.com/containers/podman/blob/main/rootless.md)
- [containers-registries.conf(5)](https://github.com/containers/image/blob/main/docs/containers-registries.conf.5.md): short names, aliases, mirrors
- [containers.conf(5)](https://github.com/containers/common/blob/main/docs/containers.conf.5.md)

## Source and release notes

- [containers/podman](https://github.com/containers/podman), [RELEASE_NOTES.md](https://github.com/containers/podman/blob/main/RELEASE_NOTES.md)
- [netavark](https://github.com/containers/netavark), [aardvark-dns](https://github.com/containers/aardvark-dns), [conmon](https://github.com/containers/conmon), [crun](https://github.com/containers/crun)
- [passt / pasta](https://passt.top/passt/about/)
- [podlet](https://github.com/containers/podlet): Quadlet files from `docker run` and Compose files

## Distribution documentation

- [Debian: podman package](https://packages.debian.org/trixie/podman) and its `README.Debian` (`/usr/share/doc/podman/`)
- [Red Hat: Building, running, and managing containers](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/building_running_and_managing_containers/)
- [Arch Wiki: Podman](https://wiki.archlinux.org/title/Podman)

## Articles

- [Dan Walsh and Urvashi Mohnani: How to use Podman inside of a container](https://www.redhat.com/en/blog/podman-inside-container): the setup this section is based on
- [Red Hat blog: Make systemd better for Podman with Quadlet](https://www.redhat.com/en/blog/quadlet-podman)
- [Red Hat blog: How to use auto-updates and rollbacks in Podman](https://www.redhat.com/en/blog/podman-auto-updates-rollbacks)

## Related sections

- [Docker](../docker/): images, containers, Compose
- [systemd](../systemd/): units, journal, timers; everything Quadlet generates
