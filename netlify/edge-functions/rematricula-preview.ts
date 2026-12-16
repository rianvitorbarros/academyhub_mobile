// Link preview (WhatsApp, Telegram, etc.) for the public re-enrollment link.
// Crawlers do not run the Flutter app, so the Open Graph tags of index.html
// are rewritten here with the school's name and a per-school image.
import type { Config, Context } from "https://edge.netlify.com";

const API =
  "https://school-management-api-76ef.onrender.com/api/public/re-enrollment";
const OBJECT_ID = /^[a-f0-9]{24}$/i;

const escapeHtml = (value: string) =>
  value.replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
      c
    ] as string
  );

function setMeta(html: string, attr: string, key: string, value: string) {
  const tag = `<meta ${attr}="${key}" content="${escapeHtml(value)}">`;
  const pattern = new RegExp(
    `<meta\\s+${attr}="${key.replace(/[.:]/g, "\\$&")}"\\s+content="[^"]*"\\s*/?>`,
    "i",
  );
  return pattern.test(html)
    ? html.replace(pattern, tag)
    : html.replace("</head>", `  ${tag}\n</head>`);
}

async function schoolContext(schoolId: string) {
  try {
    const response = await fetch(`${API}/${schoolId}/context`, {
      signal: AbortSignal.timeout(3500),
    });
    if (!response.ok) return null;
    return await response.json();
  } catch {
    return null;
  }
}

export default async (request: Request, context: Context) => {
  const response = await context.next();
  if (!(response.headers.get("content-type") || "").includes("text/html")) {
    return response;
  }
  const url = new URL(request.url);
  const schoolId = url.pathname.split("/")[2] || "";
  const valid = OBJECT_ID.test(schoolId);
  const data = valid ? await schoolContext(schoolId) : null;
  const schoolName: string | null = data?.school?.name || null;
  const year: number = Number(data?.period?.academicYearTo) ||
    new Date().getUTCFullYear() + 1;

  const title = schoolName
    ? `Rematrícula ${year} · ${schoolName}`
    : `Rematrícula ${year}`;
  const description =
    `Garanta a vaga para ${year} em menos de 1 minuto. Toque para começar.`;
  const image = `${url.origin}/og/rematricula/${
    valid ? schoolId : "generic"
  }.jpg?year=${year}&v=3`;
  const alt = schoolName
    ? `Rematrícula ${year} · ${schoolName}, com o mascote do AcademyHub`
    : `Rematrícula ${year} com o mascote do AcademyHub`;

  let html = await response.text();
  html = html.replace(
    /<title>[^<]*<\/title>/i,
    `<title>${escapeHtml(title)}</title>`,
  );
  const tags: Array<[string, string, string]> = [
    ["name", "description", description],
    ["property", "og:title", title],
    ["property", "og:description", description],
    ["property", "og:url", `${url.origin}${url.pathname}`],
    ["property", "og:image", image],
    ["property", "og:image:secure_url", image],
    ["property", "og:image:type", "image/jpeg"],
    ["property", "og:image:width", "1080"],
    ["property", "og:image:height", "1080"],
    ["property", "og:image:alt", alt],
    ["name", "twitter:title", title],
    ["name", "twitter:description", description],
    ["name", "twitter:image", image],
  ];
  for (const [attr, key, value] of tags) html = setMeta(html, attr, key, value);

  const headers = new Headers(response.headers);
  headers.delete("content-length");
  headers.set("cache-control", "no-cache, no-store, must-revalidate");
  return new Response(html, { status: response.status, headers });
};

export const config: Config = { path: "/rematricula/*" };
