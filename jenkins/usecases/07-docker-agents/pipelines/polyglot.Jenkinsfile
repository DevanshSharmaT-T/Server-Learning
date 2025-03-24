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
        sh 'pwd > python-workspace.txt'
        stash name: 'python', includes: 'python-workspace.txt'
      }
    }
    stage('Node') {
      agent { docker { image 'node:22-alpine' } }
      steps {
        sh 'node --version'
        sh 'pwd > node-workspace.txt'
        stash name: 'node', includes: 'node-workspace.txt'
      }
    }
    stage('Compare workspaces') {
      agent any
      steps {
        unstash 'python'
        unstash 'node'
        sh 'echo "python stage: $(cat python-workspace.txt)"'
        sh 'echo "node stage:   $(cat node-workspace.txt)"'
      }
    }
  }
}
