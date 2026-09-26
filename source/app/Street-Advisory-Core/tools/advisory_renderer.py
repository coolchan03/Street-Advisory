#!/usr/bin/env python3
"""Render normalized Street Advisory records into deterministic external briefs."""
from __future__ import annotations
import argparse, hashlib, json, os, re, sys, tempfile
from pathlib import Path
from typing import Any

SA_P = re.compile(r"(?i)\bSA-P\d{3,}\b")


def clean(value: Any) -> str:
    text = "" if value is None else str(value)
    return SA_P.sub("synthetic practice case", text)


def md_cell(value: Any) -> str:
    return " ".join(clean(value).split()).replace("|", "\\|")


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix='.street-', suffix='.tmp', dir=str(path.parent))
    try:
        with os.fdopen(fd, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text); f.flush(); os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)


def make_action_plan(actions: list[str], supplied: Any = None) -> list[dict[str, str]]:
    out: list[dict[str, str]] = []
    if isinstance(supplied, list):
        for row in supplied:
            if not isinstance(row, dict): continue
            action = clean(row.get('action') or '').strip()
            if not action: continue
            out.append({
                'action': action,
                'owner': clean(row.get('owner') or 'UNASSIGNED - firm/operator to assign'),
                'timing': clean(row.get('timing') or 'UNASSIGNED - set during implementation'),
                'successMeasure': clean(row.get('successMeasure') or 'Record the observed result against this report ID.'),
            })
    if out: return out
    for action in actions:
        text = clean(action).strip()
        if not text: continue
        out.append({
            'action': text,
            'owner': 'UNASSIGNED - firm/operator to assign',
            'timing': 'UNASSIGNED - set during implementation',
            'successMeasure': 'Confirm completion and record the observed outcome against this report ID.',
        })
    return out


def finance_brief(src: dict[str, Any]) -> dict[str, Any]:
    agg = src.get('aggregate') or {}; wf = agg.get('waterfall') or {}; metrics = agg.get('metrics') or {}
    rows = src.get('rows') or []
    unknowns = sorted({clean(x) for r in rows for x in (r.get('unknowns') or []) if x})
    evidence = []
    for r in rows:
        synthetic = bool((r.get('provenance') or {}).get('synthetic'))
        evidence.append({
            'source': clean(r.get('source') or src.get('inputFile') or 'supplied structured data'),
            'type': 'synthetic-practice' if synthetic else 'firm-financial-data',
            'timeliness': clean(r.get('asOf') or 'not supplied'),
            'limitation': 'Internal synthetic practice; not external evidence.' if synthetic else 'Supplied structured row; no external benchmark inferred.',
            'confidence': 'practice-only' if synthetic else 'input-dependent',
        })
    impact = []
    for key, label in [('billing_realization','Billing realization'),('collection_rate','Collection rate'),('worked_to_cash','Worked-to-cash'),('effective_collected_rate','Effective collected rate'),('contribution','Contribution'),('contribution_margin','Contribution margin')]:
        value = metrics.get(key)
        if value is not None: impact.append({'metric': label, 'value': clean(value)})
    actions: list[str] = []
    if unknowns: actions.append('Resolve material missing inputs before relying on metrics that require them: ' + ', '.join(unknowns) + '.')
    if wf.get('worked_value') is not None and wf.get('billed_value') is not None: actions.append('Review worked-to-billed leakage and identify controllable write-down drivers.')
    if wf.get('billed_value') is not None and wf.get('cash_collected') is not None: actions.append('Review billed-to-cash leakage, aging, payment terms, and collection ownership.')
    if not actions: actions.append('Validate the supplied data and identify the next decision-specific input before drawing a pricing conclusion.')
    finding = 'The controller computed the displayed economics from supplied rows; interpretation must remain bounded by the supplied fields.'
    uncertainty = ('Missing inputs: ' + ', '.join(unknowns) + '.') if unknowns else 'No missing core waterfall inputs were identified; source quality and business context still require review.'
    return {
        'schemaVersion': 1, 'kind': 'street-advisory-executive-brief', 'sourceKind': 'structured-finance',
        'coreIssue': 'Matter economics snapshot from supplied structured financial data.',
        'executiveSummary': finding,
        'financialImpact': impact,
        'waterfall': {k: (clean(v) if v is not None else None) for k, v in wf.items()},
        'finding': finding,
        'uncertainty': uncertainty,
        'recommendedActions': actions,
        'actionPlan': make_action_plan(actions, src.get('actionPlan')),
        'evidenceMatrix': evidence,
        'truthBoundary': 'Synthetic practice identifiers are internal only; synthetic rows are not external benchmarks.',
    }


def generic_brief(src: dict[str, Any]) -> dict[str, Any]:
    evidence = []
    for item in (src.get('evidence') or []):
        if isinstance(item, dict):
            typ = clean(item.get('type') or 'evidence')
            synthetic = 'synthetic' in typ.lower() or bool(item.get('synthetic')) or bool(SA_P.search(str(item.get('source') or '')))
            evidence.append({
                'source': clean(item.get('source') or item.get('url') or 'preserved evidence'),
                'type': 'synthetic-practice' if synthetic else typ,
                'timeliness': clean(item.get('timeliness') or item.get('date') or 'not supplied'),
                'limitation': clean(item.get('limitation') or ('Internal synthetic practice; not external evidence.' if synthetic else 'See preserved source context.')),
                'confidence': clean(item.get('confidence') or 'not rated'),
            })
        else:
            evidence.append({'source': clean(item), 'type': 'evidence', 'timeliness': 'not supplied', 'limitation': 'See preserved source context.', 'confidence': 'not rated'})
    finding = clean(src.get('finding') or src.get('answer') or 'No normalized finding was supplied.')
    action = clean(src.get('nextAction') or src.get('next_action') or 'Confirm the next decision-specific action.')
    actions = [action]
    return {
        'schemaVersion': 1, 'kind': 'street-advisory-executive-brief', 'sourceKind': 'normalized-record',
        'coreIssue': clean(src.get('question') or src.get('task') or 'Street Advisory decision'),
        'executiveSummary': finding,
        'financialImpact': [], 'waterfall': {},
        'finding': finding,
        'uncertainty': clean(src.get('uncertainty') or src.get('limitations') or 'No explicit uncertainty statement was supplied.'),
        'recommendedActions': actions,
        'actionPlan': make_action_plan(actions, src.get('actionPlan')),
        'evidenceMatrix': evidence,
        'truthBoundary': 'Synthetic practice identifiers are internal only; synthetic examples cannot establish external benchmarks.',
    }


def finalize_brief(brief: dict[str, Any]) -> dict[str, Any]:
    brief['methodology'] = {
        'name': 'Street Advisory Methodology',
        'stage': 'report',
        'completedStages': ['scope','collect','standardize','compute','analyze','review','report'],
        'nextStages': ['feedback','improve'],
        'reviewBoundary': 'Rendering is deterministic presentation only; it does not promote or approve the input record.'
    }
    canonical = json.dumps(brief, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
    brief['reportId'] = 'SA-RPT-' + hashlib.sha256(canonical.encode('utf-8')).hexdigest()[:16]
    return brief


def render_md(b: dict[str, Any]) -> str:
    evidence_count = len(b.get('evidenceMatrix') or [])
    action_count = len(b.get('actionPlan') or [])
    lines = [
        '# Executive Decision Brief', '',
        f"Report ID: `{clean(b['reportId'])}`", '',
        '## Executive Summary', '', clean(b.get('executiveSummary') or b['finding']), '',
        '## Decision Snapshot', '',
        '| Item | Summary |', '| --- | --- |',
        f"| Core issue | {md_cell(b['coreIssue'])} |",
        f"| Current finding | {md_cell(b['finding'])} |",
        f"| Uncertainty | {md_cell(b['uncertainty'])} |",
        f"| Evidence rows | {evidence_count} |",
        f"| Action items | {action_count} |", '',
        '## Core Issue', '', clean(b['coreIssue']), '',
        '## Financial Impact', ''
    ]
    if b['financialImpact']:
        lines += ['| Metric | Controller-computed value |','| --- | ---: |']
        for x in b['financialImpact']: lines.append(f"| {md_cell(x['metric'])} | {md_cell(x['value'])} |")
    else:
        lines.append('No deterministic financial-impact metric was supplied in this normalized record.')
    lines += ['', '## Finding', '', clean(b['finding']), '', '## Revenue Waterfall', '']
    wf = b.get('waterfall') or {}
    if wf:
        lines += ['| Stage | Amount |','| --- | ---: |']
        for key, label in [('standard_value','Standard Value'),('worked_value','Worked Value'),('billed_value','Billed Value'),('cash_collected','Cash Collections')]:
            lines.append(f"| {label} | {md_cell(wf.get(key)) if wf.get(key) is not None else 'UNKNOWN'} |")
    else:
        lines.append('No validated revenue-waterfall data was supplied for this brief.')
    lines += ['', '## Action Plan', '', '| Action | Owner | Timing | Success measure |', '| --- | --- | --- | --- |']
    for a in b.get('actionPlan') or []:
        lines.append('| ' + ' | '.join(md_cell(a.get(k,'')) for k in ('action','owner','timing','successMeasure')) + ' |')
    if not b.get('actionPlan'):
        lines.append('| Confirm next decision-specific action | UNASSIGNED | UNASSIGNED | Record outcome |')
    lines += ['', '## Recommended Actions', '']
    for a in b.get('recommendedActions') or []:
        lines.append('- ' + clean(a))
    lines += [
        '', '## Uncertainty / Limits', '', clean(b['uncertainty']), '', clean(b['truthBoundary']), '',
        '## Evidence Matrix', '',
        '| Source | Type | Timeliness | Limitation | Confidence |','| --- | --- | --- | --- | --- |'
    ]
    if b.get('evidenceMatrix'):
        for e in b['evidenceMatrix']:
            vals = [md_cell(e.get(k,'')) for k in ('source','type','timeliness','limitation','confidence')]
            lines.append('| ' + ' | '.join(vals) + ' |')
    else:
        lines.append('| No evidence rows supplied | none | n/a | Do not treat this brief as externally substantiated. | none |')
    lines += [
        '', '## Feedback / Outcome Tracking', '',
        'After the firm acts, record client/operator feedback or observed outcomes against this report ID. Feedback is local evidence for Manager coaching and calibration; it never directly promotes knowledge.',
        '', f"Feedback report ID: `{clean(b['reportId'])}`",
        '', '## Methodology', '',
        'Scope -> collect -> standardize/provenance -> deterministic compute -> analyze -> independent review -> report -> feedback -> controlled improvement.'
    ]
    return '\n'.join(lines).rstrip() + '\n'


def main() -> int:
    ap = argparse.ArgumentParser(); ap.add_argument('--input', required=True); ap.add_argument('--output-dir', required=True); ns = ap.parse_args()
    try:
        path = Path(ns.input).expanduser().resolve(); out = Path(ns.output_dir).expanduser().resolve()
        src = json.loads(path.read_text(encoding='utf-8-sig'))
        kind = str(src.get('kind') or '')
        brief = finance_brief(src) if kind == 'street-advisory-structured-finance' else generic_brief(src)
        brief = finalize_brief(brief)
        payload = json.dumps(brief, ensure_ascii=False, indent=2)
        payload = SA_P.sub('synthetic practice case', payload)
        clean_brief = json.loads(payload)
        atomic_write(out/'executive-brief.json', payload + '\n')
        atomic_write(out/'executive-brief.md', render_md(clean_brief))
        print(json.dumps({'ok': True, 'reportId': clean_brief['reportId'], 'outputDirectory': str(out)})); return 0
    except Exception as exc:
        print('Advisory rendering failed: ' + str(exc), file=sys.stderr); return 2

if __name__ == '__main__':
    raise SystemExit(main())
