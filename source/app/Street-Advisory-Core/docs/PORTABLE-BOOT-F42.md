# Street Advisory F42 Portable Boot

Use `START-STREET-PORTABLE-ONECLICK.bat` from the extracted F42 package. Leave the USB state intact.

The expected path is unchanged through runtime policy. If OpenClaw Gateway reports the known managed-plugin peer-link/payload convergence failure, F42 performs one supported bounded `openclaw update repair` without Gateway restart or automatic capability acceptance, then retries the private Gateway once.

If OpenClaw asks for plugin capability consent, F42 stops and names `OPENCLAW_PLUGIN_CAPABILITY_REVIEW_REQUIRED`; Street will not silently approve capabilities. If repair fails, the OpenClaw output is preserved in `OPENCLAW_PLUGIN_REPAIR_FAILED`. Other Gateway failures are not converted into repair attempts.

Successful Gateway readiness is followed by the existing runtime handoff probe and dashboard start.
