// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('release-notes') {
  description('Reads the version from the build output. Edit pipelines/release-notes.Jenkinsfile, then reload.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/release-notes.Jenkinsfile').text)
      sandbox()
    }
  }
}
