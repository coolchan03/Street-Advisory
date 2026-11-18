'use strict';
/*
 * Strictly scoped to Street Advisory's two read-only registry queries.
 * This file is loaded only into the child OpenClaw CLI launched by
 * OPENCLAW-CLI-BOUNDED-PROBE.cjs. Its parent verifies a complete JSON response
 * before explicitly allowing the CLI to terminate with exit code 0.
 *
 * This avoids abandoned CLI timers and Windows taskkill for successful probes.
 * Never load this hook into the persistent OpenClaw Gateway.
 */
const crypto = require('node:crypto');
const nonce = process.env.STREET_OPENCLAW_IPC_NONCE || '';
const cmd = process.argv[2];
const permitted = (cmd === 'agents' || cmd === 'plugins') &&
                  process.argv[3] === 'list' &&
                  process.argv[4] === '--json';
if (permitted && /^[0-9a-f]{32}$/.test(nonce) && typeof process.send === 'function') {
    let acknowledged = false;
    // The packaged CLI can call process.exit(1) immediately after printing
    // a complete registry. Defer ONLY that owned one-shot exit briefly so the
    // parent can validate the full JSON and acknowledge success. An invalid or
    // incomplete response still exits with 1 after the short grace interval.
    const originalExit = process.exit.bind(process);
    let pendingExit = null;
    process.exit = function oneShotRegistryExit(code) {
        if (!acknowledged && code === 1 && process.connected) {
            if (pendingExit === null) {
                pendingExit = setTimeout(() => originalExit(1), 1500);
            }
            return;
        }
        if (pendingExit !== null) clearTimeout(pendingExit);
        return originalExit(code);
    };
    process.on('message', msg => {
        if (acknowledged || !msg ||
            msg.type !== 'street-openclaw-registry-complete' ||
            msg.nonce !== nonce) return;
        acknowledged = true;
        // Parent has verified the entire registry response received on stdout.
        // No work or model action remains; a clean exit releases lingering
        // watchers/timers without waiting for unrelated handles.
        process.exitCode = 0;
        process.stdout.write('', () => {
            try { process.disconnect(); } catch (_) {}
            process.exit(0);
        });
    });
}
