// Job DSL. JCasC runs this on every start and on "Reload existing configuration".
job('hello-freestyle') {
  description('Created by casc/jobs.groovy. Edit that file, then reload the configuration.')
  steps {
    shell('echo "Hello from Job DSL" && echo "build number: $BUILD_NUMBER"')
  }
}
