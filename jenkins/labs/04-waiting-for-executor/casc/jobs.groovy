// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('build') {
  description('The main build. Runs on an agent since the migration.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/build.Jenkinsfile').text)
      sandbox()
    }
  }
}
