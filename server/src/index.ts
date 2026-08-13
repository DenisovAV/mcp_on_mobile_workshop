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

/** The real MCP Dev Summit Seoul schedule, scraped from mcpseoul2026.sched.com. */
const SESSIONS = [
  {
    title: "Registration + Badge Pick-up",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T08:30:00+09:00',
    durationMinutes: 520,
  },
  {
    title: "Solutions Showcase",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T08:30:00+09:00',
    durationMinutes: 610,
  },
  {
    title: "Coat & Bag Check",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T08:30:00+09:00',
    durationMinutes: 630,
  },
  {
    title: "Keynote: Welcome & Opening Remarks - Demetrios Brinkmann, Member Non-Technical Staff, AAIF",
    speaker: "",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T09:30:00+09:00',
    durationMinutes: 10,
  },
  {
    title: "Keynote: Two Years of MCP: State of The Ecosystem",
    speaker: "Den Delimarsky, Member of Technical Staff, Anthropic",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T09:45:00+09:00',
    durationMinutes: 15,
  },
  {
    title: "Keynote: MCP and the New Frontier for OSPOs - Ana Jim\u00e9nez Santamaria, AAIF Ambassador & Senior Project Manager, The Linux Foundation",
    speaker: "",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T10:00:00+09:00',
    durationMinutes: 10,
  },
  {
    title: "Keynote: A Cloud Service Provider's MCP Operations Story (From MCP Generator to MCP Gateway)",
    speaker: "Jihye Kim, Backend Engineer, Naver Cloud Platform",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T10:10:00+09:00',
    durationMinutes: 15,
  },
  {
    title: "Break",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T10:25:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "Commanding SO101 With Agents",
    speaker: "Anshuman Singh, Devfolio",
    room: "Orchid 1",
    startsAt: '2026-08-13T10:55:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Stateful AI Agents: Building Consistent Systems with MCP and Distributed SQL",
    speaker: "Nasiullha Chaudhari, YugabyteDB",
    room: "Orchid 2",
    startsAt: '2026-08-13T10:55:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop: Building MCP Servers and Agentic AI Workflows in Java",
    speaker: "Kevin Dubois, IBM & Daniel Oh, Red Hat",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T10:55:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "Building and Taming an MCP Server for Multi-Cloud Vibe Computing",
    speaker: "Seokho Son, ETRI",
    room: "Orchid 1",
    startsAt: '2026-08-13T11:25:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "From Legacy To Agentic AI",
    speaker: "Seoyul Yoon, AAIF Community Seoul",
    room: "Orchid 2",
    startsAt: '2026-08-13T11:25:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop Continues: Building MCP Servers and Agentic AI Workflows in Java",
    speaker: "Kevin Dubois, IBM & Daniel Oh, Red Hat",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T11:25:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "From 40 Tools To 14: A Practical Framework for MCP Tool Curation",
    speaker: "Nimit Savant & Gokul K S, DevRev",
    room: "Orchid 1",
    startsAt: '2026-08-13T11:55:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Secure MCP Servers in Production: A Practical Guide for Developers",
    speaker: "Valeri Milke, VamiSec GmbH",
    room: "Orchid 2",
    startsAt: '2026-08-13T11:55:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop Continues: Building MCP Servers and Agentic AI Workflows in Java",
    speaker: "Kevin Dubois, IBM & Daniel Oh, Red Hat",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T11:55:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Lunch",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T12:20:00+09:00',
    durationMinutes: 90,
  },
  {
    title: "Evolving an LLMOps Feedback System Into an MCP-Based Agent Architecture",
    speaker: "Ian Y. Choi, AWS & Taeyoung Kim, AIFactory",
    room: "Orchid 1",
    startsAt: '2026-08-13T13:50:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Who Watches the Watchmen? Safe AI-Agent Failover Via MCP and CRDs - Phuong Bac Ta, Research Center for Distributed Cloud and Networking, SSU, South Korea & Vitumbiko Mafeni, CNLAB | SSU IISTRC",
    speaker: "",
    room: "Orchid 2",
    startsAt: '2026-08-13T13:50:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop: How to Use Sol-Terra-Luna in One Goal",
    speaker: "Goobong Jeong, Team Attention",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T13:50:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "AAIF Ambassador AMA: Building the Agentic Future Through Community Contribution - Hoon Jo, Megazone; Daniel Oh, Red Hat; Ana Jimen\u00e9nez Santamaria, Linux Foundation; Kevin Dubious, IBM; Junghwan Park, PyTorchKR",
    speaker: "",
    room: "Orchid 1",
    startsAt: '2026-08-13T14:20:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Authorization in MCP Systems: Getting It Right From the Start",
    speaker: "Aram Andreasyan, Cerbos",
    room: "Orchid 2",
    startsAt: '2026-08-13T14:20:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop Continues: How to Use Sol-Terra-Luna in One Goal",
    speaker: "Goobong Jeong, Team Attention",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T14:20:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "Stop Wrapping APIs: Building Structured Execution Boundaries With MCP for Incident Triage - Sunyoung Park, KC-ML2",
    speaker: "",
    room: "Orchid 1",
    startsAt: '2026-08-13T14:50:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Who Authorized That Agent? Identity and Policy Enforcement for MCP Tool Calls",
    speaker: "Jorge Ruiz Arto, Gravitee",
    room: "Orchid 2",
    startsAt: '2026-08-13T14:50:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop Continues: How to Use Sol-Terra-Luna in One Goal",
    speaker: "Goobong Jeong, Team Attention",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T14:50:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Book Signing with Hoon Jo, Author of Infrastructure Configuration & Deployment for Developers in the AI Era with Claude Code (Korean Edition)",
    speaker: "",
    room: "Solutions Showcase",
    startsAt: '2026-08-13T15:15:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "Break",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-13T15:15:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "The Context Budget Crisis: Why MCP Needs Server-Side Response Controls",
    speaker: "Nimit Savant & Gokul K S, DevRev",
    room: "Orchid 1",
    startsAt: '2026-08-13T15:45:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Why Enterprise MCP Runs on Java",
    speaker: "Kevin Dubois, IBM & Daniel Oh, Red Hat",
    room: "Orchid 2",
    startsAt: '2026-08-13T15:45:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Workshop: MCP on Mobile: How Far Have We Come?",
    speaker: "Sasha Denisov, Brainform.ai",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-13T15:45:00+09:00',
    durationMinutes: 85,
  },
  {
    title: "From APIs To Agentic Toolkits: Designing MCP Flavors and a Public MCP Gateway at Scale",
    speaker: "Faizan Akhtar, React India",
    room: "Orchid 2",
    startsAt: '2026-08-13T16:15:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "From CRDs to Conversations: Simplifying Chaos Engineering With MCP",
    speaker: "Pritesh Kiri, Harness",
    room: "Orchid 2",
    startsAt: '2026-08-13T16:45:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Three Gateways for the Agentic Era: An Architectural Framework for Governing AI Agent Traffic",
    speaker: "Dakshitha Ratnayake, WS02",
    room: "Orchid 1",
    startsAt: '2026-08-13T16:45:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Attendee Reception",
    speaker: "",
    room: "Solutions Showcase",
    startsAt: '2026-08-13T17:10:00+09:00',
    durationMinutes: 90,
  },
  {
    title: "Registration + Badge Pick-up",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T08:30:00+09:00',
    durationMinutes: 390,
  },
  {
    title: "Solutions Showcase",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T08:30:00+09:00',
    durationMinutes: 470,
  },
  {
    title: "Coat & Bag Check",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T08:30:00+09:00',
    durationMinutes: 480,
  },
  {
    title: "Keynote: Welcome Back - Demetrios Brinkmann, Member Non-Technical Staff, Agentic AI Foundation",
    speaker: "",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T09:30:00+09:00',
    durationMinutes: 10,
  },
  {
    title: "Keynote: From AI Investment to Business Impact: An Enterprise MCP Playbook for the Agentic Era",
    speaker: "HyunSoo Kim, Solutions Architect, Workato",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T09:45:00+09:00',
    durationMinutes: 15,
  },
  {
    title: "Keynote: Beyond Protocol Compatibility: Building an Interoperable Agent Ecosystem",
    speaker: "Woo Hyung Choi, Principal Solutions Architect, Amazon Web Services",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T10:00:00+09:00',
    durationMinutes: 10,
  },
  {
    title: "Break",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T10:10:00+09:00',
    durationMinutes: 30,
  },
  {
    title: "From API To Agent: Building a Video Intelligence MCP Server and Plugin Ecosystem",
    speaker: "James Le, TwelveLabs",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T10:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "The 5 Wrong Reasons to Build an MCP Server (And What to Do Instead)",
    speaker: "Daniel Oh, Red Hat",
    room: "Orchid 1",
    startsAt: '2026-08-14T10:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "When MCP Tools Fail: Reliable ML Inference for MCP Agents",
    speaker: "Sho Tanaka, Snowflake",
    room: "Orchid 2",
    startsAt: '2026-08-14T10:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "When Does an Agentic Workflow Need MCP? Matching Intelligence and Interfaces to the Outcome",
    speaker: "Junho Kong, SK On",
    room: "Orchid 1",
    startsAt: '2026-08-14T11:10:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Beyond APIs: Making MCP Services Faster and Secure With WebAssembly",
    speaker: "Brandon Kang, Akamai Technologies",
    room: "Orchid 2",
    startsAt: '2026-08-14T11:10:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "From Chaebol to Cloud-Native: MCP Agent Platforms Inside Korea's Manufacturing Giants",
    speaker: "Yogesh Sardana, Independent",
    room: "Orchid 2",
    startsAt: '2026-08-14T11:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Skills and MCP: Complementary, Not Competing",
    speaker: "Dale Seo, Apollo GraphQL",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T11:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Hardening MCP Integrations Against Tool Poisoning",
    speaker: "Arshardh Ifthikar, WSO2",
    room: "Orchid 1",
    startsAt: '2026-08-14T11:40:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Lunch",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T12:05:00+09:00',
    durationMinutes: 90,
  },
  {
    title: "Building and Testing MCP Servers With the Inspector, Conformance Suites, and Property-Based Testing",
    speaker: "Navin Pai, StackGen",
    room: "Orchid 1",
    startsAt: '2026-08-14T13:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Why We Made Our AI Agent Platform a Codebase Before Adding MCP",
    speaker: "Navtej Reddy, Observe.ai",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T13:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Your MCP Server Behaves Differently in Every Client: A Cross-Client Field Guide for Server Authors",
    speaker: "Tanisha Sharma, Bolna & Animesh Pathak, Harness",
    room: "Orchid 2",
    startsAt: '2026-08-14T13:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Closing the Context Gap: Making Your APIs Agent-Ready",
    speaker: "Aanchal Mishra, Postman & Ali Mustafa Shaikh, Pieces AI",
    room: "Orchid 1",
    startsAt: '2026-08-14T14:05:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Self-Improving MCP Agents",
    speaker: "Kemal Elmizan, GoTo Company",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T14:05:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "When AI Agents Need Eyes: What MCP Can and Cannot Standardize for Computer Vision",
    speaker: "Seowoo Han, B GARAGE",
    room: "Orchid 2",
    startsAt: '2026-08-14T14:05:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Managing Token Usage in MCP Servers Using Code Mode",
    speaker: "Bhumika Satpathy, Google",
    room: "Grand Ballroom 2 + 3",
    startsAt: '2026-08-14T14:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Operating an AI Infrastructure Through MCP Apps on Agents",
    speaker: "HyounKyoung Moon, Lablup",
    room: "Orchid 2",
    startsAt: '2026-08-14T14:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Two Audiences, One Markdown File: Writing MCP Docs an Agent Can Actually Use",
    speaker: "Tanisha Sharma, Bolna & Jyoti Bisht, Independent",
    room: "Orchid 1",
    startsAt: '2026-08-14T14:35:00+09:00',
    durationMinutes: 25,
  },
  {
    title: "Farewell Networking Break",
    speaker: "",
    room: "Grand Ballroom Foyer",
    startsAt: '2026-08-14T15:00:00+09:00',
    durationMinutes: 60,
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
