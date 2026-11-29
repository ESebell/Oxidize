// Genererar en träningsrutin med Claude. API-nyckeln finns bara här som secret
// (ANTHROPIC_API_KEY) och når aldrig klienten. Kräver inloggad användare (verify_jwt).
import Anthropic from "npm:@anthropic-ai/sdk";

const MODEL = Deno.env.get("CLAUDE_MODEL") ?? "claude-opus-5-5";
const MAX_PROMPT_CHARS = 4000;

const SYSTEM_PROMPT = `Du är en expert-träningsplanerare. Generera en träningsrutin i EXAKT detta JSON-format:
{
  "name": "Rutinens namn",
  "focus": "Kort beskrivning av fokus",
  "passes": [
    {
      "name": "Pass A",
      "description": "Kort beskrivning",
      "exercises": [
        {"name": "Exercise Name", "sets": 3, "reps_target": "8-12", "is_superset": false, "is_bodyweight": false, "primary_muscles": ["Pectoralis major"], "secondary_muscles": ["Triceps brachii", "Anterior deltoid"]}
      ],
      "finishers": [
        {"name": "Finisher Name", "sets": 3, "reps_target": "15", "is_superset": false, "is_bodyweight": true, "primary_muscles": ["Rectus abdominis"], "secondary_muscles": []}
      ]
    }
  ]
}

REGLER:
- Passnamn: Max 8 tecken (t.ex. "Pass A", "Rygg", "Ben")
- Övningsnamn på engelska — använd etablerade namn som finns i övningsdatabaser (t.ex. "Bench Press", "Squat", "Deadlift")
- reps_target: "5-8", "10-12", "AMRAP", eller "30 sek" för tidsstyrda
- Supersets: Sätt is_superset=true och superset_with="partnerns namn" på BÅDA övningarna
- superset_name: Kort namn för supersetet (t.ex. "Armar", "Press/Pull")
- Finishers: Alltid is_bodyweight=true, vanligtvis core/cardio
- duration_secs: Sätt t.ex. 30 för tidsstyrda övningar (hopprep, mountain climbers etc)
- primary_muscles och secondary_muscles: OBLIGATORISKT för varje övning. Använd dessa muskelnamn: Biceps brachii, Anterior deltoid, Serratus anterior, Pectoralis major, Triceps brachii, Rectus abdominis, Gastrocnemius, Gluteus maximus, Trapezius, Quadriceps femoris, Biceps femoris, Latissimus dorsi, Brachialis, Obliquus externus abdominis, Soleus, Erector spinae
- Svara BARA med JSON, ingen annan text`;

const SUPABASE_URL = Deno.env.get("SUPABASE_URL");

// Funktionen går att nå med bara den publika nyckeln, så inloggningen kontrolleras här.
async function isLoggedIn(req: Request): Promise<boolean> {
  const authorization = req.headers.get("Authorization");
  const apikey = req.headers.get("apikey");
  if (!SUPABASE_URL || !authorization || !apikey) return false;
  const res = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { Authorization: authorization, apikey },
  });
  return res.ok;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Endast POST" }, 405);
  if (!(await isLoggedIn(req))) return json({ error: "Inte inloggad" }, 401);

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "Servern saknar ANTHROPIC_API_KEY" }, 503);
  const client = new Anthropic({ apiKey });

  let prompt: unknown;
  try {
    ({ prompt } = await req.json());
  } catch {
    return json({ error: "Ogiltig JSON" }, 400);
  }
  if (typeof prompt !== "string" || prompt.length === 0 || prompt.length > MAX_PROMPT_CHARS) {
    return json({ error: "Ogiltig förfrågan" }, 400);
  }

  try {
    const response = await client.beta.messages.create({
      model: MODEL,
      max_tokens: 16000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "medium" },
      system: SYSTEM_PROMPT,
      messages: [{ role: "user", content: prompt }],
    });

    if (response.stop_reason === "refusal") {
      return json({ error: "AI:n kunde inte svara på förfrågan" }, 422);
    }
    if (response.stop_reason === "max_tokens") {
      return json({ error: "Svaret blev för långt, prova färre pass" }, 502);
    }

    const text = response.content
      .filter((block) => block.type === "text")
      .map((block) => block.text)
      .join("");
    return json({ text });
  } catch (error) {
    if (error instanceof Anthropic.RateLimitError) {
      return json({ error: "AI-tjänsten är överbelastad, försök igen om en stund" }, 429);
    }
    if (error instanceof Anthropic.APIError) {
      console.error("Claude API error", error.status, error.message);
      return json({ error: "AI-tjänsten svarade med ett fel" }, 502);
    }
    console.error("Unexpected error", error);
    return json({ error: "Oväntat fel", detail: error instanceof Error ? error.name : "okänt" }, 500);
  }
});
