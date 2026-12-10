*** Settings ***
Documentation       REST API test suite for user profile endpoints.
Resource            ../resources/api_keywords.resource

Suite Setup         Create API Session
Suite Teardown      Close API Sessions


*** Test Cases ***
Get Existing User Profile Should Return 200
    [Documentation]    Verifies that requesting an existing user profile returns HTTP 200 with valid user data.
    [Tags]    smoke    positive    api
    ${response}=    Get User Profile    ${EXISTING_USER_ID}    expected_status=200
    Verify User Profile Response    ${response}    ${EXISTING_USER_ID}

Get Nonexistent User Profile Should Return 404
    [Documentation]    Verifies that requesting a nonexistent user profile returns HTTP 404 with an empty payload.
    [Tags]    negative    api
    ${response}=    Get User Profile    ${NONEXISTENT_USER_ID}    expected_status=404
    Verify User Not Found Response    ${response}
