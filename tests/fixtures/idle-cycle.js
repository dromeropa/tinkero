// Plays an idle cycle against the functions, timers and handlers of the idle service, taken from
// its QML, with a clock of its own. Usage: node idle-cycle.js Service.qml STEP...
//   idle      nobody has touched anything for the first timeout (at 150 s)
//   input     the user is back: both monitors say so
//   pause     a second without input after that
//   resume    the compositor ends the idle state although nobody touched anything, as Hyprland does
//             when a layer that held the keyboard goes away
//   focus     Hyprland tells that a window got the keyboard, and nothing more
//   refocus   the same, and fcitx5 sends the window the modifiers: activity for both monitors, right
//             after it. Repeated before a pause, it is one window after the other
//   exit:N    the screensaver's command ends with N
//   unlock    the session is unlocked without input, as a finger does it
//   awake     stay-awake is turned on
//   inhibit   an app asks over D-Bus not to idle
//   lock:N    before idle: the lock comes N seconds after the screensaver
//   +N        N seconds pass
// Prints what was started, as name@second; rearm is the idle monitor starting over.
const fs = require("fs"), path = require("path")
const [file, ...steps] = process.argv.slice(2)
const qml = fs.readFileSync(file, "utf8")
const started = []
let now = 150

const scope = {
  stayAwakeStateLoaded: true, shell: { sessionLocked: false }, JSON, Array, Qt: { callLater() {} },
  idleTimersEnabled: true, screensaverEnabled: true, lockEnabled: true,
  screensaverTimeoutSeconds: 150, lockTimeoutSeconds: 300, firstIdleTimeoutSeconds: 150,
  screensaverDelaySeconds: 0, lockDelaySeconds: 150,
  idledThisCycle: false, screensaverStartedThisCycle: false, lastEvent: "", lastEventAt: "",
  IdleModel: require(path.join(path.dirname(file), "IdleModel.js")),
  console: { log() {} }, Math, Number, String, Date, isFinite,
}
scope.root = scope
// compile CODE with the QML names in scope
const inScope = code => new Function("scope", "with (scope) { return " + code + " }")(scope)
// the text of the object whose id is ID, from its id to its closing brace
const block = id => (qml.match(new RegExp("\\n    id: " + id + "\\n([^]*?)\\n  }")) || [])[1]
// the code of a handler: a block, or the rest of its line
const handler = (text, name, args = "", indent = "    ") => {
  const found = text && text.match(new RegExp("\\n" + indent + name + ":? (?:function\\([^)]*\\) )?(\\{\\n[^]*?\\n" + indent + "\\}|.*)"))
  return found ? inScope("function(" + args + ") { " + found[1] + " }") : () => {}
}

for (const found of qml.matchAll(/^  function (\w+)(\([^]*?\n  \})$/gm)) scope[found[1]] = inScope("function" + found[2])
const timers = [...qml.matchAll(/^  Timer \{\n    id: (\w+)$/gm)].map(([, id]) => {
  const timer = {
    interval: Number((block(id).match(/interval: (\d+)/) || [])[1]), running: false,
    restart() { if (id === "idleMonitorRearmTimer") started.push("rearm@" + now); this.running = true; this.due = now + this.interval / 1000 },
    stop() { this.running = false },
    fire: handler("\n" + block(id), "onTriggered"),
  }
  return scope[id] = timer
})
for (const [, id] of qml.matchAll(/^  Process \{\n    id: (\w+)$/gm)) {
  let running = false
  scope[id] = {
    get running() { return running },
    set running(value) { if (value) started.push(id.replace("Process", "") + "@" + now); running = value },
    exited: handler("\n" + block(id), "onExited", "exitCode, exitStatus"),
  }
}
const monitors = [...qml.matchAll(/^  IdleMonitor \{\n    id: (\w+)$/gm)].map(([, id]) =>
  scope[id] = { isIdle: false, timeout: 150, inputOnly: /respectInhibitors: false/.test(block(id)), changed: handler("\n" + block(id), "onIsIdleChanged") })
// one monitor after the other, as the compositor tells them
const set = (list, idle) => { for (const m of list) if (m.isIdle !== idle) { m.isIdle = scope.isIdle = idle; m.changed() } }
// what changes idleEnabled also turns the monitors off, before the next statement runs
const derived = name => inScope("function() { return " + qml.match(new RegExp("readonly property bool " + name + ": (.*)"))[1] + " }")
Object.defineProperty(scope, "appInhibited", { get: derived("appInhibited") })
Object.defineProperty(scope, "idleEnabled", { get: derived("idleEnabled") })
Object.defineProperty(scope, "sessionLocked", { get: derived("sessionLocked") })
const watched = (name, value, changed = () => {}) => Object.defineProperty(scope, name, {
  get: () => value, set(next) { value = next; if (!scope.idleEnabled) set(monitors, false); changed() },
})
watched("stayAwake", false)
watched("appInhibitors", [], handler(qml, "onAppInhibitedChanged", "", "  "))

function pass(seconds) {
  const end = now + seconds
  for (;;) {
    const next = timers.filter(t => t.running && t.due <= end).sort((a, b) => a.due - b.due)[0]
    if (!next) break
    now = next.due; next.running = false; next.fire()
  }
  now = end
}
for (const step of steps) {
  if (step === "idle") set([...monitors].sort((a, b) => b.inputOnly - a.inputOnly), true)
  else if (step === "input") set(monitors, false)
  else if (step === "pause") set(monitors.filter(m => m.inputOnly), true)
  else if (step === "resume") set(monitors.filter(m => !m.inputOnly), false)
  else if (step === "focus" || step === "refocus") {
    handler(qml.slice(qml.indexOf("target: Hyprland")), "function onRawEvent\\(event\\)", "event")({ name: "activewindowv2", data: "5592643049e0" })
    if (step === "refocus") set(monitors, false)
  }
  else if (step.startsWith("exit:")) { scope.screensaverProcess.running = false; scope.screensaverProcess.exited(Number(step.slice(5)), 0) }
  else if (step === "unlock") handler(qml, "onSessionLockedChanged", "", "  ")()
  else if (step === "awake") scope.applyStayAwake(true, false, "test")
  else if (step === "inhibit") scope.applyAppInhibitors('{"inhibitors":[{"app":"player"}]}')
  else if (step.startsWith("lock:")) scope.lockDelaySeconds = Number(step.slice(5))
  else if (step.startsWith("+")) pass(Number(step.slice(1)))
  else throw new Error("unknown step " + step)
}
console.log(started.join(" "))
