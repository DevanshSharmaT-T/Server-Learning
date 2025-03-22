# Install

## Docker (used in this repo)

```sh
docker pull jenkins/jenkins:lts-jdk21
```

| Tag | Meaning |
| --- | --- |
| `jenkins/jenkins:lts-jdk21` | Latest **LTS** (long-term support) release, Java 21, Debian base. Used here |
| `jenkins/jenkins:lts-jdk25` | Same LTS release on Java 25 |
| `jenkins/jenkins:2.x.y-lts-jdk21` | Pinned exact LTS version: use in production so upgrades are deliberate |
| `jenkins/jenkins:jdk21` / `latest` | **Weekly** release: new features every week, less tested |

Jenkins ships two release lines. **Weekly** releases come out every week. Every 12 weeks or so one weekly is picked as the base of a new **LTS** line, which then gets a few bug-fix and security releases. Production servers run LTS. The floating tags (`lts-jdk21`, `latest`) move to new versions over time; pin the full version when you need repeatable builds.

Things the official image does for you:

| Behaviour | Why it matters |
| --- | --- |
| `JENKINS_HOME` is `/var/jenkins_home`, declared as a `VOLUME` | All configuration, jobs, build history and plugins live there. Give it a **named volume** or you lose everything when the container is removed |
| Jenkins runs as user `jenkins` (uid 1000), not root | A **bind mount** for `/var/jenkins_home` must be writable by uid 1000 (see [Troubleshooting](05-troubleshooting.md), "Wrong volume permissions"). Named volumes get the right owner automatically |
| Port **8080**: web UI and REST API | Published on the host in every usecase |
| Port **50000**: inbound (JNLP / TCP) agents | Only needed when agents connect **to** the controller over TCP. SSH agents and Docker agents do not use it, so this repo never publishes it |
| Files in `/usr/share/jenkins/ref/` are copied into `JENKINS_HOME` on start | This is how `plugins.txt` and preinstalled plugins in a custom image reach the volume |
| `jenkins-plugin-cli` is included | Installs plugins at image build time ([Config anatomy](03-config-anatomy.md#pluginstxt-and-jenkins-plugin-cli)) |

### First start and unlocking

On the very first start, with an empty `JENKINS_HOME`, Jenkins generates a random admin password and prints it in the log, between two lines of asterisks. It is also stored in a file:

```sh
docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Open http://localhost:8080 and paste it on the **Unlock Jenkins** page. The **setup wizard** then offers:

1. **Install suggested plugins**: Git, Pipeline, credentials, a few UI plugins. Good for a first look ([usecase 01](../usecases/01-first-jenkins/)).
2. **Select plugins to install**: pick your own list.
3. **Create First Admin User**: after this, `initialAdminPassword` is deleted.
4. **Instance Configuration**: the Jenkins URL that links in emails and API responses use.

The wizard runs only once. From [usecase 02](../usecases/02-configuration-as-code/) on, the wizard is switched off with `-Djenkins.install.runSetupWizard=false` and Configuration as Code creates the admin user and installs the plugins instead.

### Minimal compose file

```yaml
services:
  jenkins:
    image: jenkins/jenkins:lts-jdk21
    ports:
      - "8080:8080"
    volumes:
      - jenkins_home:/var/jenkins_home

volumes:
  jenkins_home:
```

### Custom image

Real setups build their own image on top of the official one, with plugins baked in:

```Dockerfile
FROM jenkins/jenkins:lts-jdk21
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
```

Usecases 02-06 and labs 01-04 share one such `Dockerfile` and `plugins.txt`, byte for byte, so Docker downloads the plugins only once and reuses the layer everywhere.

## Native install (for reference)

Jenkins needs a supported Java runtime. Java 21 works with current LTS releases; older Java versions are dropped over time, so check the [Java support policy](https://www.jenkins.io/doc/book/platform-information/support-policy-java/) before installing or upgrading.

### Debian / Ubuntu

The official package repository is described on <https://www.jenkins.io/doc/book/installing/linux/>. It adds a signing key and an apt source, then:

```sh
sudo apt update
sudo apt install fontconfig openjdk-21-jre
sudo apt install jenkins
sudo systemctl enable --now jenkins
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

The package runs Jenkins as a systemd service, user `jenkins`, `JENKINS_HOME=/var/lib/jenkins`, on port 8080. Overrides go in `systemctl edit jenkins` (for example `Environment="JENKINS_PORT=8081"`).

### RHEL / Fedora

Same idea with the yum/dnf repository from the same page, then `sudo dnf install jenkins`.

### Generic: the WAR file

Jenkins is a single `jenkins.war` file that contains its own web server:

```sh
java -jar jenkins.war --httpPort=8080
```

`JENKINS_HOME` defaults to `~/.jenkins`. Useful for a quick look on any machine with Java; use a package or the container for anything long-lived.

## Verify the install

```sh
curl -sI http://localhost:8080/login | grep -i '^x-jenkins:'     # X-Jenkins: 2.x.y
docker compose logs jenkins | grep -i 'fully up and running'
```

The `X-Jenkins` response header carries the version on every page. In the UI the version is in the bottom right corner and under **Manage Jenkins** > **About Jenkins**.

## Sizing

| Resource | Learning | Small team |
| --- | --- | --- |
| RAM for the controller | 1-2 GB | 4 GB+ (heap via `JENKINS_JAVA_OPTS=-Xmx2g`) |
| Disk for `JENKINS_HOME` | 1-2 GB | 50 GB+, grows with build history and artifacts |
| CPU | 1-2 cores | Builds should run on **agents**, not on the controller |

Build history, artifacts and workspaces grow without limit unless you discard old builds ([Operations](04-operations.md#disk-usage-and-build-discarders)).
