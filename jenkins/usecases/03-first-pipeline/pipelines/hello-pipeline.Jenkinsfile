pipeline {
  agent any

  options {
    timeout(time: 5, unit: 'MINUTES')
    timestamps()
    buildDiscarder(logRotator(numToKeepStr: '10'))
  }

  environment {
    GREETING = 'Hello'
  }

  stages {
    stage('Build') {
      steps {
        sh 'mkdir -p build && echo "$GREETING, world" > build/greeting.txt'
        sh 'cat build/greeting.txt'
      }
    }
    stage('Test') {
      steps {
        sh 'grep -q world build/greeting.txt'
      }
    }
    stage('Archive') {
      steps {
        archiveArtifacts artifacts: 'build/*.txt', fingerprint: true
      }
    }
  }

  post {
    success {
      echo 'Pipeline finished: all stages passed'
    }
    failure {
      echo 'Pipeline failed: read the first error above'
    }
    always {
      echo "Build ${env.BUILD_NUMBER} of ${env.JOB_NAME} done"
    }
  }
}
