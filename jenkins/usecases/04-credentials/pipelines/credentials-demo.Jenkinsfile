pipeline {
  agent any

  environment {
    // Username/password credential: sets REGISTRY (user:password),
    // REGISTRY_USR and REGISTRY_PSW for every step.
    REGISTRY = credentials('registry-login')
  }

  stages {
    stage('Use the token') {
      steps {
        withCredentials([string(credentialsId: 'deploy-token', variable: 'TOKEN')]) {
          // Single quotes: the shell expands $TOKEN, Groovy never sees the value.
          sh 'echo "token is $TOKEN"'
        }
      }
    }
    stage('Check without printing') {
      steps {
        withCredentials([string(credentialsId: 'deploy-token', variable: 'TOKEN')]) {
          sh 'test -n "$TOKEN" && echo "token length: ${#TOKEN} characters"'
        }
      }
    }
    stage('Registry login') {
      steps {
        sh 'echo "logging in to the registry as $REGISTRY_USR"'
        sh 'test -n "$REGISTRY_PSW" && echo "password is set"'
      }
    }
  }
}
