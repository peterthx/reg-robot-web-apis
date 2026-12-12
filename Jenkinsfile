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
            defaultValue: true,
            description: 'รันแบบขนานด้วย Pabot'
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
        stage('Setup & Run Regression Tests') {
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
                    trap 'chown -R "$HOST_UID:$HOST_GID" "$RESULTS_DIR" "$VENV_DIR" 2>/dev/null || true' EXIT

                    echo ">>> Workspace files:"
                    ls -la

                    # ติดตั้ง Chromium และ Xvfb แบบไม่ให้ขัดขวางการทำงานหลักหากติดตั้งไม่ได้
                    if command -v apt-get >/dev/null 2>&1; then
                        (apt-get update -qq && apt-get install -y -qq --no-install-recommends chromium chromium-driver xvfb >/dev/null) || echo "WARNING: ติดตั้ง Chromium/Xvfb ไม่สำเร็จ จะรันเฉพาะส่วนที่ไม่ใช้ Browser"
                    fi

                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip
                    [ -f requirements.txt ] && pip install --no-input -r requirements.txt
                    pip install --no-input robotframework allure-robotframework robotframework-pabot

                    echo ">>> Installed Robot & Allure versions:"
                    robot --version || true
                    pip show allure-robotframework | grep -E "Name:|Version:" || true

                    # ตรวจสอบตำแหน่งโฟลเดอร์ .robot อัตโนมัติ
                    TARGET_PATH="$TEST_PATH"
                    if [ ! -e "$TARGET_PATH" ]; then
                        FIRST_ROBOT_FILE=$(find . -maxdepth 3 -name "*.robot" -not -path "./$VENV_DIR/*" -not -path "./$RESULTS_DIR/*" | head -n 1)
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
                            echo ">>> Running tests in PARALLEL ($PROCESSES processes) on $TARGET_PATH..."
                            "${runner_prefix[@]}" pabot --processes "$PROCESSES" -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        else
                            echo ">>> Running tests in SEQUENTIAL mode on $TARGET_PATH..."
                            "${runner_prefix[@]}" robot -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        fi
                    }

                    ACTIVE_INCLUDE_TAGS="$INCLUDE_TAGS"
                    RUN_MODE="sequential"
                    [ "$RUN_PARALLEL" = "true" ] && RUN_MODE="parallel"

                    set +e
                    run_robot_suite "$RUN_MODE" "$ACTIVE_INCLUDE_TAGS"
                    RUN_EXIT=$?
                    set -e

                    # หากติด Tag ค้างที่ไม่มีในโค้ด (Exit 252) ให้สลับมารันทุกเคสทันที
                    if [ "$RUN_EXIT" -eq 252 ] && [ -n "$ACTIVE_INCLUDE_TAGS" ]; then
                        echo ">>> No tests matched tag '$ACTIVE_INCLUDE_TAGS'. Retrying all tests..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        ACTIVE_INCLUDE_TAGS=""
                        set +e
                        run_robot_suite "$RUN_MODE" ""
                        RUN_EXIT=$?
                        set -e
                    fi

                    # หาก Pabot พัง (Exit >= 251) ให้สลับมารันด้วย robot ปกติเป็นตัวสำรอง
                    if [ "$RUN_EXIT" -ge 251 ] && [ "$RUN_MODE" = "parallel" ]; then
                        echo ">>> Pabot failed (Exit $RUN_EXIT). Falling back to standard robot..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        set +e
                        run_robot_suite "sequential" "$ACTIVE_INCLUDE_TAGS"
                        RUN_EXIT=$?
                        set -e
                    fi

                    echo ">>> Final Robot/Pabot Exit Code: $RUN_EXIT"

                    # รันซ้ำเฉพาะเคสที่ Fail (Exit code 1 - 250)
                    if [ "$RERUN_FAILED" = "true" ] && [ "$RUN_EXIT" -ge 1 ] && [ "$RUN_EXIT" -le 250 ] && [ -f "$ABS_RESULTS_DIR/output.xml" ]; then
                        echo ">>> Detected $RUN_EXIT failed test(s). Re-running failed cases..."
                        RERUN_ARGS=(-v "ENV:$ENVIRONMENT" --listener "allure_robotframework:$ABS_ALLURE_DIR")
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

                    RESULT_COUNT=$(find "$ABS_ALLURE_DIR" -maxdepth 1 -name "*-result.json" 2>/dev/null | wc -l)
                    echo ">>> Generated Allure test result files: $RESULT_COUNT"

                    cat <<EOF > "$ABS_ALLURE_DIR/environment.properties"
Environment=$ENVIRONMENT
Include_Tags=${ACTIVE_INCLUDE_TAGS:-ALL}
Exclude_Tags=${EXCLUDE_TAGS:-NONE}
Parallel=$RUN_PARALLEL
EOF

                    if [ "$RUN_EXIT" -ge 251 ]; then
                        exit "$RUN_EXIT"
                    fi
                '''
            }
        }
    }

    post {
        always {
            script {
                // 1. Publish Robot Framework Report (หากติดตั้ง Plugin ไว้)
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

                // 2. สร้างโฟลเดอร์รองรับไว้เสมอและสั่ง Publish Allure Report ทุกครั้งหลังรันจบ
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