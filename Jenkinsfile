// Copyright (C) Advanced Micro Devices, Inc.
// SPDX-License-Identifier: MIT
//
// Runs the RTL (abc) and HLS (hbc) tests of all kernels with the AMD tools on the build agents.

node('finn-build || built-in') {
    stage('Clone repository') {
        checkout scm
    }
    withEnv([
        'LC_ALL=C',
        'LANG=C',
        "TOOLS=/proj/xbuilds/2026.1_released/installs/lin64/2026.1",
        "HOME=${env.WORKSPACE}"
    ]) {
        parallel rtl: {
            stage('RTL') {
                sh '. ${TOOLS}/Vivado/settings64.sh && rtl/run_tests.sh sim'
            }
        }, hls: {
            stage('HLS') {
                sh '. ${TOOLS}/Vitis/settings64.sh && hls/run_tests.sh'
            }
        }
    }
}
