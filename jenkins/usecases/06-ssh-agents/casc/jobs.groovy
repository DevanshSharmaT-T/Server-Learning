// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
pipelineJob('on-agent') {
  description('Created by casc/jobs.groovy. Runs on any node labelled linux.')
  definition {
    cps {
      script(new File('/var/jenkins_pipelines/on-agent.Jenkinsfile').text)
      sandbox()
    }
  }
}
