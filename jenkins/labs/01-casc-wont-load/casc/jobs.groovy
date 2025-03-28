// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
job('smoke-test') {
  description('Created by casc/jobs.groovy.')
  steps {
    shell('echo "Jenkins works"')
  }
}
