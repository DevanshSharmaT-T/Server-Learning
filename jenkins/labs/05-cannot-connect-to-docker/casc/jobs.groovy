// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('python-check') {
  description('Runs a Python stage in a python:3.13-alpine container.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/python-check.Jenkinsfile').text)
      sandbox()
    }
  }
}
