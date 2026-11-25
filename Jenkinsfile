// Nexora OpsFlow - Team Antares - Multibranch CI/CD Pipeline (Day 3)
// Flow: Checkout -> Test -> Build (commit tag) -> Scan (Trivy gate) -> Push to ECR -> Deploy DEV -> Verify DEV
// Jenkins Credentials used (stored encrypted in Jenkins, never in Git):
//   - github-deploy-key : SSH private key (read-only GitHub deploy key)
//   - aws-jenkins       : Username (AWS_ACCESS_KEY_ID) + Password (AWS_SECRET_ACCESS_KEY)
//                         of the Terraform-managed CI user nexora-antares-ci (ECR push/pull on our 2 repos only)
// The ECR registry (<account-id>.dkr.ecr.<region>.amazonaws.com) is resolved at run time from that
// credential, so the AWS account ID is never written into Git.

def withAws(Closure body) {
  withCredentials([usernamePassword(
    credentialsId: 'aws-jenkins',
    usernameVariable: 'AWS_ACCESS_KEY_ID',
    passwordVariable: 'AWS_SECRET_ACCESS_KEY'
  )]) {
    body()
  }
}

pipeline {
  agent any

  options {
    disableConcurrentBuilds()
    timestamps()
    buildDiscarder(logRotator(numToKeepStr: '50'))
  }

  environment {
    AWS_REGION      = 'us-east-1'              // T02 Antares region (AWS Usage Guidelines 3.1)
    TRIVY_IMAGE     = 'aquasec/trivy:0.76.2'   // pinned Trivy release (DR-2)

    BE_REPO         = 'opsflow-antares-backend'
    FE_REPO         = 'opsflow-antares-frontend'
    DEV_URL         = 'http://192.168.56.50:30080'
    ROLLOUT_TIMEOUT = '2400s'                  // first pull of a new image from ECR over the office link (~100 kB/s) is slow
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
        script {
          env.GIT_SHORT = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
          if (env.BRANCH_NAME == 'main') {
            // Registry = <account-id>.dkr.ecr.<region>.amazonaws.com, read from the CI user's own identity
            withAws {
              def account = sh(script: 'aws sts get-caller-identity --query Account --output text',
                               returnStdout: true).trim()
              env.ECR_REGISTRY = "${account}.dkr.ecr.${env.AWS_REGION}.amazonaws.com"
            }
          }
        }
        echo "Checked out commit ${env.GIT_SHORT} on branch ${env.BRANCH_NAME}"
      }
    }

    stage('Test') {
      when { not { buildingTag() } }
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
              cd /tmp/backend && npm ci && npm test
            '
        '''
      }
    }

    // Task #657068: Build once and tag with 7-char commit SHA + OCI revision label
    stage('Build') {
      when { branch 'main' }
      steps {
        sh '''
          docker build --pull \
            --label org.opencontainers.image.revision="$GIT_COMMIT" \
            -t "$ECR_REGISTRY/$BE_REPO:$GIT_SHORT" \
            ./backend

          docker build --pull \
            --label org.opencontainers.image.revision="$GIT_COMMIT" \
            -t "$ECR_REGISTRY/$FE_REPO:$GIT_SHORT" \
            ./frontend
        '''
      }
    }

    // Tasks #657069 & #657073: Trivy vulnerability scan + DR-2 severity gate
    stage('Scan') {
      when { branch 'main' }
      steps {
        sh '''
          mkdir -p reports
          for repo in "$BE_REPO" "$FE_REPO"; do
            img="$ECR_REGISTRY/$repo:$GIT_SHORT"

            echo "=== [1/2] Generating full HIGH/CRITICAL report for $img ==="
            docker run --rm \
              -v /var/run/docker.sock:/var/run/docker.sock \
              -v trivy-cache:/root/.cache \
              "$TRIVY_IMAGE" image \
              --timeout 30m \
              --scanners vuln \
              --severity HIGH,CRITICAL \
              --format table \
              "$img" > "reports/trivy-$repo-$GIT_SHORT.txt"

            echo "=== [2/2] Enforcing DR-2 gate (fail on fixable CRITICAL) for $img ==="
            docker run --rm \
              -v /var/run/docker.sock:/var/run/docker.sock \
              -v trivy-cache:/root/.cache \
              -v "$WORKSPACE/.trivyignore:/.trivyignore:ro" \
              "$TRIVY_IMAGE" image \
              --timeout 30m \
              --scanners vuln \
              --severity CRITICAL \
              --ignore-unfixed \
              --ignorefile /.trivyignore \
              --skip-db-update \
              --exit-code 1 \
              "$img"
          done
        '''
      }
      post {
        always {
          archiveArtifacts artifacts: 'reports/*.txt', allowEmptyArchive: true
        }
      }
    }

    // Push scanned images to ECR and capture immutable sha256 digests
    stage('Push to ECR') {
      when { branch 'main' }
      steps {
        script {
          withAws {
            sh '''
              set +x
              aws ecr get-login-password --region "$AWS_REGION" | \
                docker login --username AWS --password-stdin "$ECR_REGISTRY"
              set -x

              docker push "$ECR_REGISTRY/$BE_REPO:$GIT_SHORT"
              docker push "$ECR_REGISTRY/$FE_REPO:$GIT_SHORT"
              docker logout "$ECR_REGISTRY"

              BE_DIGEST=$(docker inspect --format '{{index .RepoDigests 0}}' "$ECR_REGISTRY/$BE_REPO:$GIT_SHORT")
              FE_DIGEST=$(docker inspect --format '{{index .RepoDigests 0}}' "$ECR_REGISTRY/$FE_REPO:$GIT_SHORT")

              printf 'BACKEND_IMAGE=%s\\nFRONTEND_IMAGE=%s\\n' "$BE_DIGEST" "$FE_DIGEST" | tee image-digests.env
            '''
          }
        }
      }
      post {
        success {
          archiveArtifacts artifacts: 'image-digests.env'
        }
      }
    }

    // Task #657081: deploy the exact ECR digest just pushed to DEV K3s. The short-lived ECR token
    // (12 h) is refreshed into the ecr-pull secret on every run; the manifests reference it.
    stage('Deploy DEV') {
      when { branch 'main' }
      steps {
        script {
          withAws {
            sh '''
              set +x
              kubectl apply -f k8s/dev/00-namespace.yaml >/dev/null
              kubectl -n opsflow-dev create secret docker-registry ecr-pull \
                --docker-server="$ECR_REGISTRY" \
                --docker-username=AWS \
                --docker-password="$(aws ecr get-login-password --region "$AWS_REGION")" \
                --dry-run=client -o yaml | kubectl apply -f - >/dev/null
              echo "Refreshed ecr-pull secret in opsflow-dev"
            '''
          }
        }
        sh '''
          set -a; . ./image-digests.env; set +a
          bash k8s/deploy-dev.sh
        '''
      }
    }

    // Task #657082: rollout, readiness, running digest, health endpoint and functional smoke test.
    // Any failed check exits non-zero and fails the pipeline.
    stage('Verify DEV') {
      when { branch 'main' }
      steps {
        sh '''
          set -a; . ./image-digests.env; set +a
          bash scripts/verify-env.sh opsflow-dev "$DEV_URL" "$BACKEND_IMAGE" "$FRONTEND_IMAGE"
        '''
      }
    }
  }

  post {
    success { echo "SUCCESS: ${env.BRANCH_NAME} @ ${env.GIT_SHORT}" }
    failure { echo "FAILED: Pipeline halted at first failing stage." }
  }
}