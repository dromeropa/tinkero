// Asks for the lock as the shell does, with the functions of the lock service taken from its QML and
// the commands it starts run for real. Usage: node lock-begin.js Service.qml STEP...
//   lock      the lock is asked for over IPC: the key, the menu, idling, and the monitor before sleep
//   stranded  the shell finds the session locked with nobody to unlock it, and takes the lock over
//   secure    the compositor says that the lock covers every screen
//   unlock    the user is back
//   no-pam    from here on the password file is missing
//   no-spawn  from here on no command can be started
// Prints what each step led to, in order: the answer, the events of the lock, and each command that
// was started. "slow" is added when a step took longer than a command may hold it up.
const fs = require("fs"), { spawn } = require("child_process")
const [file, ...steps] = process.argv.slice(2)
const qml = fs.readFileSync(file, "utf8")
const out = []
let spawns = true

const idle = { running: false, start() { this.running = true }, restart() { this.running = true }, stop() { this.running = false } }
const scope = {
  passwordPamConfigured: true, lockRequested: false, pendingSessionLock: false, strandedLock: false,
  sessionLock: { locked: false, secure: false }, publishSessionLocked: null,
  passwordPam: { active: false }, fingerprintPam: { active: false },
  Qt: { callLater() {} }, Math, Date, String, Number, JSON, console: { log() {}, warn() { out.push("warned") } },
  Quickshell: {
    execDetached(command) {
      if (!spawns) throw new Error("cannot start " + command)
      out.push("run:" + command.join(" "))
      const child = spawn(command[0], command.slice(1), { detached: true, stdio: "ignore" })
      child.on("error", () => {}); child.unref()
    },
  },
}
for (const [, id] of qml.matchAll(/^  Timer \{\n    id: (\w+)$/gm)) scope[id] = { ...idle }
scope.root = new Proxy(scope, {})
// names that only these functions set are the component's own, and start empty
const inScope = code => new Function("scope", "with (scope) { return " + code + " }")(new Proxy(scope, { has: (t, k) => typeof k === "string" && (k in t || !(k in globalThis)) }))
for (const found of qml.matchAll(/^  function (\w+)(\([^]*?\n  \})$/gm)) scope[found[1]] = inScope("function" + found[2])
const logged = scope.logEvent
scope.logEvent = event => { out.push(event.replace(/:.*/, "")); logged(event) }
scope.runWake = () => {}
const ipc = inScope("function" + qml.match(/^    function lock(\(\)): string (\{[^]*?\n    \})$/m).slice(1).join(" "))
const secured = inScope("function(secure) {" + qml.match(/^    onSecureStateChanged: \{\n([^]*?)\n    \}$/m)[1] + "}")

for (const step of steps) {
  const start = Date.now()
  if (step === "lock") out.push(ipc())
  else if (step === "stranded") { scope.strandedLock = true; scope.recoverStrandedLock() }
  else if (step === "secure") { scope.sessionLock.locked = scope.sessionLock.secure = true; secured(true) }
  else if (step === "unlock") { scope.finishUnlock(); scope.sessionLock.secure = false; secured(false) }
  else if (step === "no-pam") scope.passwordPamConfigured = false
  else if (step === "no-spawn") spawns = false
  else throw new Error("unknown step " + step)
  if (Date.now() - start > 250) out.push("slow")
}
out.push(scope.sessionLock.secure ? "locked" : scope.lockRequested && scope.sessionLockStabilizeTimer.running ? "coming" : "open")
console.log(out.join(" "))
