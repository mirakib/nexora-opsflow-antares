pipeline {
  agent any

  options {
    disableConcurrentBuilds()
    timestamps()
  }

  triggers {
    pollSCM('H/5 * * * *')
  }

  environment {
    DOCKER_NETWORK = 'opsflow-network'
    MYSQL_VOLUME = 'opsflow-mysql-data'
    IMAGE_TAG = 'v1.0.0'
  }

  stages {
    stage('Checkout') {
      steps {
        git branch: 'main',
            credentialsId: 'git_pat',
            url: 'https://github.com/mirakib/nexora-opsflow-antares.git'
      }
    }

    stage('Test backend') {
      steps {
        sh '''
          docker run --rm \
            --mount "type=bind,source=$WORKSPACE/backend,target=/source,readonly" \
            --workdir /tmp \
            node:24-alpine \
            sh -c '
              set -e
              mkdir -p /tmp/backend
              cp /source/package.json /source/package-lock.json /tmp/backend/
              cp -R /source/src /source/test /tmp/backend/
              cd /tmp/backend
              npm ci
              npm test
            '
        '''
      }
    }

    stage('Build frontend image') {
      steps {
        sh '''
          docker build --pull \
            -t opsflow-antares-frontend:${IMAGE_TAG} \
            ./frontend
        '''
      }
    }

    stage('Build backend image') {
      steps {
        sh '''
          docker build --pull \
            -t opsflow-antares-backend:${IMAGE_TAG} \
            ./backend
        '''
      }
    }
  }

  post {
    success {
      echo 'Image Building completed successfully.'
    }
  }
}
