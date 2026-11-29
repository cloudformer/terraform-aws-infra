// Forwards every request on the hostname to the Lambda Function URL (ORIGIN_HOST), unchanged except for the host.
// Needed because a Function URL rejects a foreign Host header and the free plan cannot rewrite it.
// Cloudflare Access runs before this Worker, so the Cf-Access-Jwt-Assertion header is already on the request.
export default {
  async fetch(request, env) {
    if (!env.ORIGIN_HOST) {
      return new Response("origin is not configured", { status: 502 });
    }
    const url = new URL(request.url);
    url.hostname = env.ORIGIN_HOST;
    return fetch(new Request(url, request));
  },
};
