*** Variables ***
${BASE_URL}                 %{BASE_URL=https://reqres.in/api}
${API_KEY}                  %{API_KEY=}
${API_SESSION}              api
${CONTENT_TYPE}             application/json
${REQUEST_TIMEOUT}          10

# Endpoints
${USERS_ENDPOINT}           /users

# Test Data
${EXISTING_USER_ID}         12
${NONEXISTENT_USER_ID}      1234
