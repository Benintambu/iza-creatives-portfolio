const DEFAULT_SUPABASE_URL = "https://cimpgdwztjgegwsjscnq.supabase.co";
const DEFAULT_SUPABASE_KEY = "sb_publishable_r1gMwYE8yd6RNIYcJa6VIw_2elcIPxt";

function normalizeSupabaseUrl(raw) {
  let url = String(raw || "").trim().replace(/\/+$/, "");
  url = url.replace(/\/rest\/v1$/i, "").replace(/\/+$/, "");
  return url;
}

export default async function handler(req, res) {
  if (req.method !== "GET" && req.method !== "POST") {
    res.setHeader("Allow", "GET, POST");
    res.status(405).json({ ok: false });
    return;
  }

  const baseUrl = normalizeSupabaseUrl(
    process.env.SUPABASE_URL || DEFAULT_SUPABASE_URL
  );
  const apiKey = String(
    process.env.SUPABASE_ANON_KEY ||
      process.env.SUPABASE_PUBLISHABLE_KEY ||
      DEFAULT_SUPABASE_KEY
  ).trim();

  try {
    const response = await fetch(
      `${baseUrl}/rest/v1/keepalive?select=id&limit=1`,
      {
        headers: {
          apikey: apiKey,
          Authorization: `Bearer ${apiKey}`,
          Accept: "application/json",
        },
      }
    );
    const body = await response.text();
    const ok = response.status === 200 && body.trim().startsWith("[");

    res.status(ok ? 200 : 502).json({
      ok,
      status: response.status,
    });
  } catch (error) {
    res.status(502).json({
      ok: false,
      error: error instanceof Error ? error.message : "request failed",
    });
  }
}