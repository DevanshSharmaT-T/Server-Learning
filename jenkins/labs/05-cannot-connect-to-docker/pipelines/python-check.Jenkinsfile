pipeline {
  agent none

  options {
    timeout(time: 15, unit: 'MINUTES')
  }

  stages {
    stage('Python') {
      agent { docker { image 'python:3.13-alpine' } }
      steps {
        sh 'python --version'
      }
    }
  }
}
