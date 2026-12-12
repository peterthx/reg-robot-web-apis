pipeline {
    agent {
        docker {
            image 'python:3.12-slim'
            args '--shm-size=1g -u root:root'
        }
    }

    options {
        skipDefaultCheckout(true)
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10', artifactNumToKeepStr: '10'))
    }

    triggers {
        // Runs every day at 02:00 Bangkok time.
        cron('TZ=Asia/Bangkok\n0 2 * * *')
    }

    environment {
        CI                  = 'true'
        ENVIRONMENT         = 'staging'
        TEST_PATH           = 'apis/tests'
        VENV_DIR            = '.venv'
        RESULTS_DIR         = 'results'
        ALLURE_RESULTS_DIR  = 'results/allure-results'
        ALLURE_REPORT_DIR   = 'allure-report'
        ALLURE_CLI_VERSION  = '3.33.0'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Install dependencies') {
            steps {
                sh '''#!/bin/bash
                    set -Eeuo pipefail

                    export HOME="$WORKSPACE/.home"
                    export PIP_CACHE_DIR="$WORKSPACE/.pip-cache"
                    mkdir -p "$HOME" "$PIP_CACHE_DIR" "$WORKSPACE/.npm-cache"

                    echo 'Installing browser and Allure CLI dependencies...'
                    apt-get update -qq
                    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
                        ca-certificates chromium chromium-driver xvfb xauth fonts-liberation nodejs npm

                    echo 'Creating Python environment and installing Robot Framework packages...'
                    python3 -m venv "$VENV_DIR"
                    "$VENV_DIR/bin/python" -m pip install --no-input --upgrade pip

                    if [ -f requirements.txt ]; then
                        "$VENV_DIR/bin/python" -m pip install --no-input -r requirements.txt
                    else
                        "$VENV_DIR/bin/python" -m pip install --no-input \
                            robotframework \
                            allure-robotframework \
                            robotframework-requests \
                            robotframework-seleniumlibrary \
                            robotframework-jsonlibrary
                    fi

                    "$VENV_DIR/bin/python" -c 'import robot, allure_robotframework, RequestsLibrary, SeleniumLibrary; print("Robot Framework, test libraries, and Allure adapter are ready.")'

                    echo 'Installing Allure Report CLI...'
                    npm install --prefix "$WORKSPACE/.allure-cli" \
                        --cache "$WORKSPACE/.npm-cache" \
                        --no-audit --no-fund --silent "allure@$ALLURE_CLI_VERSION"
                    "$WORKSPACE/.allure-cli/node_modules/.bin/allure" --version

                    rm -rf "$RESULTS_DIR" "$ALLURE_REPORT_DIR"
                    mkdir -p "$ALLURE_RESULTS_DIR"
                '''
            }
        }

        stage('Run regression tests') {
            steps {
                sh '''#!/bin/bash
                    set -Eeuo pipefail
                    export HOME="$WORKSPACE/.home"

                    if [ ! -d "$TEST_PATH" ] && [ ! -f "$TEST_PATH" ]; then
                        echo "ERROR: Robot test path '$TEST_PATH' does not exist."
                        exit 1
                    fi

                    echo "Running Robot Framework suites in '$TEST_PATH'..."
                    set +e
                    xvfb-run -a --server-args='-screen 0 1920x1080x24' \
                        "$VENV_DIR/bin/robot" \
                        --outputdir "$RESULTS_DIR" \
                        --output output.xml \
                        --log log.html \
                        --report report.html \
                        --xunit junit.xml \
                        --variable "ENV:$ENVIRONMENT" \
                        --listener "allure_robotframework:$ALLURE_RESULTS_DIR" \
                        "$TEST_PATH"
                    ROBOT_EXIT_CODE=$?
                    set -e

                    cat > "$ALLURE_RESULTS_DIR/environment.properties" <<EOF_PROPERTIES
Environment=$ENVIRONMENT
Test_Path=$TEST_PATH
EOF_PROPERTIES
                    echo "$ROBOT_EXIT_CODE" > "$RESULTS_DIR/robot_exit_code.txt"
                    exit "$ROBOT_EXIT_CODE"
                '''
            }
        }
    }

    post {
        always {
            junit testResults: 'results/junit.xml', allowEmptyResults: true

            script {
                int hasAllureResults = sh(
                    script: "find '${env.ALLURE_RESULTS_DIR}' -maxdepth 1 -type f -name '*-result.json' -print -quit 2>/dev/null | grep -q .",
                    returnStatus: true
                )

                if (hasAllureResults == 0) {
                    try {
                        def allureBin = "${env.WORKSPACE}/.allure-cli/node_modules/.bin/allure"
                        sh "'${allureBin}' generate '${env.ALLURE_RESULTS_DIR}' --output '${env.ALLURE_REPORT_DIR}'"

                        withEnv(["PATH+ALLURE=${env.WORKSPACE}/.allure-cli/node_modules/.bin"]) {
                            allure(
                                allureVersion: '3',
                                includeProperties: false,
                                results: [[path: env.ALLURE_RESULTS_DIR]]
                            )
                        }
                    } catch (Exception e) {
                        echo "Allure Jenkins report publishing failed: ${e.message}"
                        currentBuild.result = 'FAILURE'
                    }
                } else {
                    echo 'No Allure result JSON files were produced; report generation was skipped.'
                }
            }

            archiveArtifacts artifacts: 'results/**, allure-report/**',
                             allowEmptyArchive: true,
                             fingerprint: false
        }

        cleanup {
            sh '''
                rm -rf "$RESULTS_DIR" "$ALLURE_REPORT_DIR" "$VENV_DIR" \
                       "$WORKSPACE/.allure-cli" "$WORKSPACE/.npm-cache" \
                       "$WORKSPACE/.pip-cache" "$WORKSPACE/.home"
                rm -rf /tmp/playwright* /tmp/.org.chromium.Chromium.* 2>/dev/null || true
            '''
        }
    }
}
