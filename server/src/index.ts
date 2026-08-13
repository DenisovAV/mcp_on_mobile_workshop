/**
 * A stock MCP server for the "MCP on Mobile" workshop.
 *
 * The point of this file is that there is nothing interesting in it. It is the
 * official TypeScript SDK, the official Streamable HTTP transport, and two
 * ordinary tools. Nothing here knows or cares that the client is a phone —
 * which is exactly the argument: in this direction the phone was never the
 * problem.
 *
 *   npm start           # listens on :3000, POST /mcp
 *   ngrok http 3000     # gives the phone a reachable address
 */
import express, { type Request, type Response } from 'express';
import { randomUUID } from 'node:crypto';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';
import { isInitializeRequest } from '@modelcontextprotocol/sdk/types.js';
import { z } from 'zod';

/** The schedule the device cannot know. Deliberately small and hand-written. */
const SESSIONS = [
  {
    title: 'MCP on Mobile: How Far Have We Come?',
    speaker: 'Sasha Denisov',
    room: 'Workshop Room A',
    startsAt: '2026-08-13T14:00:00+09:00',
    durationMinutes: 75,
  },
  {
    title: 'Protocol in Depth: The 2026-07-28 Revision',
    speaker: 'TBA',
    room: 'Main Hall',
    startsAt: '2026-08-13T10:00:00+09:00',
    durationMinutes: 45,
  },
  {
    title: 'Security and Operations for MCP Servers',
    speaker: 'TBA',
    room: 'Main Hall',
    startsAt: '2026-08-14T11:00:00+09:00',
    durationMinutes: 45,
  },
] as const;

/** Conference-local calendar day, so "today" means today in Seoul. */
const TZ = 'Asia/Seoul';

function localParts(d: Date) {
  const f = new Intl.DateTimeFormat('en-CA', {
    timeZone: TZ,
    year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hour12: false,
  }).formatToParts(d);
  const g = (t: string) => Number(f.find((p) => p.type === t)!.value);
  return { y: g('year'), m: g('month'), d: g('day'), hour: g('hour') % 24, minute: g('minute') };
}

/**
 * Turn an absolute start time into the `day_offset` / `hour` / `minute` shape
 * the on-device calendar skill accepts. The model must not do this itself.
 */
function relativeTo(startsAt: string, now: Date = new Date()) {
  const a = localParts(now);
  const b = localParts(new Date(startsAt));
  const dayOffset = Math.round(
    (Date.UTC(b.y, b.m - 1, b.d) - Date.UTC(a.y, a.m - 1, a.d)) / 86_400_000,
  );
  return { dayOffset, hour: b.hour, minute: b.minute };
}

/** Words too common to identify a session. */
const STOP = new Set(['the', 'a', 'an', 'for', 'and', 'of', 'on', 'in', 'at', 'session', 'talk']);

const tokens = (s: string) =>
  s.toLowerCase().replace(/[^a-z0-9\s]/g, ' ').split(/\s+/).filter((w) => w.length > 2 && !STOP.has(w));

/** Character-bigram similarity — tolerant of the typos a small model makes. */
function similar(a: string, b: string): number {
  const grams = (s: string) => {
    const g = new Set<string>();
    for (let i = 0; i < s.length - 1; i++) g.add(s.slice(i, i + 2));
    return g;
  };
  const ga = grams(a);
  const gb = grams(b);
  if (!ga.size || !gb.size) return 0;
  let shared = 0;
  for (const x of ga) if (gb.has(x)) shared++;
  return (2 * shared) / (ga.size + gb.size);
}

/**
 * Find the session a garbled query most likely means. The model will mistype
 * ("Movile"), drop words, or paraphrase — an exact substring test rejects all
 * three, so score token-by-token with fuzzy comparison instead.
 */
const dayWord = (n: number) =>
  n === 0 ? 'today' : n === 1 ? 'tomorrow' : `in ${n} days`;

function bestMatch(query: string) {
  const qs = tokens(query);
  if (!qs.length) return undefined;

  let best: (typeof SESSIONS)[number] | undefined;
  let bestScore = 0;

  for (const session of SESSIONS) {
    const ts = tokens(session.title);
    let score = 0;
    for (const q of qs) {
      let local = 0;
      for (const t of ts) local = Math.max(local, t === q ? 1 : similar(q, t));
      if (local > 0.5) score += local;
    }
    if (score > bestScore) {
      bestScore = score;
      best = session;
    }
  }
  return bestScore >= 0.55 ? best : undefined;
}

function buildServer(): McpServer {
  const server = new McpServer(
    { name: 'workshop-schedule', version: '1.0.0' },
    { capabilities: { tools: {} } },
  );

  // The tool the demo actually fires: the phone has read a title off a printed
  // card, and now needs the authoritative schedule behind it.
  server.registerTool(
    'find_session',
    {
      title: 'Find a conference session',
      description:
        'Look up a session at MCP Dev Summit Seoul by its title, or part of it. ' +
        'Returns the speaker, the room and the exact start time. Use this when ' +
        'you know a session title but need to know when or where it happens.',
      inputSchema: {
        title: z
          .string()
          .describe('The session title, or any distinctive part of it.'),
      },
    },
    async ({ title }) => {
      const hit = bestMatch(title);

      if (!hit) {
        // A 2B model garbles titles ("Movile session"). Returning an error
        // teaches it to give up; returning the catalogue lets it retry with a
        // real title. Never dead-end the model.
        return {
          content: [
            {
              type: 'text',
              text:
                `No close match for "${title}". The sessions are:\n` +
                SESSIONS.map((s) => `- ${s.title}`).join('\n'),
            },
          ],
        };
      }

      // The local calendar skill deliberately refuses to do date arithmetic —
      // it wants day_offset + hour, because a 2B model gets ISO timestamps
      // wrong. So the server does the arithmetic and hands over the exact
      // fields the next tool needs. Nothing is left for the model to compute.
      const { dayOffset, hour, minute } = relativeTo(hit.startsAt);

      return {
        content: [
          {
            type: 'text',
            text: [
              `Title: ${hit.title}`,
              `Speaker: ${hit.speaker}`,
              `Room: ${hit.room}`,
              // Deliberately NOT the ISO timestamp. The device's calendar tool
              // accepts either an ISO begin_time or day_offset+hour, and if
              // begin_time is present but even slightly malformed it errors out
              // instead of falling back. Show the model no ISO string and it
              // cannot reach for the fragile form.
              `Starts: ${dayWord(dayOffset)} at ${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`,
              `day_offset: ${dayOffset}`,
              `hour: ${hour}`,
              `minute: ${minute}`,
              `duration_minutes: ${hit.durationMinutes}`,
            ].join('\n'),
          },
        ],
      };
    },
  );

  // A second tool so `tools/list` returns a real list rather than one entry.
  server.registerTool(
    'list_sessions',
    {
      title: 'List conference sessions',
      description:
        'List every session at MCP Dev Summit Seoul, with speaker, room and start time.',
      inputSchema: {},
    },
    async () => ({
      content: [
        {
          type: 'text',
          text: SESSIONS.map(
            (s) => `${s.startsAt} · ${s.room} · ${s.title} (${s.speaker})`,
          ).join('\n'),
        },
      ],
    }),
  );

  return server;
}

const app = express();
app.use(express.json());

/** One transport per MCP session, keyed by the id the SDK hands out. */
const transports = new Map<string, StreamableHTTPServerTransport>();

app.post('/mcp', async (req: Request, res: Response) => {
  const sessionId = req.headers['mcp-session-id'] as string | undefined;
  let transport = sessionId ? transports.get(sessionId) : undefined;

  if (!transport) {
    if (!isInitializeRequest(req.body)) {
      res.status(400).json({
        jsonrpc: '2.0',
        error: { code: -32000, message: 'No valid session. Send initialize first.' },
        id: null,
      });
      return;
    }

    transport = new StreamableHTTPServerTransport({
      sessionIdGenerator: () => randomUUID(),
      onsessioninitialized: (id) => {
        transports.set(id, transport!);
        console.log(`[mcp] session ${id} initialized`);
      },
    });

    transport.onclose = () => {
      if (transport!.sessionId) transports.delete(transport!.sessionId);
    };

    await buildServer().connect(transport);
  }

  await transport.handleRequest(req, res, req.body);
});

// GET is the server→client SSE stream; DELETE ends a session. The workshop
// client is JSON-only and uses neither, but a stock server offers both.
const bySession = async (req: Request, res: Response) => {
  const sessionId = req.headers['mcp-session-id'] as string | undefined;
  const transport = sessionId ? transports.get(sessionId) : undefined;
  if (!transport) {
    res.status(400).send('Unknown session');
    return;
  }
  await transport.handleRequest(req, res);
};
app.get('/mcp', bySession);
app.delete('/mcp', bySession);

app.get('/health', (_req, res) => {
  res.json({ ok: true, sessions: transports.size });
});

const port = Number(process.env.PORT ?? 3000);
app.listen(port, () => {
  console.log(`[mcp] workshop server on http://localhost:${port}/mcp`);
});
