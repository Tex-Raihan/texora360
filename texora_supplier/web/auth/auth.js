// Shared client for backend2's public auth endpoints
// (backend2/routes/routes.go: POST /login, POST /register, POST /forget_password).
//
// On a successful login the tokens are written where the Flutter app's
// AuthStorage (texora360/lib/services/auth_storage.dart) reads them:
// shared_preferences on web keeps every key under a `flutter.` prefix in
// localStorage, with the value JSON-encoded. Writing the same shape here
// means the app boots already signed in — that's what web/index.html's auth
// gate checks before it loads the bundle.

(function () {
  'use strict';

  // Same default as texora360/lib/config/api_config.dart. Override for a
  // deployed backend either with ?api=<base> once (it is remembered) or by
  // setting `texora360.apiBaseUrl` in localStorage.
  // Picked automatically: the local backend when this page is served from
  // this machine (flutter run on localhost), the staging backend anywhere
  // else — no manual switch before running or deploying.
  var LOCAL_API_BASE = 'http://localhost:8080/api/v0.1';
  var STAGING_API_BASE = 'https://staging.texora360.com/v2-api/v0.1';
  var DEFAULT_API_BASE = isLocalHost(window.location.hostname)
    ? LOCAL_API_BASE
    : STAGING_API_BASE;
  var API_BASE_STORAGE_KEY = 'texora360.apiBaseUrl';

  var PREFS_PREFIX = 'flutter.';
  var KEY_ACCESS_TOKEN = 'auth_access_token';
  var KEY_REFRESH_TOKEN = 'auth_refresh_token';
  var KEY_ROLE = 'auth_role';
  var KEY_NAME = 'auth_name';
  // The same two keys LoginPage uses for its "Remember me" checkbox, so the
  // HTML and in-app sign-in screens remember the same identifier.
  var KEY_REMEMBER_ME = 'login_remember_me';
  var KEY_SAVED_EMPLOYEE = 'login_saved_employee';
  // Older builds also kept the password here in plain text. It is never
  // written any more; the key is only named so it can be wiped from browsers
  // that still have it (see purgeLegacySavedPassword).
  var KEY_LEGACY_SAVED_PASSWORD = 'login_saved_password';

  // Material's visibility_off_outlined / visibility_outlined, the two icons
  // LoginPage toggles between in the password field's suffix.
  var ICON_HIDDEN = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 7c2.76 0 5 2.24 5 5 0 .65-.13 1.26-.36 1.83l2.92 2.92c1.51-1.26 2.7-2.89 3.43-4.75-1.73-4.39-6-7.5-11-7.5-1.4 0-2.74.25-3.98.7l2.16 2.16C10.74 7.13 11.35 7 12 7zM2 4.27l2.28 2.28.46.46C3.08 8.3 1.78 10.02 1 12c1.73 4.39 6 7.5 11 7.5 1.55 0 3.03-.3 4.38-.84l.42.42L19.73 22 21 20.73 3.27 3 2 4.27zM7.53 9.8l1.55 1.55c-.05.21-.08.43-.08.65 0 1.66 1.34 3 3 3 .22 0 .44-.03.65-.08l1.55 1.55c-.67.33-1.41.53-2.2.53-2.76 0-5-2.24-5-5 0-.79.2-1.53.53-2.2zm4.31-.78 3.15 3.15.02-.16c0-1.66-1.34-3-3-3l-.17.01z"/></svg>';
  var ICON_VISIBLE = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>';

  function apiBaseUrl() {
    var fromQuery = new URLSearchParams(window.location.search).get('api');
    if (fromQuery) {
      try { localStorage.setItem(API_BASE_STORAGE_KEY, fromQuery); } catch (e) { /* ignore */ }
      return trimSlash(fromQuery);
    }
    var stored = null;
    try { stored = localStorage.getItem(API_BASE_STORAGE_KEY); } catch (e) { /* ignore */ }
    return trimSlash(stored || DEFAULT_API_BASE);
  }

  // localhost, 127.x.x.x, 0.0.0.0 or ::1: the page runs on this machine.
  function isLocalHost(hostname) {
    var host = (hostname || '').toLowerCase().replace(/^\[|\]$/g, '');
    return host === 'localhost' || host === '0.0.0.0' || host === '::1' ||
      /^127\./.test(host) || /\.localhost$/.test(host);
  }

  function trimSlash(url) {
    return url.charAt(url.length - 1) === '/' ? url.slice(0, -1) : url;
  }

  function setPref(key, value) {
    localStorage.setItem(PREFS_PREFIX + key, JSON.stringify(value));
  }

  function getPref(key) {
    var raw = localStorage.getItem(PREFS_PREFIX + key);
    if (raw === null) return null;
    try { return JSON.parse(raw); } catch (e) { return null; }
  }

  // Persist exactly the four keys AuthStorage.save() writes.
  function saveSession(data) {
    setPref(KEY_ACCESS_TOKEN, data.token);
    setPref(KEY_REFRESH_TOKEN, data.refreshToken);
    if (data.role) setPref(KEY_ROLE, data.role);
    if (data.name) setPref(KEY_NAME, data.name);
  }

  function hasSession() {
    try { return localStorage.getItem(PREFS_PREFIX + KEY_ACCESS_TOKEN) !== null; }
    catch (e) { return false; }
  }

  // Removes a password stored by an older build. Runs when this script loads,
  // so it is gone before any login page reads storage.
  function purgeLegacySavedPassword() {
    try { localStorage.removeItem(PREFS_PREFIX + KEY_LEGACY_SAVED_PASSWORD); }
    catch (e) { /* ignore */ }
  }
  purgeLegacySavedPassword();

  // Returns { email } as last remembered, or null if "Remember me" was off.
  // email can be an empty string if it wasn't stored. Passwords are never
  // remembered.
  function loadRememberedCredentials() {
    try {
      if (getPref(KEY_REMEMBER_ME) !== true) return null;
      var email = getPref(KEY_SAVED_EMPLOYEE);
      return { email: typeof email === 'string' ? email : '' };
    } catch (e) { return null; }
  }

  // Call with (email) when the box is ticked, or (null) when it isn't, which
  // forgets the identifier. Only the email/ID is stored, never the password.
  function saveRememberedCredentials(email) {
    try {
      if (email) {
        setPref(KEY_REMEMBER_ME, true);
        setPref(KEY_SAVED_EMPLOYEE, email);
      } else {
        localStorage.removeItem(PREFS_PREFIX + KEY_REMEMBER_ME);
        localStorage.removeItem(PREFS_PREFIX + KEY_SAVED_EMPLOYEE);
      }
    } catch (e) { /* ignore */ }
  }

  // The Flutter web app lives one directory up from web/auth/.
  function appUrl() {
    return '../index.html';
  }

  async function postJson(path, body) {
    var response;
    try {
      response = await fetch(apiBaseUrl() + path, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        credentials: 'include',
        body: JSON.stringify(body),
      });
    } catch (e) {
      throw new Error('Cannot reach the server at ' + apiBaseUrl() + '. Is backend2 running?');
    }

    var payload = null;
    try { payload = await response.json(); } catch (e) { /* non-JSON body */ }

    if (!response.ok) {
      throw new Error((payload && payload.error) || 'Request failed (' + response.status + ')');
    }
    return payload || {};
  }

  function showMessage(el, text, kind) {
    el.textContent = text;
    el.className = 'message ' + kind;
  }

  function clearMessage(el) {
    el.textContent = '';
    el.className = 'message';
  }

  function wirePasswordToggles() {
    document.querySelectorAll('.toggle-password').forEach(function (button) {
      button.innerHTML = ICON_HIDDEN;
      button.addEventListener('click', function () {
        var input = document.getElementById(button.dataset.target);
        if (!input) return;
        var reveal = input.type === 'password';
        input.type = reveal ? 'text' : 'password';
        button.innerHTML = reveal ? ICON_VISIBLE : ICON_HIDDEN;
        button.setAttribute('aria-label', reveal ? 'Hide password' : 'Show password');
      });
    });
  }

  window.TexoraAuth = {
    apiBaseUrl: apiBaseUrl,
    postJson: postJson,
    saveSession: saveSession,
    hasSession: hasSession,
    loadRememberedCredentials: loadRememberedCredentials,
    saveRememberedCredentials: saveRememberedCredentials,
    appUrl: appUrl,
    showMessage: showMessage,
    clearMessage: clearMessage,
    wirePasswordToggles: wirePasswordToggles,
  };
})();
