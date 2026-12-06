import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../public/index.html', import.meta.url), 'utf8');
const app = readFileSync(new URL('../public/app.js', import.meta.url), 'utf8');
const headers = readFileSync(new URL('../public/_headers', import.meta.url), 'utf8');
const serviceWorker = readFileSync(new URL('../public/service-worker.js', import.meta.url), 'utf8');

describe('authentication entry point', () => {
  it('uses one Supabase sign-in handler without a stale CAPTCHA gate', () => {
    expect(html).not.toContain('cf-turnstile');
    expect(html).not.toContain('captcha.js');
    expect(html).not.toContain('challenges.cloudflare.com');
    expect(app.match(/signInWithPassword/g)).toHaveLength(1);
    expect(app).toContain("$('#login').onsubmit=async");
  });

  it('does not allow the retired CAPTCHA provider through CSP', () => {
    expect(headers).not.toContain('challenges.cloudflare.com');
    expect(headers).toContain("frame-src 'none'");
  });

  it('supports password managers and a working pre-login skip link', () => {
    expect(html).toContain('href="#authMain" class="skip-link" id="skipLink"');
    expect(html).toContain('autocomplete="username"');
    expect(html).toContain('autocomplete="current-password"');
    expect(html.match(/autocomplete="new-password"/g)).toHaveLength(3);
    expect(app).toContain("$('#skipLink').href = '#content'");
  });

  it('shows actionable sign-in errors and prevents repeat submissions', () => {
    expect(app).toContain('friendlyAuthError');
    expect(app).toContain('Email or password not recognised');
    expect(app).toContain("button.textContent='Signing in…'");
  });

  it('is installable without caching clinical API data', () => {
    expect(html).toContain('rel="manifest"');
    expect(app).toContain("navigator.serviceWorker.register('/service-worker.js')");
    expect(serviceWorker).toContain("url.pathname.startsWith('/api/')");
    expect(serviceWorker).not.toMatch(/caches\.put\([^\n]*api/);
  });
});
