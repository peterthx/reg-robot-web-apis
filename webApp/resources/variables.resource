*** Variables ***
${BASE_URL}                     https://the-internet.herokuapp.com/login
${SECURE_URL_PATH}              /secure
${LOGIN_URL_PATH}               /login
${BROWSER}                      chrome
${DEFAULT_TIMEOUT}              10s

# Credentials
${VALID_USERNAME}               tomsmith
${VALID_PASSWORD}               SuperSecretPassword!
${INVALID_USERNAME}             tomholland
${INVALID_PASSWORD}             Password!

# Locators
${TXT_USERNAME}                 id=username
${TXT_PASSWORD}                 id=password
${BTN_LOGIN}                    css=#login button[type="submit"]
${BTN_LOGOUT}                   css=a[href="/logout"]
${LBL_FLASH_MESSAGE}            id=flash

# Expected Messages
${MSG_LOGIN_SUCCESS}            You logged into a secure area!
${MSG_LOGOUT_SUCCESS}           You logged out of the secure area!
${MSG_INVALID_USERNAME}         Your username is invalid!
${MSG_INVALID_PASSWORD}         Your password is invalid!
