pipeline {
  agent { label 'linux' }

  options {
    timeout(time: 5, unit: 'MINUTES')
  }

  stages {
    stage('Where am I?') {
      steps {
        sh 'hostname'
        sh 'whoami'
        sh 'pwd'
        sh 'java -version'
      }
    }
  }
}
