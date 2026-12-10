*** Settings ***
Library     SeleniumLibrary
Resource    variables.resource


*** Keywords ***
Open Login Page
    [Documentation]    Opens the browser to the login page and waits until the form is ready.
    Open Browser    ${BASE_URL}    ${BROWSER}
    Maximize Browser Window
    Wait Until Element Is Visible    ${TXT_USERNAME}    timeout=${DEFAULT_TIMEOUT}

Enter Username
    [Documentation]    Enters the given username into the username input field.
    [Arguments]    ${username}
    Wait Until Element Is Visible    ${TXT_USERNAME}    timeout=${DEFAULT_TIMEOUT}
    Input Text    ${TXT_USERNAME}    ${username}

Enter Password
    [Documentation]    Enters the given password securely into the password input field.
    [Arguments]    ${password}
    Wait Until Element Is Visible    ${TXT_PASSWORD}    timeout=${DEFAULT_TIMEOUT}
    Input Password    ${TXT_PASSWORD}    ${password}

Click Login Button
    [Documentation]    Clicks the Login submit button.
    Wait Until Element Is Visible    ${BTN_LOGIN}    timeout=${DEFAULT_TIMEOUT}
    Click Button    ${BTN_LOGIN}

Login With Credentials
    [Documentation]    Submits the login form using the provided username and password.
    [Arguments]    ${username}    ${password}
    Enter Username    ${username}
    Enter Password    ${password}
    Click Login Button

Click Logout Button
    [Documentation]    Clicks the Logout button on the secure area page.
    Wait Until Element Is Visible    ${BTN_LOGOUT}    timeout=${DEFAULT_TIMEOUT}
    Click Element    ${BTN_LOGOUT}

Verify Flash Message Should Contain
    [Documentation]    Verifies that the flash banner is visible and contains the expected text.
    [Arguments]    ${expected_message}
    Wait Until Element Is Visible    ${LBL_FLASH_MESSAGE}    timeout=${DEFAULT_TIMEOUT}
    Element Should Contain    ${LBL_FLASH_MESSAGE}    ${expected_message}

Verify User Is Logged In
    [Documentation]    Verifies successful login via URL, flash message, and visible logout button.
    Location Should Contain    ${SECURE_URL_PATH}
    Verify Flash Message Should Contain    ${MSG_LOGIN_SUCCESS}
    Wait Until Element Is Visible    ${BTN_LOGOUT}    timeout=${DEFAULT_TIMEOUT}

Verify User Is Logged Out
    [Documentation]    Verifies successful logout via URL, flash message, and visible login form.
    Location Should Contain    ${LOGIN_URL_PATH}
    Verify Flash Message Should Contain    ${MSG_LOGOUT_SUCCESS}
    Wait Until Element Is Visible    ${TXT_USERNAME}    timeout=${DEFAULT_TIMEOUT}
