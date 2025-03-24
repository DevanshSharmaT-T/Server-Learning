// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('polyglot') {
  description('Created by casc/jobs.groovy. Each stage runs in its own container.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/polyglot.Jenkinsfile').text)
      sandbox()
    }
  }
}
