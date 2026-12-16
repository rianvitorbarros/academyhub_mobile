// Serves the per-school preview image from the API through Netlify's durable
// cache, so WhatsApp gets it fast even while the API is waking up.
import type { Config } from "https://edge.netlify.com";

const API =
  "https://school-management-api-76ef.onrender.com/api/public/re-enrollment";
const OBJECT_ID = /^[a-f0-9]{24}$/i;

export default async (request: Request) => {
  const url = new URL(request.url);
  const match = url.pathname.match(/^\/og\/rematricula\/([a-z0-9]+)\.jpg$/i);
  if (!match) return new Response("Not found", { status: 404 });
  const id = OBJECT_ID.test(match[1]) ? match[1] : "generic";
  const year = Number(url.searchParams.get("year")) ||
    new Date().getUTCFullYear() + 1;
  try {
    const response = await fetch(`${API}/${id}/og-image?year=${year}`, {
      signal: AbortSignal.timeout(20000),
    });
    if (response.ok) {
      return new Response(response.body, {
        headers: {
          "content-type": "image/jpeg",
          "cache-control": "public, max-age=3600",
          "netlify-cdn-cache-control":
            "public, durable, max-age=86400, stale-while-revalidate=604800",
        },
      });
    }
  } catch {
    // fall through to the static image
  }
  return Response.redirect(`${url.origin}/og/rematricula-generica.jpg`, 302);
};

export const config: Config = { path: "/og/rematricula/*", cache: "manual" };
