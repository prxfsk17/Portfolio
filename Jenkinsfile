// CI pipeline for the portfolio: lint, tests, image build, smoke test, publish to a local registry.
// Runs in the local Jenkins from ci/jenkins (Docker socket is mounted, so `docker` talks to the host's Docker).
pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 20, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
        disableConcurrentBuilds()
    }

    // A local Jenkins cannot receive GitHub webhooks, so it checks the repository every ~5 minutes.
    triggers {
        pollSCM('H/5 * * * *')
    }

    environment {
        IMAGE    = 'portfolio'
        REGISTRY = 'localhost:5000'
        TAG      = "${env.BUILD_NUMBER}"
    }

    stages {
        stage('Lint') {
            steps {
                sh '''
                    python3 -m venv .venv
                    . .venv/bin/activate
                    pip install --quiet --upgrade pip
                    pip install --quiet -r requirements-dev.txt
                    ruff check --select E9,F63,F7,F82 .
                '''
            }
        }

        stage('Test') {
            steps {
                sh '''
                    . .venv/bin/activate
                    pytest -q --junitxml=test-results.xml
                '''
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'test-results.xml'
                }
            }
        }

        stage('Build image') {
            steps {
                sh 'docker build -t ${IMAGE}:${TAG} .'
            }
        }

        stage('Smoke test image') {
            steps {
                // Start the built image and ask its own /health endpoint (from inside the container).
                sh '''
                    docker rm -f smoke-${BUILD_NUMBER} >/dev/null 2>&1 || true
                    docker run -d --name smoke-${BUILD_NUMBER} ${IMAGE}:${TAG}
                    for i in $(seq 1 15); do
                        if docker exec smoke-${BUILD_NUMBER} python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3).status == 200 else 1)"; then
                            echo "container is healthy"
                            exit 0
                        fi
                        sleep 2
                    done
                    echo "container did not become healthy"
                    docker logs smoke-${BUILD_NUMBER}
                    exit 1
                '''
            }
            post {
                always {
                    sh 'docker rm -f smoke-${BUILD_NUMBER} || true'
                }
            }
        }

        stage('Publish') {
            steps {
                sh '''
                    docker tag ${IMAGE}:${TAG} ${REGISTRY}/${IMAGE}:${TAG}
                    docker tag ${IMAGE}:${TAG} ${REGISTRY}/${IMAGE}:latest
                    docker push ${REGISTRY}/${IMAGE}:${TAG}
                    docker push ${REGISTRY}/${IMAGE}:latest
                '''
            }
        }
    }

    post {
        success {
            echo "Published ${REGISTRY}/${IMAGE}:${TAG}"
        }
        failure {
            echo 'Pipeline failed, see the first red stage above'
        }
        cleanup {
            deleteDir()
        }
    }
}
