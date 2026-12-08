# Authentication and first-run setup

> **Status:** Implemented. Additional public-deployment security hardening remains pending.

BeenAround connects each user to a self-hosted instance. Before accessing personal travel records, users must sign in or restore an existing session. An empty instance requires an initial administrator account; subsequent accounts can be created by an administrator or through public registration when enabled.

This page describes the user journey. Credential handling, session lifetimes and authorization are covered in [Authentication architecture](../architecture/authentication.md) and [Security architecture](../architecture/security.md).

## Connecting to an instance

Web clients use the application origin by default. Native clients load their saved server address or display **Connect to your server** if no configuration is available.

On native clients:

1. Enter the server origin, including its HTTP or HTTPS scheme and port if needed.
2. Select **Test Connection**. The client checks the server's health and setup status.
3. Once the server is verified, select **Connect to Server** to save the configuration.
4. Continue to administrator setup or authentication, depending on the instance's state.

Both initialized instances and instances requiring initial setup are valid connection targets. Editing the address invalidates the previous connection test. The address must be an origin rather than a URL containing an API path, query, fragment or credentials.

HTTP connections are permitted by the client, but the setup screen warns that credentials and travel data are not encrypted in transit. Use HTTPS for remote access. A successful connection test does not constitute a security assessment or comprehensive version compatibility check.

| Connection outcome | User-facing behavior |
| --- | --- |
| Available | Connection can be saved. |
| Unavailable | Check the address and retry. |
| Incompatible | The address does not appear to host a compatible BeenAround API. |
| Save failed | Retry the connection workflow; the configuration has not been confirmed as saved. |

The address remains editable during testing but not while saving. Outdated probe results are ignored. Native bootstrap recovery supports choosing another server; Web uses its configured origin. Changing servers does not transfer credentials between instances or necessarily revoke a session on the previous instance.

## Application startup

`AppBootstrapCubit` coordinates configuration loading, server probing and entry into the appropriate flow.

| Phase | Outcome |
| --- | --- |
| `initial`, `loading` | Initialize the application. |
| `serverSetup` | Request a server address on native clients. |
| `checking` | Verify the configured instance. |
| `firstRunSetup` | Create the initial administrator. |
| `authentication` | Restore a session or present sign-in. |
| `unavailable` | Offer recovery from connection or configuration-loading failure. |
| `incompatible` | Report an unusable server or configuration. |

Connection failures are distinct from rejected login credentials.

## Initial administrator setup

An instance without users presents **Welcome to BeenAround** and a form for creating its first administrator. This operation is independent of the public registration setting.

| Field | Requirement |
| --- | --- |
| Display name | Required, up to 100 characters after trimming. |
| Username | Required, 3–32 lowercase ASCII letters, digits or underscores after normalization. |
| Email | Optional, up to 320 characters; basic email format validation. |
| Password | Required, 12–1024 characters. |
| Confirm password | Must match the password exactly. |

The client trims the display name and username, lowercases the username and trims the email. An empty email is sent as null. Passwords are not trimmed; confirmation is checked locally and is not submitted to the API.

Select **Create Administrator Account** to submit the form. Duplicate submissions are guarded by the Cubit. The backend checks that no users exist within a write transaction, creates an active administrator and rejects subsequent setup requests. Successful setup leads to sign-in rather than automatically establishing a session.

If another request completes setup first, the form reports that initial setup has already been completed. The current page does not provide a dedicated recovery action for this conflict. Reopening the application allows bootstrap to check the instance again.

## Sign-in

The login page accepts a username or email and password. The identifier is trimmed, must be nonempty and cannot exceed 320 characters. The password must be nonempty and cannot exceed 1024 characters; the minimum length for creating a new password is not imposed on login.

Passwords are obscured by default, with a visibility toggle. Fields, submission, registration navigation and legal links are disabled while login is in progress or awaiting session acceptance.

On success, Web uses the browser-managed session cookie. Native clients persist the refresh credential in platform secure storage before entering the authenticated application. Explore is the initial destination.

| Failure | Feedback |
| --- | --- |
| Invalid credentials or inactive account | Invalid username/email or password. |
| Unavailable server | Unable to connect to the server. Please try again. |
| Unexpected failure, including native session persistence failure | Something went wrong. Please try again. |

The client does not distinguish an unknown account from an incorrect password. A local persistence failure does not establish an authenticated UI session, even if the server has already accepted the login.

## Instance identity and registration availability

The unauthenticated flow loads public instance information independently of the login form. The BeenAround wordmark remains visible; a custom instance name and nonblank description appear alongside it. The default name is BeenAround.

The **Create Account** action is shown only when the public instance request succeeds and confirms that registration is enabled. Loading or failed requests do not enable registration, even if previously loaded branding remains visible. Login remains available independently of this metadata request.

Returning from registration refreshes instance information. If the registration endpoint rejects account creation as disabled, the client invalidates the previous availability result and refreshes it. The backend remains authoritative: a visible registration button is not a guarantee that registration is still permitted.

See [Administration](administration.md) for instance settings and administrator-created accounts.

## Public registration

Public registration is disabled by default. When enabled on an initialized instance, users can select **Create Account** from login.

| Field | Requirement |
| --- | --- |
| Username | Required, 3–32 lowercase ASCII letters, digits or underscores after normalization. |
| Display name | Optional, up to 100 Unicode code points. |
| Email | Optional, up to 320 Unicode code points; basic format validation. |
| Password | Required, 12–1024 Unicode code points. |
| Confirm password | Required and must match exactly. |

The registration validator trims and lowercases usernames and emails, trims display names and converts blank optional values to null. Passwords are preserved exactly. The client checks email structure using an at-sign and a dot in the domain; backend validation remains authoritative.

The form supports platform autofill hints and independent password visibility toggles. Validation runs on submission and subsequently on user interaction. Editing and navigation back to login are disabled during submission. Cancelling registration ends the autofill context without requesting a save.

Successful registration creates an active, non-administrator account without establishing a session. The form requests platform autofill saving, clears both password fields and returns to login with the registered username prefilled and an account-created confirmation. The user must sign in separately.

| Failure | Recovery |
| --- | --- |
| Registration disabled (403) | Return to sign-in; further submissions from the current form are disabled. |
| Identity conflict (409) | Choose an available username or email. |
| Validation failure (422) | Review the entered information. |
| Unavailable (503 or no response) | Try signing in before submitting again. |
| Unexpected response or failure | Try signing in before submitting again. |

The last two cases may leave the outcome uncertain. A request can succeed on the server even when the client cannot confirm it. Registration does not verify email ownership or provide email-based account recovery.

## Session restoration and renewal

The authentication gateway checks for an existing session after bootstrap. Web checks the cookie-backed session. Native clients read the refresh credential scoped to the selected server, renew credentials and retrieve the current identity.

| Outcome | Behavior |
| --- | --- |
| Valid session | Open the authenticated application. |
| No session | Present sign-in. |
| Expired or revoked credentials | Invalidate the session and return to sign-in, subject to successful local cleanup. |
| Server or storage unavailable | Present an unavailable state with retry. |

Native clients can renew credentials after an eligible unauthorized API response. Eligible requests may be replayed once; streaming and multipart bodies are not automatically replayed. Web does not use mobile refresh tokens. Session expiry is fixed rather than extended indefinitely by activity.

Session generation checks protect against stale asynchronous results. They are not a guarantee that every possible concurrent operation has been resolved. See [Authentication architecture](../architecture/authentication.md) for the detailed behavior and remaining concurrency review items.

## Account access and sign-out

The authenticated shell provides Explore, Trips, Map, Statistics and Profile. Changing tabs does not establish a new session.

Profile provides account editing, password changes, active session management and account deletion, alongside preferences and other account features. Users can revoke other sessions individually or together. The current session is ended through **Sign Out** instead.

Sign-out attempts server-side revocation and performs local credential cleanup. It does not delete travel records. A failed remote revocation may leave a server session active; on Web, an uncleared HttpOnly cookie may allow restoration on a later launch. Native secure-storage deletion failure leads to an unavailable state rather than confirmed local sign-out.

See [Profile](profile.md) and [Account management](account-management.md) for these operations and their consequences.

## Privacy and legal information

Privacy Policy and Terms of Use are available from native server setup, login and public registration. These links are disabled during the relevant busy states. The initial administrator setup form currently does not include the same links.

Authentication grants access to the user's own records, not another user's travel history. Application administrators have explicitly authorized management operations; their role does not automatically grant access to personal travel records. See [Privacy](privacy.md) and [Security architecture](../architecture/security.md).

## API entry points

All paths below are relative to `/api/v1`.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/health` | Basic API availability. |
| GET | `/setup/status` | Check whether initial setup is required. |
| POST | `/setup` | Create the initial administrator. |
| GET | `/instance` | Read public instance identity and registration availability. |
| POST | `/auth/register` | Create a regular account. |
| POST | `/auth/login` | Web sign-in. |
| GET | `/auth/me` | Web session identity. |
| POST | `/auth/logout` | Web sign-out. |
| POST | `/auth/mobile/login` | Native sign-in. |
| GET | `/auth/mobile/me` | Native session identity. |
| POST | `/auth/mobile/refresh` | Renew native credentials. |
| POST | `/auth/mobile/logout` | Native sign-out. |
| GET | `/auth/sessions` | List active sessions. |
| DELETE | `/auth/sessions/others` | Revoke other sessions. |
| DELETE | `/auth/sessions/{session_id}` | Revoke a specific other session. |

## Regression testing

Backend integration tests and Flutter Cubit and widget tests should preserve the following behaviors when authentication changes.

| Area | Regression scenarios |
| --- | --- |
| Connection | Valid and invalid origins, HTTP warning, unavailable or incompatible instance, address changes during probing, save failure. |
| Setup | Required fields, optional email, password confirmation, concurrent initialization, no automatic login. |
| Login | Username/email, invalid credentials, unavailable server, secure-storage failure. |
| Registration | Policy disabled, metadata failure, policy change during registration, identity conflicts, uncertain outcome, return to login without password transfer. |
| Sessions | Restoration, expiry, revocation, refresh coordination, origin confinement, bounded replay, stale results and logout failures. |
| Navigation | Busy-state controls, legal links, authenticated shell and server changes. |
| Authorization | Account isolation and administrator-only operations. |

Run the relevant backend and Flutter suites after changes; see [Testing](../development/testing.md).

## Current limitations

Multifactor authentication, social login and email-based password recovery are not part of the current feature. Login rate limiting is configured but not enforced by an identified application mechanism. Comprehensive authentication audit logging and public-deployment hardening remain outstanding.

The initial administrator form uses separate email checks in the page and Cubit, and its fields remain editable during submission. Registration uses a shared validator instead. These differences, the missing legal links in initial setup, and the lack of a dedicated setup-conflict recovery action are candidates for a future consistency review.

## Related documentation

- [Authentication architecture](../architecture/authentication.md)
- [Security architecture](../architecture/security.md)
- [API design](../architecture/api-design.md)
- [Frontend architecture](../architecture/frontend.md)
- [Administration](administration.md)
- [Account management](account-management.md)
- [Profile](profile.md)
- [Privacy](privacy.md)
- [Docker deployment](../deployment/docker.md)
