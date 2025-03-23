// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('credentials-demo') {
  description('Created by casc/jobs.groovy. Edit pipelines/credentials-demo.Jenkinsfile, then reload.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/credentials-demo.Jenkinsfile').text)
      sandbox()
    }
  }
}
