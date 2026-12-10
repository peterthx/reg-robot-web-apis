*** Settings ***
Library     Collections
Library     RequestsLibrary
Resource    api_variables.resource


*** Keywords ***
Create API Session
    [Documentation]    Creates a reusable HTTP session with default JSON headers.
    &{headers}=    Create Dictionary    Content-Type=${CONTENT_TYPE}    Accept=${CONTENT_TYPE}
    IF    '${API_KEY}' != ''
        Set To Dictionary    ${headers}    x-api-key=${API_KEY}
    END
    Create Session    ${API_SESSION}    ${BASE_URL}    headers=${headers}    timeout=${REQUEST_TIMEOUT}    verify=${True}

Close API Sessions
    [Documentation]    Closes all active HTTP sessions after suite execution.
    Delete All Sessions

Get User Profile
    [Documentation]    Sends a GET request for a user profile by ID and asserts the expected HTTP status code.
    [Arguments]    ${user_id}    ${expected_status}=200
    ${response}=    GET On Session
    ...    ${API_SESSION}
    ...    ${USERS_ENDPOINT}/${user_id}
    ...    expected_status=${expected_status}
    Should Be Equal As Integers    ${response.status_code}    ${expected_status}
    RETURN    ${response}

Verify User Profile Response
    [Documentation]    Validates that a 200 user profile response contains expected user fields and matching ID.
    [Arguments]    ${response}    ${expected_user_id}
    ${body}=    Set Variable    ${response.json()}
    Dictionary Should Contain Key    ${body}    data
    ${user}=    Get From Dictionary    ${body}    data
    Should Be Equal As Integers    ${user}[id]    ${expected_user_id}
    Dictionary Should Contain Key    ${user}    email
    Dictionary Should Contain Key    ${user}    first_name
    Dictionary Should Contain Key    ${user}    last_name

Verify User Not Found Response
    [Documentation]    Validates that a 404 response returns an empty JSON object.
    [Arguments]    ${response}
    ${body}=    Set Variable    ${response.json()}
    Should Be Empty    ${body}
