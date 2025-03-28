// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('release') {
  description('Started by the release team with ./trigger.sh.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/release.Jenkinsfile').text)
      sandbox()
    }
  }
}
