FROM jenkins/jenkins:lts-jdk21

# Skip the setup wizard: casc/jenkins.yaml creates the admin user instead.
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
ENV CASC_JENKINS_CONFIG=/var/jenkins_conf/jenkins.yaml

COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

# Docker CLI only (static binary). The daemon is the separate `docker` service.
COPY --from=docker:29-cli /usr/local/bin/docker /usr/local/bin/docker
RUN jenkins-plugin-cli --plugins docker-workflow
