pipeline {
    agent {
        docker {
            image 'python:3.12-slim'
            // เอา -u root:root ออกเพื่อไม่ให้ cleanWs() ติด Permission Denied
            // ลด shm-size เหลือ 1g เพื่อความปลอดภัยสำหรับ VPS ที่ RAM ไม่สูง
            args '--shm-size=1g'
        }
    }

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
            defaultValue: 'regression',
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
            description: 'จำนวน Process เมื่อเปิดใช้งาน Parallel (แนะนำ 2-4 ตามจำนวน CPU ของ VPS)'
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
        HOME        = "${WORKSPACE}" // ป้องกัน pip cache เขียนไฟล์ไม่ได้เมื่อไม่รันเป็น root
    }

    stages {
        // ลบ stage('Checkout Code') ออก เพราะ Declarative Pipeline ทำ Checkout บน Host ให้แล้วก่อนเข้า Docker

        stage('Setup Environment & Dependencies') {
            steps {
                sh '''#!/bin/bash
                    set -e
                    python3 -m venv "$VENV_DIR"
                    source "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip
                    pip install --no-input -r requirements.txt
                '''
            }
        }

        stage('Run Regression Tests') {
            steps {
                sh '''#!/bin/bash
                    set -u
                    source "$VENV_DIR/bin/activate"
                    rm -rf "$RESULTS_DIR" && mkdir -p "$RESULTS_DIR"

                    COMMON_ARGS=(-v "ENV:$ENVIRONMENT")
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

                    if [ "$RERUN_FAILED" = "true" ] && [ "$RUN_EXIT" -ge 1 ] && [ "$RUN_EXIT" -le 250 ] && [ -f "$RESULTS_DIR/output.xml" ]; then
                        echo ">>> Detected $RUN_EXIT failed test(s). Re-running failed cases..."
                        robot --rerunfailed "$RESULTS_DIR/output.xml" \
                              -d "$RESULTS_DIR" \
                              --output rerun.xml \
                              "${COMMON_ARGS[@]}" \
                              "$TEST_PATH"

                        if [ -f "$RESULTS_DIR/rerun.xml" ]; then
                            echo ">>> Merging original and rerun results..."
                            rebot --merge \
                                  -d "$RESULTS_DIR" \
                                  --output output.xml \
                                  --log log.html \
                                  --report report.html \
                                  "$RESULTS_DIR/output.xml" "$RESULTS_DIR/rerun.xml"
                        fi
                    fi

                    exit 0
                '''
            }
        }
    }

    post {
        always {
            script {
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
                    echo "WARNING: ไม่พบไฟล์ ${env.RESULTS_DIR}/output.xml ข้ามขั้นตอนการ Publish Report"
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
