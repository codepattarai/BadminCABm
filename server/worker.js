// BadminCAB license server (Cloudflare Worker with a D1 binding named DB)
// Worker Address: https://badmincab-license.codepattarai.workers.dev/
export default {
  async fetch(request, env) {
    if (request.method !== 'POST') return new Response('Not found', { status: 404 });

    let body;
    try {
      body = await request.json();
    } catch {
      return new Response('Bad request', { status: 400 });
    }
    const id = body?.id;
    if (typeof id !== 'string' || !/^[a-f0-9]{64}$/.test(id)) {
      return new Response('Bad request', { status: 400 });
    }

    const now = Date.now();
    // A phone may report an earlier (offline) start, never a later one.
    const start =
      Number.isInteger(body.start) && body.start > 0 && body.start < now ? body.start : now;

    await env.DB.prepare(
      'INSERT INTO devices (id, first_seen) VALUES (?1, ?2) ' +
      'ON CONFLICT(id) DO UPDATE SET first_seen = MIN(first_seen, ?2)'
    ).bind(id, start).run();

    const row = await env.DB.prepare('SELECT n, first_seen FROM devices WHERE id = ?1')
      .bind(id).first();

    return Response.json({ number: row.n, firstSeen: row.first_seen, now });
  },
};
