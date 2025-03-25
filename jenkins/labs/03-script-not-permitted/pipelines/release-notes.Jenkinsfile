pipeline {
  agent any

  stages {
    stage('Build') {
      steps {
        sh 'mkdir -p build && echo "version=1.4.2" > build/version.properties'
      }
    }
    stage('Read version') {
      steps {
        script {
          // Worked on the old Jenkins.
          def text = new File("${env.WORKSPACE}/build/version.properties").text
          def version = text.trim().split('=')[1]
          echo "Releasing version ${version}"
          currentBuild.description = "v${version}"
        }
      }
    }
  }
}
