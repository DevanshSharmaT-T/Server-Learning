# Resources

Deep links on jenkins.io and GitHub move from time to time. If one is broken, search the page title on <https://www.jenkins.io/doc/>.

## Official documentation

- [Jenkins User Handbook](https://www.jenkins.io/doc/book/): the main documentation
- [Pipeline syntax](https://www.jenkins.io/doc/book/pipeline/syntax/): every declarative directive
- [Pipeline steps reference](https://www.jenkins.io/doc/pipeline/steps/): every step, by plugin
- [Using a Jenkinsfile](https://www.jenkins.io/doc/book/pipeline/jenkinsfile/): quoting, credentials, environment, parallel
- [Installing Jenkins with Docker](https://www.jenkins.io/doc/book/installing/docker/): the dind + TLS setup used in usecase 07
- [Installing Jenkins on Linux](https://www.jenkins.io/doc/book/installing/linux/): package repositories
- [Managing nodes](https://www.jenkins.io/doc/book/managing/nodes/): agents, labels, executors
- [Using credentials](https://www.jenkins.io/doc/book/using/using-credentials/)
- [CSRF protection](https://www.jenkins.io/doc/book/security/csrf-protection/): crumbs and API tokens
- [Remote access API](https://www.jenkins.io/doc/book/using/remote-access-api/): REST API, `tree`, `depth`
- [In-process Script Approval](https://www.jenkins.io/doc/book/managing/script-approval/): the Groovy sandbox
- [Controller isolation](https://www.jenkins.io/doc/book/security/controller-isolation/): why builds should not run on the controller
- [System properties](https://www.jenkins.io/doc/book/managing/system-properties/)
- [Jenkins CLI](https://www.jenkins.io/doc/book/managing/cli/)

## Releases and upgrades

- [LTS changelog](https://www.jenkins.io/changelog-stable/)
- [LTS upgrade guide](https://www.jenkins.io/doc/upgrade-guide/): read before crossing an LTS line
- [Security advisories](https://www.jenkins.io/security/advisories/)
- [Java support policy](https://www.jenkins.io/doc/book/platform-information/support-policy-java/)

## Images and plugins

- [jenkinsci/docker](https://github.com/jenkinsci/docker): the `jenkins/jenkins` image, its environment variables and `jenkins-plugin-cli`
- [jenkinsci/docker-ssh-agent](https://github.com/jenkinsci/docker-ssh-agent): the `jenkins/ssh-agent` image used in usecase 06
- [jenkins/jenkins on Docker Hub](https://hub.docker.com/r/jenkins/jenkins/tags): available tags
- [Plugins index](https://plugins.jenkins.io/): every plugin, its short name, dependencies and health score
- [Configuration as Code plugin](https://github.com/jenkinsci/configuration-as-code-plugin) and its [demos](https://github.com/jenkinsci/configuration-as-code-plugin/tree/master/demos) folder: working YAML for many plugins
- [Job DSL API viewer](https://jenkinsci.github.io/job-dsl-plugin/): every Job DSL method
- [Docker Pipeline plugin](https://plugins.jenkins.io/docker-workflow/)
- [SSH Build Agents plugin](https://plugins.jenkins.io/ssh-slaves/)

## Community

- [Jenkins community forum](https://community.jenkins.io/): questions and announcements
- [Jenkins on GitHub](https://github.com/jenkinsci): core and plugin source code, issues
