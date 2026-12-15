import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { execFile } from "node:child_process";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const configPath = path.join(__dirname, "config.json");
const helperPath = path.join(__dirname, "win-helper.ps1");

function loadConfig() {
  return JSON.parse(fs.readFileSync(configPath, "utf8"));
}

const state = {
  running: false,
  abortRequested: false,
  status: "Suzy is ready • Ctrl+Alt+S or say 'Hey Suzy'",
  metrics: "Ollama",
  reply: "",
  voiceEnabled: true,
  lastPlan: [],
};

const chatHistory = [];

function runHelper(action, payload = {}) {
  return new Promise((resolve, reject) => {
    const args = [
      "-NoProfile",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      helperPath,
      "-Action",
      action,
      "-Payload",
      JSON.stringify(payload),
    ];

    execFile("powershell.exe", args, { windowsHide: true, maxBuffer: 1024 * 1024 }, (err, stdout, stderr) => {
      if (err) {
        return reject(new Error(stderr?.trim() || err.message));
      }
      const line = stdout.trim().split(/\r?\n/).pop();
      try {
        resolve(JSON.parse(line));
      } catch {
        resolve({ ok: false, message: stdout.trim() || "Invalid helper output" });
      }
    });
  });
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function resolveAppTarget(name, config) {
  if (!name) return name;
  const key = String(name).trim().toLowerCase();
  return config.appAliases?.[key] || name;
}

async function planWithOllama(command, context, config) {
  const systemPrompt = `You are Suzy, a friendly, concise Windows desktop AI assistant.
Decide if the user's message is a "chat" (question, greeting, explanation, conversation) or an "action" (controlling Windows/apps/UI).
Return ONLY valid JSON:
{
  "mode": "chat" | "action",
  "reply": "<short, natural, friendly response (1-3 sentences max)>",
  "steps": [ ... ]
}

Allowed step actions (ONLY when mode is "action"; use [] for "chat"):
1. {"action": "open_app", "target": "<app name, e.g. notepad, chrome, edge, vscode, settings, calculator, terminal>"}
2. {"action": "focus_app", "target": "<partial window or process name>"}
3. {"action": "wait", "ms": <number 200-3000>}
4. {"action": "type_text", "text": "<exact text to type>", "pressEnter": <true|false>}
5. {"action": "hotkey", "keys": ["ctrl", ","]}  (modifiers: ctrl, alt, shift; keys: a-z, 0-9, enter, tab, esc, space, backspace, delete, up, down, left, right, f1-f12, win)
6. {"action": "click_ui", "target": "<visible button, menu item, or tab name>", "button": "left|double|right"}
7. {"action": "click_input", "target": "<optional hint like chat, search, message, or empty>"}
8. {"action": "scroll", "direction": "up|down", "amount": <number 1-10>}
9. {"action": "window_action", "op": "minimize|maximize|restore|close"}

Rules:
- If the user is chatting, greeting, or asking a question (e.g. "hey suzy", "how are you", "what is DNS?"), set mode="chat", steps=[], and answer helpfully in "reply".
- If the user wants a desktop task, set mode="action", give a short confirmation in "reply", and provide "steps".
- NEVER target "Voice Companion" or "Suzy" in steps.
- If the user says "in <app>" and <app> is in Open Windows, use focus_app first; otherwise use open_app.
- After open_app or focus_app, add a wait (500-1000ms) before clicking or typing.
- When asked to type in a chat app, browser, or editor (e.g. Antigravity, Slack, Chrome), focus_app -> wait -> click_input -> type_text.

Examples:
User: "hey suzy how are you?"
Output: {"mode":"chat","reply":"I'm doing great! Ready to help you chat or control your PC.","steps":[]}

User: "open notepad and write buy milk tomorrow"
Output: {"mode":"action","reply":"Opening Notepad and writing your note.","steps":[{"action":"open_app","target":"notepad"},{"action":"wait","ms":800},{"action":"type_text","text":"buy milk tomorrow","pressEnter":false}]}

User: "type hello there in antigravity"
Output: {"mode":"action","reply":"Typing that into Antigravity now.","steps":[{"action":"focus_app","target":"Antigravity"},{"action":"wait","ms":400},{"action":"click_input","target":"chat"},{"action":"wait","ms":200},{"action":"type_text","text":"hello there","pressEnter":false}]}`;

  const userPrompt = `Open windows: ${context.openWindows?.length ? context.openWindows.join(" | ") : "None"}
${context.uiElements?.length ? `Visible UI elements: ${context.uiElements.slice(0, 25).join(", ")}` : ""}
User request: "${command}"`;

  const messages = [
    { role: "system", content: systemPrompt },
    ...chatHistory.slice(-8),
    { role: "user", content: userPrompt },
  ];

  const res = await fetch(`${config.ollamaUrl}/api/chat`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      model: config.plannerModel,
      stream: false,
      format: "json",
      options: { temperature: 0.2, num_predict: 400 },
      messages,
    }),
  });

  if (!res.ok) {
    throw new Error(`Ollama error (${res.status}): ${await res.text()}`);
  }

  const data = await res.json();
  const raw = data.message?.content || "{}";
  const parsed = JSON.parse(raw);
  return {
    mode: parsed.mode === "chat" ? "chat" : "action",
    reply: String(parsed.reply || "").trim(),
    steps: Array.isArray(parsed.steps) ? parsed.steps : [],
  };
}

async function executeCommand(command) {
  const config = loadConfig();
  state.running = true;
  state.abortRequested = false;
  state.status = "Inspecting active window...";
  state.metrics = config.plannerModel;

  const t0 = Date.now();
  try {
    const winList = await runHelper("list_windows");
    const openWindows = Array.isArray(winList?.data) ? winList.data : [];

    let uiElements = [];
    if (/\b(click|press|tap|select|button|tab|menu|settings)\b/i.test(command)) {
      const uiList = await runHelper("list_ui");
      if (uiList?.ok && Array.isArray(uiList.data)) {
        uiElements = uiList.data;
      }
    }

    state.status = `Thinking...`;
    const tPlanStart = Date.now();
    const plan = await planWithOllama(command, { openWindows, uiElements }, config);
    const planMs = Date.now() - tPlanStart;

    state.reply = plan.reply || "";
    chatHistory.push({ role: "user", content: command });
    if (plan.reply) {
      chatHistory.push({ role: "assistant", content: plan.reply });
    }
    if (chatHistory.length > 12) {
      chatHistory.splice(0, chatHistory.length - 12);
    }

    if (state.voiceEnabled && plan.reply) {
      runHelper("speak", { text: plan.reply }).catch(() => {});
    }

    if (plan.mode === "chat" || plan.steps.length === 0) {
      const totalMs = Date.now() - t0;
      state.lastPlan = [];
      state.status = "Suzy replied";
      state.metrics = `${config.plannerModel} | Chat ${planMs}ms | Total ${totalMs}ms`;
      return;
    }

    const rawSteps = plan.steps;

    // Convert open_app -> focus_app if the app is already open (unless user asked for new window/tab)
    // and guarantee click_input before type_text when switching to an already-open app
    const wantsNew = /\b(new window|new tab|another window)\b/i.test(command);
    const norm = (str) => String(str || "").toLowerCase().replace(/\s+/g, "");
    const steps = [];
    let sawFocusApp = false;
    let sawClickOrHotkey = false;
    for (const s of rawSteps) {
      let step = { ...s };
      if (step.action === "open_app" && !wantsNew) {
        const targetNorm = norm(step.target);
        const alreadyOpen = openWindows.some((w) => norm(w).includes(targetNorm));
        if (alreadyOpen && targetNorm.length >= 3) {
          step.action = "focus_app";
        }
      }
      if (step.action === "focus_app") {
        sawFocusApp = true;
        sawClickOrHotkey = false;
      } else if (step.action === "click_input" || step.action === "click_ui" || step.action === "hotkey") {
        sawClickOrHotkey = true;
      } else if (step.action === "type_text" && sawFocusApp && !sawClickOrHotkey) {
        steps.push({ action: "click_input", target: "chat" });
        steps.push({ action: "wait", ms: 200 });
        sawClickOrHotkey = true;
      }
      steps.push(step);
    }

    state.lastPlan = steps;

    for (let i = 0; i < steps.length; i++) {
      if (state.abortRequested) {
        state.status = "Stopped by user";
        return;
      }
      const step = steps[i];
      const prefix = `[${i + 1}/${steps.length}]`;

      if (step.action === "wait") {
        const ms = Math.min(Math.max(Number(step.ms) || 500, 50), 5000);
        state.status = `${prefix} Waiting ${ms}ms...`;
        await sleep(ms);
        continue;
      }

      if (step.action === "open_app") {
        const resolved = resolveAppTarget(step.target, config);
        state.status = `${prefix} Opening ${step.target}...`;
        const r = await runHelper("open_app", { target: resolved });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "focus_app") {
        state.status = `${prefix} Focusing ${step.target}...`;
        const r = await runHelper("focus_app", { target: step.target });
        if (!r.ok) {
          const resolved = resolveAppTarget(step.target, config);
          state.status = `${prefix} ${step.target} not open, launching...`;
          const openRes = await runHelper("open_app", { target: resolved });
          if (!openRes.ok) throw new Error(openRes.message);
          await sleep(900);
        }
        continue;
      }

      if (step.action === "type_text") {
        state.status = `${prefix} Typing text...`;
        const r = await runHelper("type_text", {
          text: String(step.text || ""),
          pressEnter: Boolean(step.pressEnter),
        });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "hotkey") {
        const keys = Array.isArray(step.keys) ? step.keys : [];
        state.status = `${prefix} Hotkey ${keys.join("+")}...`;
        const r = await runHelper("hotkey", { keys });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "click_ui") {
        state.status = `${prefix} Clicking "${step.target}"...`;
        const r = await runHelper("click_ui", {
          target: step.target,
          button: step.button || "left",
        });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "click_input") {
        state.status = `${prefix} Focusing input box...`;
        const r = await runHelper("click_input", { target: step.target || "" });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "scroll") {
        state.status = `${prefix} Scrolling ${step.direction || "down"}...`;
        const r = await runHelper("scroll", {
          direction: step.direction || "down",
          amount: Number(step.amount) || 3,
        });
        if (!r.ok) throw new Error(r.message);
        continue;
      }

      if (step.action === "window_action") {
        state.status = `${prefix} Window ${step.op}...`;
        const r = await runHelper("window_action", { op: step.op });
        if (!r.ok) throw new Error(r.message);
        continue;
      }
    }

    const totalMs = Date.now() - t0;
    state.status = `Done (${steps.length} step${steps.length === 1 ? "" : "s"})`;
    state.metrics = `${config.plannerModel} | Plan ${planMs}ms | Total ${totalMs}ms`;
  } catch (err) {
    state.status = `Error: ${err.message}`;
  } finally {
    state.running = false;
    state.abortRequested = false;
  }
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let data = "";
    req.on("data", (chunk) => (data += chunk));
    req.on("end", () => {
      try {
        resolve(data ? JSON.parse(data) : {});
      } catch (e) {
        reject(e);
      }
    });
    req.on("error", reject);
  });
}

function sendJson(res, code, obj) {
  res.writeHead(code, { "Content-Type": "application/json" });
  res.end(JSON.stringify(obj));
}

const config = loadConfig();

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === "GET" && req.url === "/status") {
      return sendJson(res, 200, {
        running: state.running,
        status: state.status,
        metrics: state.metrics,
        reply: state.reply,
        voiceEnabled: state.voiceEnabled,
        lastPlan: state.lastPlan,
      });
    }

    if (req.method === "POST" && req.url === "/voice") {
      const body = await readJsonBody(req);
      state.voiceEnabled = typeof body.enabled === "boolean" ? body.enabled : !state.voiceEnabled;
      return sendJson(res, 200, { ok: true, voiceEnabled: state.voiceEnabled });
    }

    if (req.method === "POST" && req.url === "/stop") {
      state.abortRequested = true;
      state.status = "Stopping...";
      return sendJson(res, 200, { ok: true });
    }

    if (req.method === "POST" && req.url === "/listen") {
      const result = await runHelper("listen_once");
      return sendJson(res, 200, {
        ok: Boolean(result.ok),
        text: result.data?.text || "",
        message: result.message || "",
      });
    }

    if (req.method === "POST" && req.url === "/run") {
      if (state.running) {
        return sendJson(res, 409, { ok: false, message: "Already running a command" });
      }
      const body = await readJsonBody(req);
      const command = String(body.command || "").trim();
      if (!command) {
        return sendJson(res, 400, { ok: false, message: "Empty command" });
      }
      executeCommand(command);
      return sendJson(res, 202, { ok: true, message: "Started" });
    }

    sendJson(res, 404, { ok: false, message: "Not found" });
  } catch (err) {
    sendJson(res, 500, { ok: false, message: err.message });
  }
});

server.listen(config.serverPort, "127.0.0.1", () => {
  console.log(`Voice Companion server listening on http://127.0.0.1:${config.serverPort}`);
  console.log(`Planner model: ${config.plannerModel} (${config.ollamaUrl})`);
});
