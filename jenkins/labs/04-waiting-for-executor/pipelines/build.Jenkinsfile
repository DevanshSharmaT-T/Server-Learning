pipeline {
  // The old build server had Docker installed, so it was labelled "docker".
  agent { label 'docker' }

  stages {
    stage('Build') {
      steps {
        sh 'echo "building on $(hostname) as $(whoami)"'
      }
    }
  }
}
