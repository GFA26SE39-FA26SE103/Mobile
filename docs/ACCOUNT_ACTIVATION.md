# Initial account password

Admin-issued credentials are handled by the real HTTP authentication path. A login response with `passwordChangeRequired=true` is not an authenticated session. The app keeps only its restricted setup proof in `FirstPasswordRequired` memory, redirects all routes to `/first-password`, and does not call `/auth/me`, register push, fetch work, or save a session until the user later signs in normally.

The initial-password form POSTs `{token,password,confirmPassword}` to `/api/auth/first-password`. A successful update returns to sign-in. Expired/superseded proofs and network errors are shown without granting work access. Restarting the app discards the proof; the user signs in again with their latest temporary password. The password can be shown/hidden, requires at least 8 characters and a special character, and is capped at 128 without showing a technical counter.

Requires the Backend V23 UserAccount activation columns/status and coordinated rollout. This source change does not build APK/iOS packages, apply SQL or establish live Android acceptance. The build owner must include these changes in the next Android build; existing deployed APKs do not gain the screen automatically.
