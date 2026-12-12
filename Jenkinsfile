pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10', artifactNumToKeepStr: '1'))
    }

    triggers {
        // Every day at 02:00 Bangkok time.
        cron('TZ=Asia/Bangkok\n0 2 * * *')
    }

    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: ['staging', 'uat', 'dev'],
            description: 'Environment passed to Robot Framework as the ENV variable.'
        )
        choice(
            name: 'INCLUDE_TAGS',
            choices: ['', 'smoke', 'api', 'login', 'logout', 'positive', 'negative'],
            description: 'Optional Robot tag to include. Leave blank to run all tests.'
        )
        string(
            name: 'EXCLUDE_TAGS',
            defaultValue: 'wip',
            description: 'Optional Robot tag to exclude.'
        )
        string(
            name: 'TEST_PATH',
            defaultValue: 'tests/',
            description: 'Directory or .robot file to run. If missing, Jenkins locates the first Robot suite.'
        )
    }

    environment {
        VENV_DIR          = '.venv'
        RESULTS_DIR       = 'results'
        ALLURE_RESULTS_DIR = 'results/allure-results'
        ALLURE_CLI_VERSION = '3.33.0'
        HOME              = "${WORKSPACE}"
        PYTHONUNBUFFERED  = '1'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Run Robot Framework tests') {
            agent {
                docker {
                    image 'python:3.12-slim'
                    args '--shm-size=1g -u root:root'
                    reuseNode true
                }
            }
            steps {
                sh '''#!/bin/bash
                    set -Eeuo pipefail

                    HOST_UID=$(stat -c '%u' .)
                    HOST_GID=$(stat -c '%g' .)
                    mkdir -p "$RESULTS_DIR"
                    trap 'chown -R "$HOST_UID:$HOST_GID" "$VENV_DIR" "$RESULTS_DIR" 2>/dev/null || true' EXIT

                    echo 'Installing Chromium, ChromeDriver, and Xvfb...'
                    apt-get update -qq
                    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
                        ca-certificates chromium chromium-driver xvfb xauth fonts-liberation

                    echo 'Preparing Python virtual environment...'
                    python3 -m venv "$VENV_DIR"
                    "$VENV_DIR/bin/python" -m pip install --no-input --upgrade pip
                    "$VENV_DIR/bin/python" -m pip install --no-input \
                        robotframework \
                        allure-robotframework \
                        robotframework-requests \
                        robotframework-seleniumlibrary \
                        robotframework-jsonlibrary

                    if [ -f requirements.txt ]; then
                        "$VENV_DIR/bin/python" -m pip install --no-input -r requirements.txt
                    fi

                    "$VENV_DIR/bin/python" -c 'import robot, allure_robotframework; print("Robot Framework and Allure listener are ready.")'

                    TARGET_PATH="$TEST_PATH"
                    if [ ! -e "$TARGET_PATH" ]; then
                        echo "TEST_PATH '$TARGET_PATH' was not found; searching for Robot suites..."
                        FIRST_ROBOT_FILE=$(find . -type f -name '*.robot' \
                            -not -path "./$VENV_DIR/*" \
                            -not -path "./$RESULTS_DIR/*" \
                            -not -path './.git/*' | sort | head -n 1)

                        if [ -z "$FIRST_ROBOT_FILE" ]; then
                            echo 'ERROR: No .robot test suites were found.'
                            exit 1
                        fi
                        TARGET_PATH=$(dirname "$FIRST_ROBOT_FILE")
                        echo "Using suite directory: $TARGET_PATH"
                    fi

                    rm -rf "$RESULTS_DIR"
                    mkdir -p "$ALLURE_RESULTS_DIR"

                    ROBOT_ARGS=(
                        "$VENV_DIR/bin/robot"
                        --outputdir "$RESULTS_DIR"
                        --output output.xml
                        --log log.html
                        --report report.html
                        -v "ENV:$ENVIRONMENT"
                        --listener "allure_robotframework:$ALLURE_RESULTS_DIR"
                    )

                    if [ -n "$INCLUDE_TAGS" ]; then
                        ROBOT_ARGS+=(--include "$INCLUDE_TAGS")
                    fi
                    if [ -n "$EXCLUDE_TAGS" ]; then
                        ROBOT_ARGS+=(--exclude "$EXCLUDE_TAGS")
                    fi

                    echo "Running Robot Framework against '$TARGET_PATH'..."
                    set +e
                    xvfb-run -a --server-args='-screen 0 1920x1080x24' \
                        "${ROBOT_ARGS[@]}" "$TARGET_PATH"
                    ROBOT_EXIT_CODE=$?
                    set -e

                    cat > "$ALLURE_RESULTS_DIR/environment.properties" <<EOF_PROPERTIES
Environment=$ENVIRONMENT
Include_Tags=${INCLUDE_TAGS:-ALL}
Exclude_Tags=${EXCLUDE_TAGS:-NONE}
Test_Path=$TARGET_PATH
EOF_PROPERTIES
                    echo "$ROBOT_EXIT_CODE" > "$RESULTS_DIR/robot_exit_code.txt"

                    echo "Robot Framework exit code: $ROBOT_EXIT_CODE"
                    echo 'Allure results:'
                    find "$ALLURE_RESULTS_DIR" -maxdepth 1 -type f -printf '%f\n' | sort
                '''
            }
        }
    }

    post {
        always {
            script {
                if (fileExists("${env.RESULTS_DIR}/robot_exit_code.txt")) {
                    int robotExitCode = readFile("${env.RESULTS_DIR}/robot_exit_code.txt").trim().toInteger()
                    if (robotExitCode > 250) {
                        echo "Robot Framework could not complete normally (exit code ${robotExitCode})."
                        currentBuild.result = 'FAILURE'
                    } else if (robotExitCode > 0) {
                        if (fileExists("${env.RESULTS_DIR}/output.xml")) {
                            echo "Robot Framework reported ${robotExitCode} failed test(s); marking this build unstable."
                            if (currentBuild.currentResult == 'SUCCESS') {
                                currentBuild.result = 'UNSTABLE'
                            }
                        } else {
                            echo "Test runner exited with code ${robotExitCode} before Robot Framework produced output.xml."
                            currentBuild.result = 'FAILURE'
                        }
                    }
                }

                int hasAllureResults = sh(
                    script: "find '${env.ALLURE_RESULTS_DIR}' -maxdepth 1 -type f -name '*-result.json' -print -quit 2>/dev/null | grep -q .",
                    returnStatus: true
                )

                if (hasAllureResults == 0) {
                    try {
                        sh '''#!/bin/bash
                            set -Eeuo pipefail

                            command -v node >/dev/null 2>&1 || {
                                echo 'ERROR: Node.js is required to generate an Allure 3 report.'
                                exit 1
                            }
                            command -v npm >/dev/null 2>&1 || {
                                echo 'ERROR: npm is required to install the Allure 3 CLI.'
                                exit 1
                            }

                            ALLURE_BIN="$WORKSPACE/.allure-cli/node_modules/.bin/allure"
                            if [ ! -x "$ALLURE_BIN" ]; then
                                npm install --prefix "$WORKSPACE/.allure-cli" \
                                    --no-audit --no-fund --silent "allure@$ALLURE_CLI_VERSION"
                            fi
                            "$ALLURE_BIN" --version
                        '''

                        withEnv(["PATH+ALLURE=${env.WORKSPACE}/.allure-cli/node_modules/.bin"]) {
                            allure(
                                allureVersion: '3',
                                includeProperties: false,
                                results: [[path: env.ALLURE_RESULTS_DIR]]
                            )
                        }
                    } catch (Exception e) {
                        echo "Allure report generation failed: ${e.message}"
                        currentBuild.result = 'FAILURE'
                    }
                } else {
                    echo 'No Allure result files were produced; report generation was skipped.'
                }
            }
            archiveArtifacts artifacts: 'results/**', allowEmptyArchive: true, fingerprint: false
        }
        cleanup {
            cleanWs()
        }
    }
}
