// Bastion website: PostHog analytics for the marketing pages only.
//
// The project API key is public by design (it ships in the browser), so the real
// key and host are embedded below: this site has no bundler to read env vars from.
// (.github/workflows/pages.yml can still swap in other values at publish time, but
// only while the constants hold the __NAME__ placeholders.)
//
// Tracking is cookieless: PostHog stores nothing in cookies or local storage,
// and never creates person profiles. Page views are automatic; custom events
// go through window.bastionAnalytics.capture.

'use strict';

const PROJECT_API_KEY = '__POSTHOG_PROJECT_API_KEY__';
const API_HOST = '__POSTHOG_API_HOST__';

function configured(value) {
  return Boolean(value) && !value.startsWith('__');
}

function loadPostHog(token, host) {
  // Official HTML snippet (PostHog JS). Kept inline so the site stays dependency-free.
  !function(t,e){var o,n,p,r;e.__SV||(window.posthog&&window.posthog.__loaded)||(window.posthog=e,e._i=[],e.init=function(i,s,a){function g(t,e){var o=e.split(".");2==o.length&&(t=t[o[0]],e=o[1]),t[e]=function(){t.push([e].concat(Array.prototype.slice.call(arguments,0)))}}p||((p=t.createElement("script")).type="text/javascript",p.crossOrigin="anonymous",p.async=!0,p.src=s.api_host.replace(".i.posthog.com","-assets.i.posthog.com")+"/static/array.js",p.onerror=function(){p=null},(r=t.getElementsByTagName("script")[0]).parentNode.insertBefore(p,r));var u=e;for(void 0!==a?u=e[a]=[]:a="posthog",u.people=u.people||[],Object.defineProperty(u,"toString",{configurable:!0,enumerable:!0,writable:!0,value:function(t){var e="posthog";return"posthog"!==a&&(e+="."+a),t||(e+=" (stub)"),e}}),Object.defineProperty(u.people,"toString",{configurable:!0,enumerable:!0,writable:!0,value:function(){return u.toString(1)+".people (stub)"}}),o="init capture register register_once register_for_session unregister unregister_for_session getFeatureFlag getFeatureFlagResult isFeatureEnabled reloadFeatureFlags updateEarlyAccessFeatureEnrollment getEarlyAccessFeatures on onFeatureFlags onSessionId getSurveys getActiveMatchingSurveys renderSurvey canRenderSurvey getNextSurveyStep identify setPersonProperties group resetGroups setPersonPropertiesForFlags resetPersonPropertiesForFlags setGroupPropertiesForFlags resetGroupPropertiesForFlags reset get_distinct_id getGroups get_session_id get_session_replay_url alias set_config startSessionRecording stopSessionRecording sessionRecordingStarted captureException loadToolbar get_property getSessionProperty createPersonProfile opt_in_capturing opt_out_capturing has_opted_in_capturing has_opted_out_capturing clear_opt_in_out_capturing debug".split(" "),n=0;n<o.length;n++)g(u,o[n]);e._i.push([i,s,a])},e.__SV=1)}(document,window.posthog||[]);

  window.posthog.init(token, {
    api_host: host,
    defaults: '2026-08-30',
    cookieless_mode: 'always',
    person_profiles: 'never',
    // Structured logs: only lines sent through bastionAnalytics.log reach PostHog Logs.
    // console.* autocapture stays off, so the site's other output is not exported.
    logs: {
      serviceName: 'bastion-website',
      environment: location.hostname === 'localhost' || location.hostname === '127.0.0.1' ? 'development' : 'production',
    },
    loaded: () => log('info', 'website analytics ready', { page_path: location.pathname }),
    // Uncaught errors and unhandled promise rejections reach PostHog error tracking.
    capture_exceptions: {
      capture_unhandled_errors: true,
      capture_unhandled_rejections: true,
      capture_console_errors: false,
    },
  });
}

function capture(event, properties) {
  if (!window.posthog || typeof window.posthog.capture !== 'function') return;
  window.posthog.capture(event, properties);
}

// Structured log line for PostHog Logs. A safe no-op until the SDK has loaded.
// level: trace | debug | info | warn | error | fatal. Attributes must not carry user data.
function log(level, body, attributes) {
  try {
    const logger = window.posthog && window.posthog.logger;
    if (logger && typeof logger[level] === 'function') logger[level](body, attributes);
  } catch (error) {
    // Logging must never break the page.
  }
}

// Clicks on links/buttons marked with data-analytics="event_name".
function setUpClickTracking() {
  document.addEventListener('click', (event) => {
    const target = event.target.closest('[data-analytics]');
    if (!target) return;
    const name = target.getAttribute('data-analytics');
    if (!name) return;
    const properties = {};
    const label = target.getAttribute('data-analytics-label');
    if (label) properties.label = label;
    if (target.href) properties.href = target.href;
    capture(name, properties);
  });
}

window.bastionAnalytics = { capture, log };

if (configured(PROJECT_API_KEY) && configured(API_HOST)) {
  loadPostHog(PROJECT_API_KEY, API_HOST);
  setUpClickTracking();
} else if (location.hostname === 'localhost' || location.hostname === '127.0.0.1') {
  // Local preview without the Pages inject: loud so events are not silently missed.
  console.error(
    'POSTHOG_PROJECT_API_KEY / POSTHOG_API_HOST required by PostHog are missing or un-configured, this causes events to be silently missed. This error stops appearing once those repository secrets are injected at publish time.',
  );
}
