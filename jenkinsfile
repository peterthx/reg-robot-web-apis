pipeline {
    agent {
        docker {
            // เลือกใช้ตามประเภทเทส (ตัวอย่างนี้สำหรับ API หรือเพิ่ม Chrome ภายหลัง)
            image 'python:3.12-slim'
            // สำคัญ: ใช้ --shm-size=2g หากมีการรัน Browser ใน Container เพื่อป้องกันแท็บแครช
            args '-u root:root --shm-size=2g'
        }
    }

    options {
        timestamps()
        timeout(time: 90, unit: 'MINUTES') // เผื่อเวลาให้ Regression Suite ที่มักใช้เวลานานกว่าปกติ
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30', artifactNumToKeepStr: '15')) // จำกัดจำนวนประวัติ Build ป้องกัน Disk เต็ม
    }

    // รัน Regression อัตโนมัติทุกวัน ตี 2 เวลาไทย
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
            description: 'รันแบบขนานด้วย Pabot (ต้องติดตั้ง robotframework-pabot ใน requirements.txt)'
        )
        string(
            name: 'PROCESSES',
            defaultValue: '4',
            description: 'จำนวน Process เมื่อเปิดใช้งาน Parallel'
        )
        booleanParam(
            name: 'RERUN_FAILED',
            defaultValue: true,
            description: 'รันซ้ำอัตโนมัติ 1 รอบเฉพาะเคสที่ Fail เพื่อลดปัญหา Flaky Test'
        )
    }

    environment {
        VENV_DIR    = 'venv'
        RESULTS_DIR = 'results'
    }

    stages {
        stage('Checkout Code') {
            steps {
                checkout scm
            }
        }

        stage('Setup Environment & Dependencies') {
            steps {
                sh '''
                    set -e
                    python3 -m venv "$VENV_DIR"
                    . "$VENV_DIR/bin/activate"
                    pip install --no-input --upgrade pip
                    pip install --no-input -r requirements.txt
                '''
            }
        }

        stage('Run Regression Tests') {
            steps {
                // ใช้ Single Quotes (''') และอ่านค่าผ่าน Env Var เพื่อความปลอดภัยและไม่ติดปัญหาเรื่องเว้นวรรคใน Tag
                sh '''
                    set -u
                    . "$VENV_DIR/bin/activate"
                    rm -rf "$RESULTS_DIR" && mkdir -p "$RESULTS_DIR"

                    # ประกอบ Argument แบบ Array เพื่อรองรับ Tag ที่มีเว้นวรรคหรือสัญลักษณ์พิเศษ
                    COMMON_ARGS=(-v "ENV:$ENVIRONMENT")
                    [ -n "$INCLUDE_TAGS" ] && COMMON_ARGS+=(-i "$INCLUDE_TAGS")
                    [ -n "$EXCLUDE_TAGS" ] && COMMON_ARGS+=(-e "$EXCLUDE_TAGS")

                    # ปิด exit-on-error ชั่วคราวเพื่อดัก Exit Code (1-250 คือมีเคส Fail)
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

                    # รันซ้ำเฉพาะเคสที่ Fail (Exit Code 1-250) แล้วรวม Report ด้วย rebot --merge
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

                    # ปล่อยผ่านไปให้ Robot Publisher ใน post ประเมิน Pass/Unstable Threshold
                    exit 0
                '''
            }
        }
    }

    post {
        always {
            script {
                // เช็กก่อนว่ามี output.xml จริง ป้องกัน Error ซ้ำซ้อนหากพังตั้งแต่ Stage ติดตั้ง Dependencies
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
            // เพิ่มคำสั่งแจ้งเตือน Slack / MS Teams / Email ที่นี่
        }
        unstable {
            echo "Regression Build UNSTABLE (มีเคสที่ Fail): ${env.BUILD_URL}"
            // เพิ่มคำสั่งแจ้งเตือน Slack / MS Teams / Email ที่นี่
        }
        cleanup {
            cleanWs()
        }
    }
}
