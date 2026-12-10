*** Settings ***
Documentation       Authentication test suite for The Internet (Herokuapp) login page.
Resource            ../resources/keywords.resource

Test Setup          Open Login Page
Test Teardown       Close Browser


*** Test Cases ***
Valid Login Test
    [Documentation]    Verifies that login succeeds with valid credentials.
    [Tags]    smoke    positive    login
    Login With Credentials    ${VALID_USERNAME}    ${VALID_PASSWORD}
    Verify User Is Logged In

Valid Logout Test
    [Documentation]    Verifies that an authenticated user can log out cleanly.
    [Tags]    smoke    positive    logout
    Login With Credentials    ${VALID_USERNAME}    ${VALID_PASSWORD}
    Verify User Is Logged In
    Click Logout Button
    Verify User Is Logged Out

Invalid Login Password Test
    [Documentation]    Verifies that login fails with an error message when the password is invalid.
    [Tags]    negative    login
    Login With Credentials    ${VALID_USERNAME}    ${INVALID_PASSWORD}
    Verify Flash Message Should Contain    ${MSG_INVALID_PASSWORD}

Invalid Username And Password Test
    [Documentation]    Verifies that login fails with an error message when both credentials are invalid.
    [Tags]    negative    login
    Login With Credentials    ${INVALID_USERNAME}    ${INVALID_PASSWORD}
    Verify Flash Message Should Contain    ${MSG_INVALID_USERNAME}
