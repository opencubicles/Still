# Manual validation on a Mac

1. Run `./build.sh`. It should report both architectures, a valid local signature,
   and a passing native self-test. The app should launch with only a blank page.
2. Open Activity Monitor, select Still and the related WebKit processes. Note
   total memory (including WebKit helpers), and compare idle and identical-page
   loads on other browsers. Do not use the app's small executable size as a proxy
   for memory usage.
3. Open a known HTTPS page; check back, forward, reload, Cmd+L, Cmd+N and Cmd+W.
   Open the same website in two private windows with different sessions: they
   should not share first-party cookies. Clear a session and verify the login
   disappears. Quit and relaunch; the page and session should not be restored.
4. Visit a URL with `?utm_source=test&fbclid=abc&keep=1`; only `keep=1` should
   remain. Enter an explicit nonlocal HTTP URL; it should be upgraded to HTTPS.
   Try file://, javascript:, and unsupported top-level schemes; they should be
   rejected. A deliberately invalid TLS certificate must not be accepted.
5. Use a privacy test page or controlled test server with a different-site
   iframe and a third-party cookie. Check server logs and WebKit behavior to
   verify requests don't carry third-party cookies. Test a bundled tracker
   domain against a controlled test page. Toggle lockdown and verify a
   third-party HTTP(S) image or script no longer reaches its origin. First-party
   content should load. Do not assume unknown trackers are blocked.
6. Use a reputable tracking and fingerprinting test (e.g. EFF Cover Your Tracks)
   without signing in to other accounts; interpret its output as a point-in-time
   measurement, not a proof of anonymity. Trackers can be first-party or novel.
7. Use the network monitor of your choice (e.g. Activity Monitor or a local
   network inspector) at launch, idle, and during browsing. Distinguish WebKit,
   macOS system services, DNS and site requests from app-generated telemetry.
   A blank page should not trigger a browser-owned analytics request.
8. Test an ordinary HTTPS file download. Confirm cancel does not save a file.
   Choose a fresh filename, confirm it is saved, and ensure the app doesn't
   automatically open it. Test a save attempt over an existing name; it should
   be refused.
9. Keep a first-party logged-in session open, request camera/microphone access,
   and verify the request is denied. Verify a script-created popup cannot spawn
   another browser window.

If the application fails to compile or an assertion fails, stop and note the
exact compiler error. Do not remove the blocker check to force it to open.
