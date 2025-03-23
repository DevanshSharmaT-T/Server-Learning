// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('hello-pipeline') {
  description('Created by casc/jobs.groovy. Edit pipelines/hello-pipeline.Jenkinsfile, then reload.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/hello-pipeline.Jenkinsfile').text)
      sandbox()
    }
  }
}
