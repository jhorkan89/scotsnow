/**
 * Cloudflare Pages Function: /api/proxy?url=<encoded_url>
 *
 * Strict allowlist CORS proxy for Scottish ski resort webcams/feeds, SAIS,
 * Met Office RSS, Traffic Scotland snow gates, and ScotSnow's lift_status.json.
 */

const ALLOWED_HOSTS = new Set([
  // Scottish Big 5 resorts & webcams
  'www.cairngormmountain.co.uk',
  'cairngormmountain.co.uk',
  'www.ski-glenshee.co.uk',
  'ski-glenshee.co.uk',
  'www.glencoemountain.co.uk',
  'glencoemountain.co.uk',
  'www.nevisrange.co.uk',
  'nevisrange.co.uk',
  'www.lecht.co.uk',
  'lecht.co.uk',
  'www.winterhighland.info',
  'winterhighland.info',
  'www.snowgatecameras.co.uk',
  'snowgatecameras.co.uk',
  'app.webcam-hd.com',

  // Club hills & dry slopes (catalog logos / feeds)
  'www.lowtherhills.scot',
  'lowtherhills.scot',
  'www.skiweardale.com',
  'skiweardale.com',
  'www.yadmoss.co.uk',
  'yadmoss.co.uk',
  'www.ski-allenheads.co.uk',
  'ski-allenheads.co.uk',
  'www.ldscsnowski.co.uk',
  'ldscsnowski.co.uk',
  'www.everyoneactive.com',

  // Weather, avalanche & roads
  'www.sais.gov.uk',
  'sais.gov.uk',
  'www.metoffice.gov.uk',
  'weather.metoffice.gov.uk',
  'www.traffic.gov.scot',
  'traffic.gov.scot',
  'api.open-meteo.com',

  // Live lift status feed (path-scoped below)
  'raw.githubusercontent.com',
]);

const GITHUB_ALLOWED_PREFIX = '/jhorkan89/scotsnow/';
const MAX_REDIRECTS = 3;
const UPSTREAM_USER_AGENT = 'ScotSnow/2.0 (+https://scotsnow.pages.dev)';

function corsHeaders(extra = {}) {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
    'X-Content-Type-Options': 'nosniff',
    ...extra,
  };
}

function isBlockedIpOrHost(hostname) {
  const host = hostname.toLowerCase().replace(/\.$/, '');
  if (!host) return true;
  if (
    host === 'localhost' ||
    host.endsWith('.local') ||
    host.endsWith('.internal') ||
    host.endsWith('.localhost')
  ) {
    return true;
  }

  // Reject any IPv6 literal or bracketed host
  if (host.includes(':') || host.startsWith('[')) {
    return true;
  }

  // Reject any raw IPv4 literal (including private/loopback/link-local ranges)
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(host)) {
    return true;
  }

  return false;
}

function validateTargetUrl(rawUrl) {
  if (!rawUrl || typeof rawUrl !== 'string') {
    return { ok: false, status: 400, message: 'Missing url parameter' };
  }

  let parsed;
  try {
    parsed = new URL(rawUrl);
  } catch (_) {
    return { ok: false, status: 400, message: 'Invalid url parameter' };
  }

  if (parsed.protocol !== 'https:') {
    return { ok: false, status: 403, message: 'Only HTTPS targets are permitted' };
  }

  if (parsed.port && parsed.port !== '443') {
    return { ok: false, status: 403, message: 'Non-standard ports are forbidden' };
  }

  if (parsed.username || parsed.password) {
    return { ok: false, status: 403, message: 'Embedded credentials are forbidden' };
  }

  const host = parsed.hostname.toLowerCase().replace(/\.$/, '');
  if (isBlockedIpOrHost(host)) {
    return { ok: false, status: 403, message: 'Private or IP hosts are forbidden' };
  }

  if (!ALLOWED_HOSTS.has(host)) {
    return { ok: false, status: 403, message: `Host not allowlisted: ${host}` };
  }

  if (host === 'raw.githubusercontent.com') {
    if (
      !parsed.pathname.startsWith(GITHUB_ALLOWED_PREFIX) ||
      parsed.pathname.includes('..') ||
      rawUrl.includes('..')
    ) {
      return {
        ok: false,
        status: 403,
        message: 'GitHub raw access is scoped to /jhorkan89/scotsnow/',
      };
    }
  }

  return { ok: true, uri: parsed };
}

export async function onRequest(context) {
  const { request } = context;

  if (request.method === 'OPTIONS') {
    return new Response(null, {
      status: 204,
      headers: corsHeaders({ 'Access-Control-Max-Age': '86400' }),
    });
  }

  if (request.method !== 'GET') {
    return new Response('Method Not Allowed', {
      status: 405,
      headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
    });
  }

  const reqUrl = new URL(request.url);
  const rawTarget = reqUrl.searchParams.get('url');
  const initialCheck = validateTargetUrl(rawTarget);
  if (!initialCheck.ok) {
    return new Response(initialCheck.message, {
      status: initialCheck.status,
      headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
    });
  }

  let currentUrl = initialCheck.uri.toString();
  let upstreamResponse = null;

  try {
    for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
      const resp = await fetch(currentUrl, {
        method: 'GET',
        redirect: 'manual',
        headers: {
          'User-Agent': UPSTREAM_USER_AGENT,
          Accept: '*/*',
        },
      });

      const isRedirect =
        resp.status === 301 ||
        resp.status === 302 ||
        resp.status === 303 ||
        resp.status === 307 ||
        resp.status === 308;

      if (isRedirect) {
        const location = resp.headers.get('Location');
        if (!location || hop === MAX_REDIRECTS) {
          return new Response('Too many or invalid redirects', {
            status: 403,
            headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
          });
        }
        let nextResolved;
        try {
          nextResolved = new URL(location, currentUrl).toString();
        } catch (_) {
          return new Response('Invalid redirect target', {
            status: 403,
            headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
          });
        }
        const redirectCheck = validateTargetUrl(nextResolved);
        if (!redirectCheck.ok) {
          return new Response(`Redirect target forbidden: ${redirectCheck.message}`, {
            status: 403,
            headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
          });
        }
        currentUrl = redirectCheck.uri.toString();
        continue;
      }

      upstreamResponse = resp;
      break;
    }
  } catch (err) {
    return new Response(`Upstream fetch failed: ${err?.message || 'network error'}`, {
      status: 502,
      headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
    });
  }

  if (!upstreamResponse) {
    return new Response('Upstream error', {
      status: 502,
      headers: corsHeaders({ 'Content-Type': 'text/plain; charset=utf-8' }),
    });
  }

  const contentType =
    upstreamResponse.headers.get('Content-Type') || 'application/octet-stream';
  const isImage = contentType.toLowerCase().startsWith('image/');
  const cacheControl = isImage
    ? 'public, max-age=120, stale-while-revalidate=60'
    : 'public, max-age=300, stale-while-revalidate=120';

  const outHeaders = new Headers(
    corsHeaders({
      'Content-Type': contentType,
      'Cache-Control': cacheControl,
    })
  );

  for (const safeHeader of ['ETag', 'Last-Modified']) {
    const val = upstreamResponse.headers.get(safeHeader);
    if (val) outHeaders.set(safeHeader, val);
  }

  return new Response(upstreamResponse.body, {
    status: upstreamResponse.status,
    headers: outHeaders,
  });
}
