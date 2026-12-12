pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 90, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10', artifactNumToKeepStr: '1'))
    }

    triggers {
        cron('TZ=Asia/Bangkok\n0 2 * * *')
    }

    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: ['staging', 'uat', 'dev'],
            description: 'เลือก Environment ที่ต้องการรันเทส'
        )
        choice(
            name: 'INCLUDE_TAGS',
            choices: ['', 'smoke', 'api', 'login', 'logout', 'positive', 'negative'],
            description: 'เลือก Tag ที่ต้องการรัน (ค่าว่าง = รันทั้งหมด 6 เคส)'
        )
        string(
            name: 'EXCLUDE_TAGS',
            defaultValue: 'wip',
            description: 'Tag ที่ต้องการข้าม เช่น wip หรือ flaky'
        )
        string(
            name: 'TEST_PATH',
            defaultValue: 'tests/',
            description: 'โฟลเดอร์เก็บไฟล์ .robot (เช่น tests/)'
        )
        booleanParam(
            name: 'RUN_PARALLEL',
            defaultValue: false,
            description: 'รันแบบขนานด้วย Pabot (แนะนำให้ปิดไว้เพื่อให้ Allure Listener เขียนครบทุกเคส)'
        )
        string(
            name: 'PROCESSES',
            defaultValue: '2',
            description: 'จำนวน Process เมื่อเปิดใช้งาน Parallel'
        )
        booleanParam(
            name: 'RERUN_FAILED',
            defaultValue: true,
            description: 'รันซ้ำอัตโนมัติ 1 รอบเฉพาะเคสที่ Fail'
        )
    }

    environment {
        VENV_DIR    = 'venv'
        RESULTS_DIR = 'results'
        ALLURE_DIR  = 'results/allure-results'
        HOME        = "${WORKSPACE}"
    }

    stages {
        stage('Setup & Run Tests') {
            agent {
                docker {
                    image 'python:3.12-slim'
                    args '--shm-size=1g -u root:root'
                    reuseNode true
                }
            }
            steps {
                sh '''#!/bin/bash
                    set -e

                    HOST_UID=$(stat -c '%u' .)
                    HOST_GID=$(stat -c '%g' .)
                    trap 'chmod -R 777 "$RESULTS_DIR" 2>/dev/null || true; chown -R "$HOST_UID:$HOST_GID" "$RESULTS_DIR" "$VENV_DIR" 2>/dev/null || true' EXIT

                    echo "=== [1/4] Installing Browser & Xvfb ==="
                    if command -v apt-get >/dev/null 2>&1; then
                        (DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
                         DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends chromium chromium-driver xvfb ca-certificates >/dev/null) || \
                         echo "WARNING: ข้ามการติดตั้ง Chromium/Xvfb"
                    fi

                    echo "=== [2/4] Setting up Python Virtualenv ==="
                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip

                    # ติดตั้งแพ็กเกจหลักที่จำเป็นให้ครบก่อน เพื่อไม่ให้ requirements.txt ทำสคริปต์พังกลางคัน
                    pip install --no-input \
                        robotframework \
                        allure-robotframework \
                        robotframework-pabot \
                        robotframework-requests \
                        robotframework-seleniumlibrary \
                        robotframework-jsonlibrary

                    if [ -f requirements.txt ]; then
                        pip install --no-input -r requirements.txt || echo "WARNING: บางแพ็กเกจใน requirements.txt ติดตั้งไม่สำเร็จ จะรันต่อด้วยแพ็กเกจหลัก"
                    fi

                    echo "=== [3/4] Locating .robot Test Files ==="
                    TARGET_PATH="$TEST_PATH"
                    if [ ! -e "$TARGET_PATH" ]; then
                        FIRST_ROBOT_FILE=$(find . -maxdepth 4 -name "*.robot" -not -path "./$VENV_DIR/*" -not -path "./$RESULTS_DIR/*" | head -n 1)
                        if [ -n "$FIRST_ROBOT_FILE" ]; then
                            TARGET_PATH=$(dirname "$FIRST_ROBOT_FILE")
                            echo ">>> Auto-detected test directory: $TARGET_PATH"
                        else
                            echo "ERROR: ไม่พบไฟล์ .robot ใน Workspace"
                            exit 1
                        fi
                    fi

                    ABS_RESULTS_DIR="$(pwd)/$RESULTS_DIR"
                    ABS_ALLURE_DIR="$(pwd)/$ALLURE_DIR"
                    rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"

                    run_robot_suite() {
                        local mode="$1"
                        local use_include="$2"
                        local args=(
                            --nostatusrc
                            -v "ENV:$ENVIRONMENT"
                            --listener "allure_robotframework:$ABS_ALLURE_DIR"
                        )
                        [ -n "$use_include" ] && args+=(-i "$use_include")
                        [ -n "$EXCLUDE_TAGS" ] && args+=(-e "$EXCLUDE_TAGS")

                        local runner_prefix=()
                        if command -v xvfb-run >/dev/null 2>&1; then
                            runner_prefix=(xvfb-run -a --server-args="-screen 0 1920x1080x24")
                        fi

                        if [ "$mode" = "parallel" ] && command -v pabot >/dev/null 2>&1; then
                            echo ">>> Running PARALLEL ($PROCESSES processes) on $TARGET_PATH..."
                            "${runner_prefix[@]}" pabot --processes "$PROCESSES" -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        else
                            echo ">>> Running SEQUENTIAL robot on $TARGET_PATH..."
                            "${runner_prefix[@]}" robot -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        fi
                    }

                    echo "=== [4/4] Executing Robot Framework ==="
                    ACTIVE_INCLUDE_TAGS="$INCLUDE_TAGS"
                    RUN_MODE="sequential"
                    [ "$RUN_PARALLEL" = "true" ] && RUN_MODE="parallel"

                    set +e
                    run_robot_suite "$RUN_MODE" "$ACTIVE_INCLUDE_TAGS"
                    RUN_EXIT=$?
                    set -e

                    # หากติด Tag ค้างที่ไม่มีในโค้ด (Exit 252) ให้สลับมารันทั้งหมดทันที
                    if [ "$RUN_EXIT" -eq 252 ] && [ -n "$ACTIVE_INCLUDE_TAGS" ]; then
                        echo ">>> No tests matched tag '$ACTIVE_INCLUDE_TAGS'. Retrying all tests..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        ACTIVE_INCLUDE_TAGS=""
                        set +e
                        run_robot_suite "$RUN_MODE" ""
                        RUN_EXIT=$?
                        set -e
                    fi

                    # เช็กจำนวนไฟล์ *-result.json หากเป็น 0 และรันแบบ parallel ให้สลับมารัน robot ปกติทันที
                    RESULT_COUNT=$(find "$ABS_ALLURE_DIR" -maxdepth 1 -name "*-result.json" 2>/dev/null | wc -l)
                    if [ "$RESULT_COUNT" -eq 0 ] && [ "$RUN_MODE" = "parallel" ]; then
                        echo ">>> Parallel run generated 0 Allure files. Falling back to sequential robot..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        set +e
                        run_robot_suite "sequential" "$ACTIVE_INCLUDE_TAGS"
                        RUN_EXIT=$?
                        set -e
                    fi

                    # รันซ้ำเฉพาะเคสที่ Fail (หากมี)
                    if [ "$RERUN_FAILED" = "true" ] && [ -f "$ABS_RESULTS_DIR/output.xml" ]; then
                        FAILED_COUNT=$(python3 -c "from robot.api import ExecutionResult; r=ExecutionResult('$ABS_RESULTS_DIR/output.xml'); print(r.statistics.total.failed)" 2>/dev/null || echo "0")
                        if [ "$FAILED_COUNT" -gt 0 ]; then
                            echo ">>> Detected $FAILED_COUNT failed test(s). Re-running failed cases..."
                            RERUN_ARGS=(--nostatusrc -v "ENV:$ENVIRONMENT" --listener "allure_robotframework:$ABS_ALLURE_DIR")
                            [ -n "$ACTIVE_INCLUDE_TAGS" ] && RERUN_ARGS+=(-i "$ACTIVE_INCLUDE_TAGS")
                            [ -n "$EXCLUDE_TAGS" ] && RERUN_ARGS+=(-e "$EXCLUDE_TAGS")

                            RUNNER_PREFIX=()
                            command -v xvfb-run >/dev/null 2>&1 && RUNNER_PREFIX=(xvfb-run -a --server-args="-screen 0 1920x1080x24")

                            set +e
                            "${RUNNER_PREFIX[@]}" robot --rerunfailed "$ABS_RESULTS_DIR/output.xml" \
                                  -d "$ABS_RESULTS_DIR" \
                                  --output rerun.xml \
                                  "${RERUN_ARGS[@]}" \
                                  "$TARGET_PATH"
                            set -e

                            if [ -f "$ABS_RESULTS_DIR/rerun.xml" ]; then
                                rebot --merge \
                                      -d "$ABS_RESULTS_DIR" \
                                      --output output.xml \
                                      --log log.html \
                                      --report report.html \
                                      "$ABS_RESULTS_DIR/output.xml" "$ABS_RESULTS_DIR/rerun.xml" || true
                            fi
                        fi
                    fi

                    echo ">>> Files inside $ABS_ALLURE_DIR:"
                    ls -la "$ABS_ALLURE_DIR"

                    cat <<EOF > "$ABS_ALLURE_DIR/environment.properties"
Environment=$ENVIRONMENT
Include_Tags=${ACTIVE_INCLUDE_TAGS:-ALL}
Exclude_Tags=${EXCLUDE_TAGS:-NONE}
Parallel=$RUN_PARALLEL
EOF
                '''
            }
        }
    }

    post {
        always {
            script {
                if (sh(script: 'test -f "$RESULTS_DIR/output.xml"', returnStatus: true) == 0) {
                    try {
                        robot(
                            outputPath: env.RESULTS_DIR,
                            outputFileName: 'output.xml',
                            reportFileName: 'report.html',
                            logFileName: 'log.html',
                            passThreshold: 100.0,
                            unstableThreshold: 80.0,
                            otherFiles: '**/*.png'
                        )
                    } catch (Exception e) {
                        echo "INFO: ข้าม Robot Framework Plugin (${e.message})"
                    }
                }

                sh 'mkdir -p "$ALLURE_DIR"'
                allure([
                    commandline: 'allure',
                    includeProperties: false,
                    jdk: '',
                    properties: [],
                    reportBuildPolicy: 'ALWAYS',
                    results: [[path: env.ALLURE_DIR]]
                ])
            }
        }
        failure {
            echo "Regression Build FAILED: ${env.BUILD_URL}"
        }
        unstable {
            echo "Regression Build UNSTABLE: ${env.BUILD_URL}"
        }
        cleanup {
            cleanWs()
        }
    }
}