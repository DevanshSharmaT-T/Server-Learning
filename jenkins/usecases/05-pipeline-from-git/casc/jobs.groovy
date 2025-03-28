// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
// "Pipeline script from SCM": Jenkins reads the Jenkinsfile from the repository.
pipelineJob('app') {
  description('Jenkinsfile from git://git-server/app.git, branch main. Polls every minute.')
  definition {
    cpsScm {
      scm {
        git {
          remote {
            url('git://git-server/app.git')
          }
          branch('*/main')
        }
      }
      scriptPath('Jenkinsfile')
      lightweight(false)
    }
  }
  properties {
    pipelineTriggers {
      triggers {
        pollSCM {
          scmpoll_spec('* * * * *')
        }
      }
    }
  }
}
