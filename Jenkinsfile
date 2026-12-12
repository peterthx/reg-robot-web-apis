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

                    # เก็บสิทธิ์เจ้าของ Workspace เดิมบน Host เพื่อคืนสิทธิ์ไฟล์ตอนจบงาน
                    HOST_UID=$(stat -c '%u' .)
                    HOST_GID=$(stat -c '%g' .)
                    trap 'chown -R "$HOST_UID:$HOST_GID" "$RESULTS_DIR" "$VENV_DIR" 2>/dev/null || true' EXIT

                    # ติดตั้ง Chromium, ChromeDriver และ Xvfb สำหรับรันเคส UI (test_login.robot)
                    if command -v apt-get >/dev/null 2>&1; then
                        apt-get update -qq
                        apt-get install -y -qq --no-install-recommends chromium chromium-driver xvfb >/dev/null
                    fi

                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip
                    [ -f requirements.txt ] && pip install --no-input -r requirements.txt
                    pip install --no-input robotframework allure-robotframework robotframework-pabot

                    # กรณีโปรเจกต์ใช้ robotframework-browser ให้เตรียม Playwright Chromium เพิ่มเติม
                    if python3 -c "import Browser" 2>/dev/null; then
                        rfbrowser init chromium || true
                    fi

                    # ตรวจสอบตำแหน่งโฟลเดอร์ .robot อัตโนมัติหากไม่พบตาม TEST_PATH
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
                        local use_include="$1"
                        # ส่ง Absolute Path ให้ allure_robotframework เพื่อป้องกันไฟล์หล่นหายตอนรัน Pabot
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

                        if [ "$RUN_PARALLEL" = "true" ] && command -v pabot >/dev/null 2>&1; then
                            echo ">>> Running tests in PARALLEL ($PROCESSES processes) on $TARGET_PATH..."
                            "${runner_prefix[@]}" pabot --processes "$PROCESSES" -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        else
                            echo ">>> Running tests in SEQUENTIAL mode on $TARGET_PATH..."
                            "${runner_prefix[@]}" robot -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        fi
                    }

                    set +e
                    run_robot_suite "$INCLUDE_TAGS"
                    RUN_EXIT=$?
                    set -e

                    # หาก Jenkins ยังจำค่า Tag เดิมที่ไม่มีในโค้ดไว้ (Exit 252) ให้สลับมารันทุกเคสทันที
                    if [ "$RUN_EXIT" -eq 252 ] && [ -n "$INCLUDE_TAGS" ]; then
                        echo ">>> No tests matched tag '$INCLUDE_TAGS'. Retrying all tests..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        ACTIVE_INCLUDE_TAGS=""
                        set +e
                        run_robot_suite ""
                        RUN_EXIT=$?
                        set -e
                    else
                        ACTIVE_INCLUDE_TAGS="$INCLUDE_TAGS"
                    fi

                    echo ">>> Final Robot/Pabot Exit Code: $RUN_EXIT"

                    if [ "$RUN_EXIT" -ge 251 ]; then
                        echo "ERROR: Robot Framework aborted without running tests (Exit Code: $RUN_EXIT)"
                        exit "$RUN_EXIT"
                    fi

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
                            echo ">>> Merging original and rerun results..."
                            rebot --merge \
                                  -d "$ABS_RESULTS_DIR" \
                                  --output output.xml \
                                  --log log.html \
                                  --report report.html \
                                  "$ABS_RESULTS_DIR/output.xml" "$ABS_RESULTS_DIR/rerun.xml" || true
                        fi
                    fi

                    RESULT_COUNT=$(find "$ABS_ALLURE_DIR" -maxdepth 1 -name "*-result.json" | wc -l)
                    echo ">>> Generated Allure test result files: $RESULT_COUNT"

                    # สร้าง environment.properties เฉพาะเมื่อมีไฟล์ *-result.json เกิดขึ้นจริง
                    if [ "$RESULT_COUNT" -gt 0 ]; then
                        cat <<EOF > "$ABS_ALLURE_DIR/environment.properties"
Environment=$ENVIRONMENT
Include_Tags=${ACTIVE_INCLUDE_TAGS:-ALL}
Exclude_Tags=${EXCLUDE_TAGS:-NONE}
Parallel=$RUN_PARALLEL
EOF
                    fi
                '''
            }
        }
    }

    post {
        always {
            script {
                // 1. Publish Robot Framework Report (ครอบ try-catch เพื่อไม่ให้ขัดขวาง Allure)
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

                // 2. Publish Allure Report เฉพาะเมื่อมีไฟล์ *-result.json จริง
                if (sh(script: 'ls "$ALLURE_DIR"/*-result.json 1>/dev/null 2>&1', returnStatus: true) == 0) {
                    allure([
                        commandline: 'allure',
                        includeProperties: false,
                        jdk: '',
                        properties: [],
                        reportBuildPolicy: 'ALWAYS',
                        results: [[path: env.ALLURE_DIR]]
                    ])
                } else {
                    echo "WARNING: ไม่พบไฟล์ผลลัพธ์ *-result.json ใน ${env.ALLURE_DIR} ข้ามการสร้าง Allure Report"
                }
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