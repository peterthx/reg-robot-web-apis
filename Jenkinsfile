pipeline {
    // ใช้เครื่อง Host เป็นหลัก เพื่อให้ post -> allure() เรียกใช้ Java/Node ของ Jenkins ได้
    agent any

    options {
        timestamps()
        timeout(time: 90, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30', artifactNumToKeepStr: '15'))
    }

    triggers {
        cron('TZ=Asia/Bangkok\n0 2 * * *')
    }

    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: ['staging', 'uat', 'dev'],
            description: 'เลือก Environment ที่ต้องการรัน Regression Test'
        )
        string(
            name: 'INCLUDE_TAGS',
            defaultValue: '',
            description: 'Tag ที่ต้องการรัน เช่น regression หรือ smoke (เว้นว่างเพื่อรันทั้งหมด)'
        )
        string(
            name: 'EXCLUDE_TAGS',
            defaultValue: 'wip',
            description: 'Tag ที่ต้องการข้าม เช่น wip หรือ flaky'
        )
        string(
            name: 'TEST_PATH',
            defaultValue: 'tests/',
            description: 'โฟลเดอร์หรือไฟล์ .robot ที่ต้องการรัน'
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
                    args '--shm-size=1g'
                    reuseNode true
                }
            }
            steps {
                sh '''#!/bin/bash
                    set -e

                    echo ">>> Checking workspace files..."
                    ls -la

                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip
                    pip install --no-input -r requirements.txt

                    # ยืนยันว่าติดตั้ง robot และ allure-robotframework ครบถ้วน
                    python3 -c "import robot, allure_robotframework; print('Robot & Allure Listener verified!')"

                    rm -rf "$RESULTS_DIR" && mkdir -p "$ALLURE_DIR"

                    COMMON_ARGS=(
                        -v "ENV:$ENVIRONMENT"
                        --listener "allure_robotframework:$ALLURE_DIR"
                    )
                    [ -n "$INCLUDE_TAGS" ] && COMMON_ARGS+=(-i "$INCLUDE_TAGS")
                    [ -n "$EXCLUDE_TAGS" ] && COMMON_ARGS+=(-e "$EXCLUDE_TAGS")

                    set +e
                    if [ "$RUN_PARALLEL" = "true" ] && command -v pabot >/dev/null 2>&1; then
                        echo ">>> Running Regression in PARALLEL ($PROCESSES processes)..."
                        pabot --processes "$PROCESSES" \
                              -d "$RESULTS_DIR" \
                              "${COMMON_ARGS[@]}" \
                              "$TEST_PATH"
                        RUN_EXIT=$?
                    else
                        echo ">>> Running Regression in SEQUENTIAL mode..."
                        robot -d "$RESULTS_DIR" \
                              "${COMMON_ARGS[@]}" \
                              "$TEST_PATH"
                        RUN_EXIT=$?
                    fi
                    set -e

                    echo ">>> Robot/Pabot Exit Code: $RUN_EXIT"

                    # Exit code >= 251 แปลว่าคำสั่งรันพังตั้งแต่ต้น (ไม่พบไฟล์, ไม่พบ Tag หรือ Listener Error)
                    if [ "$RUN_EXIT" -ge 251 ]; then
                        echo "ERROR: Robot Framework aborted without running tests (Exit Code: $RUN_EXIT)"
                        exit "$RUN_EXIT"
                    fi

                    # รันซ้ำเฉพาะเคสที่ Fail (Exit code 1 - 250)
                    if [ "$RERUN_FAILED" = "true" ] && [ "$RUN_EXIT" -ge 1 ] && [ "$RUN_EXIT" -le 250 ] && [ -f "$RESULTS_DIR/output.xml" ]; then
                        echo ">>> Detected $RUN_EXIT failed test(s). Re-running failed cases..."
                        set +e
                        robot --rerunfailed "$RESULTS_DIR/output.xml" \
                              -d "$RESULTS_DIR" \
                              --output rerun.xml \
                              "${COMMON_ARGS[@]}" \
                              "$TEST_PATH"
                        set -e

                        if [ -f "$RESULTS_DIR/rerun.xml" ]; then
                            echo ">>> Merging original and rerun results..."
                            rebot --merge \
                                  -d "$RESULTS_DIR" \
                                  --output output.xml \
                                  --log log.html \
                                  --report report.html \
                                  "$RESULTS_DIR/output.xml" "$RESULTS_DIR/rerun.xml" || true
                        fi
                    fi

                    # สร้าง environment.properties เฉพาะเมื่อมีไฟล์ผลลัพธ์ของ Allure (*-result.json) จริงเท่านั้น
                    if ls "$ALLURE_DIR"/*-result.json 1>/dev/null 2>&1; then
                        cat <<EOF > "$ALLURE_DIR/environment.properties"
Environment=$ENVIRONMENT
Include_Tags=${INCLUDE_TAGS:-ALL}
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
                // 1. Publish Robot Framework Report
                if (sh(script: 'test -f "$RESULTS_DIR/output.xml"', returnStatus: true) == 0) {
                    robot(
                        outputPath: env.RESULTS_DIR,
                        outputFileName: 'output.xml',
                        reportFileName: 'report.html',
                        logFileName: 'log.html',
                        passThreshold: 100.0,
                        unstableThreshold: 80.0,
                        otherFiles: '**/*.png'
                    )
                } else {
                    echo "WARNING: ไม่พบไฟล์ ${env.RESULTS_DIR}/output.xml"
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