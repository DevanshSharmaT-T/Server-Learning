# Resources

Deep links on systemd.io and freedesktop.org move from time to time. The man pages are always on the machine: `man systemd.service`.

## Man pages (the reference)

- [systemd.unit](https://www.freedesktop.org/software/systemd/man/latest/systemd.unit.html): `[Unit]`, `[Install]`, search paths, drop-ins
- [systemd.service](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html): `Type=`, `ExecStart=`, `Restart=`
- [systemd.exec](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html): user, environment, credentials, sandboxing
- [systemd.timer](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html)
- [systemd.time](https://www.freedesktop.org/software/systemd/man/latest/systemd.time.html): `OnCalendar=` syntax
- [systemd.kill](https://www.freedesktop.org/software/systemd/man/latest/systemd.kill.html): `KillMode=`, `KillSignal=`
- [systemd.resource-control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html): `MemoryMax=`, `CPUQuota=`, `IPAddressDeny=`
- [systemctl](https://www.freedesktop.org/software/systemd/man/latest/systemctl.html), [journalctl](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html), [systemd-analyze](https://www.freedesktop.org/software/systemd/man/latest/systemd-analyze.html)
- [journald.conf](https://www.freedesktop.org/software/systemd/man/latest/journald.conf.html)
- [systemd.directives](https://www.freedesktop.org/software/systemd/man/latest/systemd.directives.html): index of every option and the page it is on

## Guides on systemd.io

- [Credentials](https://systemd.io/CREDENTIALS/)
- [Container interface](https://systemd.io/CONTAINER_INTERFACE/): what systemd expects when it runs in a container
- [Users, groups, UIDs](https://systemd.io/UIDS-GIDS/): dynamic users and uid ranges

## Distribution documentation

- [Arch Wiki: systemd](https://wiki.archlinux.org/title/Systemd), [systemd/Timers](https://wiki.archlinux.org/title/Systemd/Timers), [systemd/Journal](https://wiki.archlinux.org/title/Systemd/Journal): practical and up to date, useful on any distribution
- [Red Hat: Managing systemd](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_basic_system_settings/managing-systemd_configuring-basic-system-settings)
- [Debian Wiki: systemd](https://wiki.debian.org/systemd)

## Background

- [Lennart Poettering: Rethinking PID 1](https://0pointer.de/blog/projects/systemd.html): the original design article (2010)
- [systemd for Administrators](https://www.freedesktop.org/wiki/Software/systemd/) blog series, linked from the project wiki
- [systemd on GitHub](https://github.com/systemd/systemd): source, issues, `NEWS` file with every version's changes

## Release information

- `systemctl --version` shows the version on a machine; options in the man pages are marked "Added in version N".
- [NEWS](https://github.com/systemd/systemd/blob/main/NEWS): changes per release
