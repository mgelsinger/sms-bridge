// Drives the installed SMS Bridge window through WebView2's DevTools port, the way a
// person would: read the text on screen, click by label, type into fields, or run
// JavaScript in the window. For checking a build on a real PC without a person.
//
// Quit SMS Bridge from its tray icon first (right-click, Quit): only one copy runs, so
// a second start just shows the running one and the port never opens. Then start it
// with the port open, for that one process only (PowerShell):
//   $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--remote-debugging-port=9223"
//   Start-Process "$env:LOCALAPPDATA\SMS Bridge\sms-bridge-desktop.exe"
// When done, quit and start the app normally so the port is closed again.
//
// Usage (Node 22 or newer, no dependencies):
//   node tools/dev/cdp.mjs text                      the window's visible text; refused
//                                                    unless CDP_ALLOW_TEXT=1 (see below)
//   node tools/dev/cdp.mjs eval "<js>"               evaluate; promises are awaited
//   node tools/dev/cdp.mjs file <script.js>          evaluate a file (avoids shell quoting)
//   node tools/dev/cdp.mjs click "<label>"           click a button by its text or aria-label
//   node tools/dev/cdp.mjs type "<aria-label>" "<text>"   set an input's value
//   node tools/dev/cdp.mjs wait "<text>" [seconds]   wait until the text is on screen
//   node tools/dev/cdp.mjs state                     the app's connection state
//
// click reaches buttons, links and menu items only. Tick a checkbox with eval, and
// only after the person has compared what it asks about.
//
// The window shows the owner's private texts. `text` prints everything on screen,
// message bodies and phone numbers included, so it is refused unless CDP_ALLOW_TEXT=1
// is set, and that is for a window showing emulator or mock-phone data only. On the
// real PC use `state`, `wait`, `click`, and `eval` expressions that return ids,
// counts and flags. On the real PC never click Send, Call, Answer or Unpair, and never
// type into the message box: texts and calls from his number are his to make.
import { readFileSync } from "node:fs";

const PORT = process.env.CDP_PORT ?? "9223";
const TIMEOUT_MS = Number(process.env.CDP_TIMEOUT ?? 30) * 1000;
if (!/^\d{1,5}$/.test(PORT)) {
  console.error("CDP_PORT must be a port number.");
  process.exit(2);
}
const [cmd, a, b] = process.argv.slice(2);
if (!cmd) {
  console.error("usage: node tools/dev/cdp.mjs text | eval <js> | file <path> | click <label> | type <aria-label> <text> | wait <text> [seconds] | state");
  process.exit(2);
}

let targets;
try {
  targets = await (await fetch(`http://127.0.0.1:${PORT}/json`)).json();
} catch {
  console.error(`No DevTools port on 127.0.0.1:${PORT}. Start the app with WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=${PORT}.`);
  process.exit(1);
}
const page = targets.find((t) => t.type === "page");
if (!page) {
  console.error("The app has no window to attach to.");
  process.exit(1);
}

// Only ever talk to this machine.
if (!["127.0.0.1", "localhost", "[::1]"].includes(new URL(page.webSocketDebuggerUrl).hostname)) {
  console.error("The DevTools address is not local; refusing to connect.");
  process.exit(1);
}
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((resolve, reject) => {
  ws.onopen = resolve;
  ws.onerror = () => reject(new Error("could not attach to the window"));
});
let nextId = 1;
const pending = new Map();
ws.onmessage = (ev) => {
  const msg = JSON.parse(ev.data);
  const waiter = msg.id && pending.get(msg.id);
  if (!waiter) return;
  pending.delete(msg.id);
  if (msg.error) waiter.reject(new Error(msg.error.message));
  else waiter.resolve(msg.result);
};
ws.onclose = () => {
  for (const waiter of pending.values()) waiter.reject(new Error("the window closed the connection"));
  pending.clear();
};
const send = (method, params = {}) =>
  new Promise((resolve, reject) => {
    const id = nextId++;
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error("no answer from the window; a confirm or alert box may be open"));
    }, TIMEOUT_MS);
    pending.set(id, {
      resolve: (v) => { clearTimeout(timer); resolve(v); },
      reject: (e) => { clearTimeout(timer); reject(e); },
    });
    ws.send(JSON.stringify({ id, method, params }));
  });
const evaluate = async (expression) => {
  const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
  return r.result.value;
};
const q = (s) => JSON.stringify(s);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let out;
let failed = false;
try {
  if (cmd === "text") {
    if (process.env.CDP_ALLOW_TEXT === "1") {
      out = await evaluate("document.body.innerText");
    } else {
      out = "refused: `text` prints message bodies and phone numbers. Use state, wait, click or eval; set CDP_ALLOW_TEXT=1 only for emulator or mock-phone data.";
      failed = true;
    }
  } else if (cmd === "eval") {
    out = await evaluate(a);
  } else if (cmd === "file") {
    out = await evaluate(readFileSync(a, "utf8"));
  } else if (cmd === "state") {
    out = await evaluate("window.__TAURI_INTERNALS__.invoke('app_state').then((s) => JSON.stringify({ paired: Boolean(s.paired), conn: s.conn }))");
  } else if (cmd === "click") {
    // Buttons and links only, matched on aria-label first, then on their exact text.
    out = await evaluate(`(() => {
      const want = ${q(a)};
      const all = [...document.querySelectorAll('button, a, [role="button"], [role="menuitem"], [role="menuitemcheckbox"]')];
      const el = all.find((e) => e.getAttribute('aria-label') === want) ?? all.find((e) => e.innerText.trim() === want);
      if (!el) return 'not found: ' + want;
      el.click();
      return 'clicked: ' + want;
    })()`);
    failed = String(out).startsWith("not found");
  } else if (cmd === "type") {
    // React tracks input values itself, so set the value through the native setter.
    out = await evaluate(`(() => {
      const el = document.querySelector('input[aria-label=' + ${q(q(a))} + '], textarea[aria-label=' + ${q(q(a))} + ']');
      if (!el) return 'not found: ' + ${q(a)};
      const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
      Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, ${q(b ?? "")});
      el.dispatchEvent(new Event('input', { bubbles: true }));
      return 'typed into: ' + ${q(a)};
    })()`);
    failed = String(out).startsWith("not found");
  } else if (cmd === "wait") {
    const deadline = Date.now() + Number(b ?? 30) * 1000;
    out = `not seen within ${b ?? 30} s: ${a}`;
    failed = true;
    while (Date.now() < deadline) {
      if (await evaluate(`document.body.innerText.includes(${q(a)})`)) {
        out = `seen: ${a}`;
        failed = false;
        break;
      }
      await sleep(500);
    }
  } else {
    out = `unknown command: ${cmd}`;
    failed = true;
  }
} catch (e) {
  out = `error: ${e instanceof Error ? e.message : String(e)}`;
  failed = true;
}
ws.onclose = null;
ws.close();
console.log(typeof out === "string" ? out : JSON.stringify(out));
process.exitCode = failed ? 1 : 0;
