// Only the schedule manifest and immutable public data are accessible.
export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname.slice(1);
    if (!['GET', 'HEAD'].includes(request.method))
      return new Response(null, { status: 405 });
    const manifest = path === 'manifest.json';
    if (
      !manifest &&
      !/^(routine|bus|holidays|calendar)\/[a-f0-9]{64}\.json$/.test(path)
    ) {
      return new Response(null, { status: 404 });
    }
    let value;
    try {
      value = manifest
        ? await env.SCHEDULES.prepare(
            'SELECT manifest FROM publication WHERE id=1',
          ).first('manifest')
        : await env.SCHEDULES.prepare('SELECT body FROM assets WHERE path=?')
            .bind(path)
            .first('body');
    } catch {
      // Do not roll back a client to an outdated semester on database errors.
      return new Response(null, { status: 503 });
    }
    if (!value) return env.ASSETS.fetch(request);
    return new Response(request.method === 'HEAD' ? null : value, {
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': manifest
          ? 'no-store'
          : 'public, max-age=31536000, immutable',
        'X-Content-Type-Options': 'nosniff',
        'X-Schedule-Source': 'cloud',
      },
    });
  },
};
