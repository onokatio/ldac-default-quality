// Runs webroot/index.html in jsdom with a fake KernelSU `ksu` object whose
// exec() runs the real (path-rewritten) ldacq.sh under busybox with the
// harness's fake getprop/resetprop.
const fs = require("fs");
const { exec } = require("child_process");
const { JSDOM } = require("jsdom");

const htmlPath = process.argv[2];
const html = fs.readFileSync(htmlPath, "utf8");
const MODREAL = process.env.MODREAL;
const MODTEST = process.env.MODTEST;
const BUSYBOX = process.env.BUSYBOX;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function waitFor(fn, ms = 5000) {
  const end = Date.now() + ms;
  while (Date.now() < end) { if (fn()) return true; await sleep(20); }
  throw new Error("timeout waiting");
}

function makeDom(withKsu, state) {
  return new JSDOM(html, {
    runScripts: "dangerously",
    pretendToBeVisual: true,
    beforeParse(window) {
      if (!withKsu) return;
      window.ksu = {
        exec(cmd, opts, cb) {
          if (typeof cmd !== "string" || typeof opts !== "string" || typeof window[cb] !== "function") {
            throw new Error("bad ksu.exec call");
          }
          if (state.fail && / set /.test(cmd)) {
            setTimeout(() => window[cb](1, "", "simulated failure"), 10);
            return;
          }
          const real = cmd.split(MODREAL).join(MODTEST);
          exec(real, { shell: process.env.BBSH, env: process.env }, (err, stdout, stderr) => {
            window[cb](err ? (err.code || 1) : 0, stdout, stderr);
          });
        },
        toast() {},
      };
    },
  });
}

(async () => {
  const state = { fail: false };
  const dom = makeDom(true, state);
  const d = dom.window.document;
  const form = d.getElementById("opts");
  const checked = () => (form.querySelector("input:checked") || {}).value;
  const notBusy = () => !form.classList.contains("busy");

  await waitFor(() => notBusy() && checked() !== undefined);
  console.log(
    "initial checked=" + checked() +
    " offloadWarn=" + (d.getElementById("warnOffload").classList.contains("hidden") ? "hidden" : "shown") +
    " stack=" + d.getElementById("sStack").textContent +
    " prop=" + d.getElementById("sProp").textContent
  );

  const pick = (v) => {
    const r = form.querySelector('input[value="' + v + '"]');
    r.checked = true;
    r.dispatchEvent(new dom.window.Event("change", { bubbles: true }));
  };

  pick("1");
  await sleep(30);
  await waitFor(notBusy);
  await waitFor(() => d.getElementById("sProp").textContent.startsWith("1"));
  console.log("after-set snack=" + d.getElementById("snack").textContent + " prop=" + d.getElementById("sProp").textContent);

  state.fail = true;
  pick("3");
  await sleep(30);
  await waitFor(notBusy);
  console.log("after-fail checked=" + checked());
  state.fail = false;

  d.getElementById("btnCodec").click();
  await waitFor(() => !/取得中/.test(d.getElementById("codec").textContent));
  console.log("codec=" + d.getElementById("codec").textContent.split("\n")[0]);

  const dom2 = makeDom(false, state);
  await sleep(50);
  console.log("noksu shown=" + !dom2.window.document.getElementById("noksu").classList.contains("hidden"));
  process.exit(0);
})().catch((e) => { console.log("ERROR " + e.stack); process.exit(1); });
