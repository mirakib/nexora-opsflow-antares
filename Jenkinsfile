// Nexora OpsFlow - Team Antares - Multibranch CI/CD Pipeline (Day 3)
// Flow: Checkout -> Test -> Build -> Scan -> Push to ECR -> Deploy DEV -> Verify DEV;  tags v1.0.x: Resolve -> Approval -> Promote -> Deploy PROD -> Verify PROD
// Day 5: Build Now on an EARLIER release tag re-deploys exactly its digests (Resolve prints REDEPLOY) = rollback / rebuild.
// Any other tag (e.g. the freeze tag v1.0-prr) only runs Checkout: no test, no build, no deploy.
// Jenkins Credentials used (stored encrypted in Jenkins, never in Git):
//   - github-deploy-key : SSH private key (read-only GitHub deploy key)
//   - aws-jenkins       : Username (AWS_ACCESS_KEY_ID) + Password (AWS_SECRET_ACCESS_KEY)
//                         of the Terraform-managed CI user nexora-antares-ci (ECR push/pull on our 2 repos only)
//   - prod-tunnel-ssh   : SSH key of the restricted PROD user jenkins-tunnel (DR-3)
//   - prod-kubeconfig   : kubeconfig of ServiceAccount jenkins-deployer (namespace opsflow-prod only, DR-3)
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

// DR-3: open an SSH tunnel to the PROD Kubernetes API only for the PROD stages, then close it.
def withProd(Closure body) {
  withCredentials([
    sshUserPrivateKey(credentialsId: 'prod-tunnel-ssh', keyFileVariable: 'TUNNEL_KEY', usernameVariable: 'TUNNEL_USER'),
    file(credentialsId: 'prod-kubeconfig', variable: 'KUBECONFIG')
  ]) {
    sh '''
      ssh -i "$TUNNEL_KEY" -o StrictHostKeyChecking=accept-new -o ExitOnForwardFailure=yes \
          -M -S /tmp/opsflow-prod-tunnel -fNT -L 16443:127.0.0.1:6443 "$TUNNEL_USER@$PROD_HOST"
      kubectl version --request-timeout=15s >/dev/null && echo "PROD API reachable through the tunnel"
    '''
    try { body() }
    finally { sh 'ssh -S /tmp/opsflow-prod-tunnel -O exit "$TUNNEL_USER@$PROD_HOST" || true' }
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
    PROD_HOST       = '23.20.55.236'               // PROD Elastic IP = the public entry point (not a secret)
    PROD_URL        = 'http://23.20.55.236:30080'
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
        script {
          env.GIT_SHORT = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
          if (env.BRANCH_NAME == 'main' || env.TAG_NAME) {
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
            --provenance=false --sbom=false \
            --label org.opencontainers.image.revision="$GIT_COMMIT" \
            -t "$ECR_REGISTRY/$BE_REPO:$GIT_SHORT" \
            ./backend

          docker build --pull \
            --provenance=false --sbom=false \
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

    // ---------------- Release to PROD: only for tags v1.0.x ----------------
    // #657473: a release starts from a Git tag; it must be the commit DEV runs and verified
    stage('Release: resolve DEV-verified image') {
      when { tag pattern: 'v1[.]0[.][0-9]+', comparator: 'REGEXP' }   // release tags v1.0.x only
      steps {
        script {
          withAws {
            sh '''
              # digest of an image tag in ECR; empty if the tag does not exist
              d() { aws ecr describe-images --region "$AWS_REGION" --repository-name "$1" \
                      --image-ids imageTag="$2" --query 'imageDetails[0].imageDigest' --output text 2>/dev/null || true; }
              BE_D=$(d "$BE_REPO" "$GIT_SHORT"); FE_D=$(d "$FE_REPO" "$GIT_SHORT")
              case "$BE_D|$FE_D" in sha256:*'|'sha256:*) ;; *) echo "STOP: no images for commit $GIT_SHORT in ECR"; exit 1 ;; esac
              if [ "$(d "$BE_REPO" "$TAG_NAME")" = "$BE_D" ] && [ "$(d "$FE_REPO" "$TAG_NAME")" = "$FE_D" ]; then
                # #658154 rollback / #658173 rebuild: this release reached PROD before with exactly these digests.
                # DEV may already run a newer commit, so the DEV check does not apply to a re-deploy.
                echo "REDEPLOY of earlier release $TAG_NAME (ECR already holds $TAG_NAME on these digests)"
              else
                DEV_BE=$(kubectl -n opsflow-dev get deploy opsflow-backend  -o jsonpath='{.spec.template.spec.containers[0].image}')
                DEV_FE=$(kubectl -n opsflow-dev get deploy opsflow-frontend -o jsonpath='{.spec.template.spec.containers[0].image}')
                if [ "${DEV_BE#*@}" != "$BE_D" ] || [ "${DEV_FE#*@}" != "$FE_D" ]; then
                  echo "STOP: commit $GIT_SHORT is not what DEV runs and verified."
                  echo "DEV runs: $DEV_BE  /  $DEV_FE"; exit 1
                fi
                echo "NEW RELEASE $TAG_NAME: DEV runs and verified these digests"
              fi
              printf 'BACKEND_IMAGE=%s\\nFRONTEND_IMAGE=%s\\n' \
                "$ECR_REGISTRY/$BE_REPO@$BE_D" "$ECR_REGISTRY/$FE_REPO@$FE_D" | tee image-digests.env
            '''
          }
        }
      }
    }

    // #657473: a person must approve before anything reaches PROD
    stage('Approval') {
      when { tag pattern: 'v1[.]0[.][0-9]+', comparator: 'REGEXP' }   // release tags v1.0.x only
      steps {
        timeout(time: 60, unit: 'MINUTES') {
          input message: "Promote ${env.TAG_NAME} (commit ${env.GIT_SHORT}) to PROD? Digests are in the log above.",
                ok: 'Promote to PROD'
        }
      }
    }

    // #657475: add the release tag to the SAME image in ECR - no docker build in a release
    stage('Promote (retag in ECR, no rebuild)') {
      when { tag pattern: 'v1[.]0[.][0-9]+', comparator: 'REGEXP' }   // release tags v1.0.x only
      steps {
        script {
          withAws {
            sh '''
              for repo in "$BE_REPO" "$FE_REPO"; do
                aws ecr batch-get-image --region "$AWS_REGION" --repository-name "$repo" \
                  --image-ids imageTag="$GIT_SHORT" --output json \
                  --accepted-media-types application/vnd.oci.image.index.v1+json \
                    application/vnd.oci.image.manifest.v1+json \
                    application/vnd.docker.distribution.manifest.v2+json \
                    application/vnd.docker.distribution.manifest.list.v2+json > ecr-image.json
                # Work with files, never echo: /bin/sh (dash) echo rewrites the escaped newlines inside the
                # manifest JSON. The manifest must reach put-image byte-for-byte so the digest stays the same.
                jq -j '.images[0].imageManifest' ecr-image.json > ecr-manifest.json
                MTYPE=$(jq -r '.images[0].imageManifestMediaType' ecr-image.json)
                SRC=$(jq -r '.images[0].imageId.imageDigest' ecr-image.json)
                if ! aws ecr put-image --region "$AWS_REGION" --repository-name "$repo" --image-tag "$TAG_NAME" \
                       --image-manifest file://ecr-manifest.json --image-manifest-media-type "$MTYPE" \
                       --image-digest "$SRC" > /dev/null 2> put-image.err; then
                  grep -q ImageAlreadyExistsException put-image.err || { cat put-image.err; exit 1; }
                  echo "$repo:$TAG_NAME already exists"
                fi
                DST=$(aws ecr describe-images --region "$AWS_REGION" --repository-name "$repo" \
                        --image-ids imageTag="$TAG_NAME" --query 'imageDetails[0].imageDigest' --output text)
                [ "$DST" = "$SRC" ] || { echo "STOP: $repo:$TAG_NAME is $DST, expected $SRC"; exit 1; }
                echo "$repo: $TAG_NAME -> $DST (same digest as $GIT_SHORT, no rebuild)"
              done
              rm -f ecr-image.json ecr-manifest.json put-image.err
            '''
          }
        }
      }
    }

    // #657475: deploy the digest to PROD through the DR-3 tunnel (Moshrekul's k8s/deploy-prod.sh)
    stage('Deploy PROD') {
      when { tag pattern: 'v1[.]0[.][0-9]+', comparator: 'REGEXP' }   // release tags v1.0.x only
      steps {
        script {
          withProd {
            sh '''
              set -a; . ./image-digests.env; set +a
              APP_VERSION="${TAG_NAME#v}" ROLLOUT_TIMEOUT=300s bash k8s/deploy-prod.sh
            '''
          }
        }
      }
    }

    // #657478: the same automated checks as DEV, now on PROD
    stage('Verify PROD') {
      when { tag pattern: 'v1[.]0[.][0-9]+', comparator: 'REGEXP' }   // release tags v1.0.x only
      steps {
        script {
          withProd {
            sh '''
              set -a; . ./image-digests.env; set +a
              ROLLOUT_TIMEOUT=300s bash scripts/verify-env.sh opsflow-prod "$PROD_URL" "$BACKEND_IMAGE" "$FRONTEND_IMAGE"
            '''
          }
        }
      }
      post { success { archiveArtifacts artifacts: 'image-digests.env' } }
    }
  }

  post {
    success { echo "SUCCESS: ${env.BRANCH_NAME} @ ${env.GIT_SHORT}" }
    failure { echo "FAILED: Pipeline halted at first failing stage." }
  }
}