pipeline {
    // ใช้ Jenkins Host เป็นหลัก เพื่อให้ขั้นตอน post -> allure() เรียกใช้ Allure 3.33.0 / Node.js บนเครื่องได้
    agent any

    options {
        timestamps()
        timeout(time: 60, unit: 'MINUTES')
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
            description: 'เลือก Tag ที่ต้องการรัน (ค่าว่าง = รันทั้งหมด 6 Test Cases)'
        )
        string(
            name: 'EXCLUDE_TAGS',
            defaultValue: 'wip',
            description: 'Tag ที่ต้องการข้าม เช่น wip หรือ flaky'
        )
        string(
            name: 'TEST_PATH',
            defaultValue: 'tests/',
            description: 'โฟลเดอร์เก็บไฟล์ .robot (ระบบจะค้นหาอัตโนมัติหากไม่พบตาม Path นี้)'
        )
        booleanParam(
            name: 'RUN_PARALLEL',
            defaultValue: false,
            description: 'รันแบบขนานด้วย Pabot (ปิดไว้เป็นค่าเริ่มต้นเพื่อให้ Allure เก็บผลครบทุกเคส)'
        )
        string(
            name: 'PROCESSES',
            defaultValue: '2',
            description: 'จำนวน Process เมื่อเปิดใช้งาน Parallel'
        )
        booleanParam(
            name: 'RERUN_FAILED',
            defaultValue: false,
            description: 'เปิดเมื่อต้องการให้รันซ้ำเฉพาะเคสที่ Fail อัตโนมัติ 1 รอบ'
        )
    }

    environment {
        VENV_DIR    = 'venv'
        RESULTS_DIR = 'results'
        ALLURE_DIR  = 'results/allure-results'
        HOME        = "${WORKSPACE}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Execute Robot Tests') {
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

                    echo "=== [1/4] Installing Chromium & Xvfb for Browser Tests ==="
                    if command -v apt-get >/dev/null 2>&1; then
                        (DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
                         DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends chromium chromium-driver xvfb ca-certificates >/dev/null) || \
                         echo "WARNING: ติดตั้ง Chromium/Xvfb ไม่สำเร็จ (เฉพาะเคส API จะยังรันได้ตามปกติ)"
                    fi

                    echo "=== [2/4] Preparing Python Environment ==="
                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip

                    # ติดตั้งแพ็กเกจหลักสำหรับ API, Browser UI และ Allure Listener
                    pip install --no-input \
                        robotframework \
                        allure-robotframework \
                        robotframework-pabot \
                        robotframework-requests \
                        robotframework-seleniumlibrary \
                        robotframework-jsonlibrary

                    if [ -f requirements.txt ]; then
                        pip install --no-input -r requirements.txt || echo "WARNING: บางแพ็กเกจใน requirements.txt ติดตั้งไม่สำเร็จ จะดำเนินการต่อด้วยแพ็กเกจหลัก"
                    fi

                    # ตรวจสอบว่าโมดูล allure_robotframework พร้อมใช้งานจริง
                    python3 -c "import robot, allure_robotframework; print('Verified Robot Framework & Allure Listener!')"

                    echo "=== [3/4] Locating .robot Test Suites ==="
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
                            echo ">>> Running in PARALLEL ($PROCESSES processes) on $TARGET_PATH..."
                            "${runner_prefix[@]}" pabot --processes "$PROCESSES" -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        else
                            echo ">>> Running in SEQUENTIAL mode on $TARGET_PATH..."
                            "${runner_prefix[@]}" robot -d "$ABS_RESULTS_DIR" "${args[@]}" "$TARGET_PATH"
                        fi
                    }

                    echo "=== [4/4] Running Test Cases (Success & Failed Capture) ==="
                    ACTIVE_INCLUDE_TAGS="$INCLUDE_TAGS"
                    RUN_MODE="sequential"
                    [ "$RUN_PARALLEL" = "true" ] && RUN_MODE="parallel"

                    set +e
                    run_robot_suite "$RUN_MODE" "$ACTIVE_INCLUDE_TAGS"
                    RUN_EXIT=$?
                    set -e

                    # กรณี Jenkins จำค่า Tag เก่าที่ไม่มีในโค้ดไว้ (Exit 252) ให้สลับมารันทั้งหมดทันที
                    if [ "$RUN_EXIT" -eq 252 ] && [ -n "$ACTIVE_INCLUDE_TAGS" ]; then
                        echo ">>> Tag '$ACTIVE_INCLUDE_TAGS' matched 0 tests. Retrying all test cases..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        ACTIVE_INCLUDE_TAGS=""
                        set +e
                        run_robot_suite "$RUN_MODE" ""
                        RUN_EXIT=$?
                        set -e
                    fi

                    # หากรัน Parallel แล้วไม่ได้ไฟล์ผลลัพธ์ Allure ให้สลับมารัน Sequential อัตโนมัติ
                    RESULT_COUNT=$(find "$ABS_ALLURE_DIR" -maxdepth 1 -name "*-result.json" 2>/dev/null | wc -l)
                    if [ "$RESULT_COUNT" -eq 0 ] && [ "$RUN_MODE" = "parallel" ]; then
                        echo ">>> Parallel mode produced 0 Allure results. Retrying in sequential mode..."
                        rm -rf "$ABS_RESULTS_DIR" && mkdir -p "$ABS_ALLURE_DIR"
                        set +e
                        run_robot_suite "sequential" "$ACTIVE_INCLUDE_TAGS"
                        RUN_EXIT=$?
                        set -e
                    fi

                    echo ">>> Robot Execution Exit Code: $RUN_EXIT"

                    # Exit Code >= 251 แปลว่าคำสั่งรันพังตั้งแต่ต้น (เช่น Syntax ผิด หรือหาไฟล์ไม่เจอ)
                    if [ "$RUN_EXIT" -ge 251 ]; then
                        echo "ERROR: Robot Framework aborted before executing tests (Exit Code: $RUN_EXIT)"
                        exit "$RUN_EXIT"
                    fi

                    # รันซ้ำเฉพาะเคสที่ Fail หากเปิดใช้งาน RERUN_FAILED=true
                    if [ "$RERUN_FAILED" = "true" ] && [ "$RUN_EXIT" -ge 1 ] && [ "$RUN_EXIT" -le 250 ] && [ -f "$ABS_RESULTS_DIR/output.xml" ]; then
                        echo ">>> Detected $RUN_EXIT failed test(s). Re-running failed test cases..."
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
                        RUN_EXIT=$?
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

                    # บันทึกจำนวนเคสที่ Fail ไว้ให้ Jenkins ใช้ตั้งสถานะ Build หลังสร้าง Report เสร็จ
                    echo "$RUN_EXIT" > "$ABS_RESULTS_DIR/robot_exit_code.txt"

                    # สร้างไฟล์ environment.properties สำหรับแสดงข้อมูลบนหน้า Allure Overview
                    cat <<EOF > "$ABS_ALLURE_DIR/environment.properties"
Environment=$ENVIRONMENT
Include_Tags=${ACTIVE_INCLUDE_TAGS:-ALL}
Exclude_Tags=${EXCLUDE_TAGS:-NONE}
Execution_Mode=$RUN_MODE
EOF

                    echo ">>> Generated Allure result files:"
                    ls -la "$ABS_ALLURE_DIR"
                '''
            }
        }
    }

    post {
        always {
            script {
                // 1. สร้างและแสดงผล Allure Report (รวมทั้งเคสที่ Passed และ Failed)
                sh 'mkdir -p "$ALLURE_DIR"'
                allure([
                    commandline: 'allure',
                    includeProperties: false,
                    jdk: '',
                    properties: [],
                    reportBuildPolicy: 'ALWAYS',
                    results: [[path: env.ALLURE_DIR]]
                ])

                // 2. ส่งผลเข้า Robot Framework Plugin (หากติดตั้งไว้บน Jenkins)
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

                // 3. กำหนดสถานะ Jenkins Build ตามผลการ Execute จริง (ไม่บังคับเขียวหลอกเมื่อมีเคส Fail)
                if (fileExists("${env.RESULTS_DIR}/robot_exit_code.txt")) {
                    def failedCount = readFile("${env.RESULTS_DIR}/robot_exit_code.txt").trim().toInteger()
                    if (failedCount > 0) {
                        echo ">>> พบ Test Case ที่ Failed จำนวน ${failedCount} เคส — ดูรายละเอียดได้ในเมนู Allure Report"
                        currentBuild.result = 'UNSTABLE'
                    }
                }
            }
        }
        cleanup {
            cleanWs()
        }
    }
}
