'use strict';
/*
 * Street Advisory - bounded, evidence-preserving OpenClaw CLI JSON probe.
 * Does not patch OpenClaw. It observes child stdout via a PIPE (not Windows'
 * exclusively locked redirected file). A nonterminating child is killed only
 * after complete, schema-valid JSON has been captured, and reported as a WARN.
 * Usage: node OPENCLAW-CLI-BOUNDED-PROBE.cjs agents|plugins <portable-cli-path>
 */
const cp = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');

const kind = process.argv[2];
const cli = process.argv[3];
if (!['agents','plugins'].includes(kind) || !cli || !path.isAbsolute(cli)) {
    process.stderr.write('BOUNDED_OPENCLAW_USAGE_ERROR\n'); process.exit(2);
}
if (process.platform === 'win32' &&
    !path.resolve(cli).toLowerCase().startsWith('p:\\ai projects\\street advisory\\')) {
    process.stderr.write('BOUNDED_OPENCLAW_P_ONLY_PATH_REQUIRED\n'); process.exit(2);
}
if (!fs.existsSync(cli)) {
    process.stderr.write('BOUNDED_OPENCLAW_EXECUTABLE_MISSING\n'); process.exit(2);
}
const args = [kind, 'list', '--json'];
const ext = path.extname(cli).toLowerCase();
let exe = cli, allArgs = args, shell = false;
let ipcOneShot = false;
let ipcNonce = '';
let child;
try {
    // The bundled CLI's normal entry can hold plugin timers even after it has
    // produced the complete registry. Launch Node DIRECTLY, not via cmd.exe,
    // and preload a process-local IPC exit handler only for these two read-only
    // queries. The persistent Gateway never loads this handler.
    const bundledEntry = path.join(path.dirname(cli), 'node_modules', 'openclaw', 'openclaw.mjs');
    const ipcHook = path.join(__dirname, 'OPENCLAW-ONESHOT-IPC-EXIT.cjs');
    if (['openclaw.cmd','openclaw.ps1','openclaw'].includes(path.basename(cli).toLowerCase()) &&
        fs.existsSync(bundledEntry) && fs.existsSync(ipcHook)) {
        ipcOneShot = true;
        ipcNonce = require('node:crypto').randomBytes(16).toString('hex');
        child = cp.fork(bundledEntry, args, {
            execPath: process.execPath,
            execArgv: ['--require', ipcHook],
            cwd: process.cwd(),
            windowsHide: true,
            env: {
                ...process.env,
                NODE_DISABLE_COMPILE_CACHE: '1',
                STREET_OPENCLAW_IPC_NONCE: ipcNonce
            },
            stdio: ['ignore','pipe','pipe','ipc']
        });
    } else {
        if (ext === '.ps1') {
            exe = path.join(process.env.SystemRoot || 'C:\\Windows',
                'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
            allArgs = ['-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',cli,...args];
        } else if (ext === '.cmd' || ext === '.bat') {
            shell = true;
        }
        child = cp.spawn(exe, allArgs, {
            shell, cwd: process.cwd(), env: process.env, windowsHide: true,
            stdio: ['ignore','pipe','pipe']
        });
    }
} catch (err) {
    process.stderr.write('BOUNDED_OPENCLAW_SPAWN_FAILED: '+err.message+'\n');
    process.exit(2);
}
let stdout = '', stderr = '', validated = '', finished = false;
let graceTimer = null, hardTimer = null, killTimer = null;
const maxOutput = 4 * 1024 * 1024;
const isValid = obj => {
    if (kind === 'agents') {
        return Array.isArray(obj) && obj.length > 0 &&
            obj.every(x => x && typeof x.id === 'string');
    }
    return obj && Array.isArray(obj.plugins) && obj.plugins.length > 0 &&
        obj.plugins.every(x => x && typeof x.id === 'string');
};
function finish(code, message) {
    if (finished) return;
    finished = true;
    clearTimeout(graceTimer); clearTimeout(hardTimer); clearTimeout(killTimer);
    if (message) process.stderr.write(message+'\n');
    // Only the parsed, validated JSON is ever emitted to stdout.
    if (validated) process.stdout.write(validated+'\n', () => process.exit(code));
    else process.exit(code);
}
function stopOwnedChild(reason) {
    if (finished || !child || !child.pid) return finish(2, reason+': child missing');
    if (process.platform === 'win32') {
        let killer;
        try {
            killer = cp.spawn('taskkill.exe',
                ['/PID', String(child.pid), '/T', '/F'],
                {stdio:'ignore', windowsHide:true});
            killer.on('error',()=>{});
        } catch (_) {}
    } else {
        try { child.kill('SIGTERM'); } catch (_) {}
    }
    killTimer = setTimeout(() => finish(validated ? 3 : 2, reason), 6000);
}
child.on('error',err => finish(2,'BOUNDED_OPENCLAW_CHILD_ERROR: '+err.message));
child.stdout.on('data',chunk => {
    stdout += chunk.toString('utf8');
    if (stdout.length > maxOutput) {
        stopOwnedChild('BOUNDED_OPENCLAW_STDOUT_OVERSIZED');
        return;
    }
    if (validated) return;
    try {
        const obj = JSON.parse(stdout.trim());
        if (!isValid(obj)) return;
        validated = JSON.stringify(obj);
        if (ipcOneShot && child.connected) {
            // The child exits itself only AFTER our complete JSON validation.
            child.send({
                type: 'street-openclaw-registry-complete',
                nonce: ipcNonce
            }, err => {
                if (err && !finished) {
                    stopOwnedChild('BOUNDED_OPENCLAW_IPC_ACK_FAILED');
                }
            });
            graceTimer = setTimeout(() => {
                if (!finished) stopOwnedChild('BOUNDED_OPENCLAW_IPC_EXIT_TIMEOUT');
            }, 8000);
        } else {
            // Legacy fixture / unsupported package: retain honest forced-exit WARN.
            graceTimer = setTimeout(() => {
                if (!finished) stopOwnedChild('BOUNDED_OPENCLAW_COMPLETE_JSON_BUT_CLI_DID_NOT_EXIT');
            }, 4000);
        }
    } catch (_) { /* JSON still streaming: wait for the next chunk. */ }
});
child.stderr.on('data',chunk => {
    // Keep only a bounded tail; messages do not contaminate stdout JSON.
    stderr = (stderr + chunk.toString('utf8')).slice(-2400);
});
child.on('close',code => {
    if (finished) return;
    if (validated) {
        if (code === 0) finish(0,'BOUNDED_OPENCLAW_COMPLETE_AND_EXITED childPid='+child.pid+' ipc='+ipcOneShot);
        else finish(3,'BOUNDED_OPENCLAW_COMPLETE_JSON_CHILD_EXIT='+code+' childPid='+child.pid+' ipc='+ipcOneShot+' stderr='+stderr.slice(-850));
    } else {
        finish(2,'BOUNDED_OPENCLAW_INVALID_OR_MISSING_JSON childExit='+code+
            ' stderr='+stderr.slice(-700));
    }
});
hardTimer=setTimeout(() => {
    if (!finished) stopOwnedChild('BOUNDED_OPENCLAW_HARD_TIMEOUT');
},180000);
