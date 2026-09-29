# Street Advisory F46 Portable Boot

1. Plug in the existing Street Advisory USB and confirm Windows mounts it.
2. Extract F46 to a short local path such as `C:\StreetF46\` and run `START-STREET-PORTABLE-ONECLICK.bat`.
3. The package is hash/manifest/native-PowerShell-parse verified before U5 writes to the USB.
4. The USB remains the **USB-authoritative** source of truth for portable mutable Street/OpenClaw state and governed knowledge.
5. Historical roots such as `D:\Street Advisory` are migration evidence only; those old drives do not need to exist.
6. F46 performs no plugin package-manager install/update/Doctor mutation during normal portable startup. A broken optional plugin may be quarantined only in the isolated session config; a final bounded core-only session can disable all plugins without modifying the authoritative USB config.
7. `LOCAL AI READY` is not emitted until the owned Ollama server can complete a real bounded inference using the required model.
8. Destination-host admission considers installed RAM plus available memory/commit headroom and may lower the context ceiling rather than fail later under pressure.
9. Critical host-bound OpenClaw workspace/agent paths fail before Gateway. Optional host-bound browser/plugin/extra-path/SecretRef dependencies are reported as degraded instead of blocking local AI when safe.
10. After Gateway readiness, Street runs a bounded real OpenClaw web-search canary. Failure changes only `INTERNET RESEARCH` readiness; the dashboard/local AI continue.
11. Windows sleep inhibition is requested for the active portable session and released during cleanup; Street does not change the permanent Windows power plan.
12. On normal shutdown, wait for `PortableDiagnostics\SAFE-TO-REMOVE.txt`, then use Windows Eject/Safely Remove Hardware before unplugging.

For a deep model-integrity check after an unsafe removal, suspected media error, or before a physical two-computer continuity test, run `Application\tools\VERIFY-STREET-PORTABLE-MODEL-DEEP.ps1` from the USB appliance. It hashes every Ollama blob and compares it with the digest encoded in the blob filename.

Optional degradation does not mean silent success: `PortableDiagnostics\startup\DEGRADED-CAPABILITIES-LATEST.json` records session-only capability quarantine. Critical local-AI, containment, model-generation, state-integrity, or ownership failures remain fail-closed.
