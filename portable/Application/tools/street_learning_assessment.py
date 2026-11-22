#!/usr/bin/env python3
"""Street Advisory assessment state engine, schema v1. Python stdlib only.

Learning phases are separated so interruptions cannot turn a missed transport
response into a fake PASS. All writes are restricted to the P: Street data root.
This engine never promotes a knowledge capsule or certifies a factual claim.
"""
from __future__ import annotations
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile

ROOT = Path(r"P:\AI Projects\Street Advisory")
STATE = ROOT / "StreetAdvisoryData" / "learning"
BANK = STATE / "knowledge" / "records"
LIFECYCLE = STATE / "knowledge" / "lifecycle-index.json"
ASSESS = STATE / "assessments"
TASKS = ASSESS / "tasks"
LOG = ASSESS / "events.jsonl"
MAX_CAPSULE_BYTES = 4_194_304
NOW = lambda: dt.datetime.now(dt.timezone.utc)
INTERVAL_DAYS = (1, 3, 7, 30)


class AssessmentError(Exception):
    pass


def iso(when=None):
    return (when or NOW()).isoformat().replace("+00:00", "Z")


def parse_date(value):
    return dt.datetime.fromisoformat(str(value).replace("Z", "+00:00"))


def verify_root(root):
    if Path(root).resolve() != ROOT.resolve():
        raise AssessmentError("Only this P: Street Advisory root is allowed")
    if os.name == "nt" and ROOT.drive.upper() != "P:":
        raise AssessmentError("P-only assessment storage")
    if not (ROOT / "Application" / "lib" / "LearningLoop.ps1").is_file():
        raise AssessmentError("Invalid portable Street root")
    for parent in (ROOT, STATE, ASSESS, TASKS):
        if parent.is_symlink():
            raise AssessmentError("Refusing symlinked state directory")
    return ROOT


def load_json(path, max_bytes=MAX_CAPSULE_BYTES):
    if not path.is_file() or path.is_symlink():
        raise AssessmentError("Missing/non-regular file: " + str(path))
    if path.stat().st_size > max_bytes:
        raise AssessmentError("Oversized file: " + str(path))
    obj = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(obj, dict):
        raise AssessmentError("Expected JSON object")
    return obj


def write_json(path, obj):
    if path.is_symlink() or path.parent.is_symlink():
        raise AssessmentError("Refusing symlinked assessment path")
    TASKS.mkdir(parents=True, exist_ok=True)
    data = json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    fd, tmp = tempfile.mkstemp(prefix="._assess_", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as out:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def ledger(event, task_id, fields=None):
    ASSESS.mkdir(parents=True, exist_ok=True)
    record = {"timestampUtc": iso(), "event": event, "taskId": task_id}
    record.update(fields or {})
    with LOG.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(record, ensure_ascii=False, separators=(",", ":")) + "\n")


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def lifecycle_lookup(capsule_id):
    source = load_json(LIFECYCLE)
    for item in source.get("entries", []):
        if isinstance(item, dict) and item.get("capsuleId") == capsule_id:
            return item
    return None


def allowed_capsule(path):
    candidate = path.resolve()
    if candidate.parent != BANK.resolve() or not re.fullmatch("[0-9a-f]{64}\\.json", path.name):
        raise AssessmentError("Capsule path is not an exact canonical record")
    data = load_json(path)
    if data.get("capsuleId") != path.stem or data.get("status") != "accepted":
        raise AssessmentError("Capsule is not an accepted canonical record")
    review = data.get("review") or {}
    if review.get("louisDecision") not in ("ACCEPT", "ACCEPT_WITH_CAUTION"):
        raise AssessmentError("Capsule lacks the required existing Louis acceptance")
    core = data.get("core") or {}
    for field in ("question", "finding"):
        if not isinstance(core.get(field), str) or not core[field].strip():
            raise AssessmentError("Accepted capsule lacks " + field)
    evidence = core.get("evidence")
    # Real canonical Street capsules carry structured provenance arrays.
    # Test material may be supported by either a bounded citation list or
    # the earlier single-string schema. Do not weaken source verification.
    if isinstance(evidence, str):
        supported = bool(evidence.strip())
    elif isinstance(evidence, list) and len(evidence) <= 80:
        supported = any((isinstance(x, str) and bool(x.strip()))
                        or (isinstance(x, dict) and bool(x)) for x in evidence)
    else:
        supported = False
    if not supported:
        raise AssessmentError("Accepted capsule lacks usable source evidence")
    if not data.get("learnerScope") or not data.get("objectiveId"):
        raise AssessmentError("Capsule has no learning namespace")
    life = lifecycle_lookup(path.stem)
    if not life or life.get("retrievalState") not in ("ACTIVE", "CAUTION"):
        return data, False, "not_active_in_lifecycle"
    if life.get("classification") not in ("CURRENT", "FOUNDATIONAL"):
        return data, False, "not_stable_knowledge"
    # CAUTION permits a learning COMPREHENSION test but never factual
    # publication or verified knowledge. Any exam grade is AI-graded only.
    return data, True, ("accepted_scoped_historical" if life.get("retrievalState") == "ACTIVE"
                        else "provisional_caution_learning_practice")


def task_file(task_id):
    if not re.fullmatch("[0-9a-f]{64}", task_id):
        raise AssessmentError("Invalid assessment task id")
    return TASKS / (task_id + ".json")


def queue_one(path):
    data, eligible, reason = allowed_capsule(path)
    task_id = data["capsuleId"]
    task_path = task_file(task_id)
    if task_path.exists():
        return {"queued": False, "reason": "already_tracked", "taskId": task_id}
    if not eligible:
        return {"queued": False, "reason": reason, "taskId": task_id}
    task = {
        "schemaVersion": 1, "taskId": task_id,
        "capsulePath": str(path), "capsuleSha256": sha(path),
        "learnerScope": data["learnerScope"], "objectiveId": data["objectiveId"],
        "phase": "queued", "nextDueUtc": iso(), "createdUtc": iso(),
        "intervalLevel": 0, "attempts": 0, "successes": 0, "failures": 0,
        "question": "", "reference": "", "rubric": "", "answer": "",
        "feedback": "", "misconception": "", "correction": "",
        "assistedStatus": "", "assistedNextDueUtc": "", "assistedAnswer": "",
        "assistedLastScore": None, "assistedAttempts": 0, "assistedPasses": 0,
        "assistedHistory": [],
        "questionHistory": [], "history": [], "consecutiveErrors": 0,
        "lastError": "", "lastScore": None, "lastTestUtc": None,
        "trustLabel": "ai_graded_retention_not_external_fact_verification",
    }
    write_json(task_path, task)
    ledger("queued", task_id, {"scope": data["learnerScope"]})
    return {"queued": True, "reason": "new_accepted_capsule", "taskId": task_id}


def read_task(task_id):
    task = load_json(task_file(task_id), max_bytes=2_097_152)
    if task.get("schemaVersion") != 1 or task.get("taskId") != task_id:
        raise AssessmentError("Unsupported assessment record or mismatched task id")
    return task


def active_task(task):
    path = Path(task["capsulePath"])
    try:
        obj, eligible, _ = allowed_capsule(path)
        return (eligible and sha(path) == task["capsuleSha256"]
                and obj["objectiveId"] == task["objectiveId"]
                and obj["learnerScope"] == task["learnerScope"])
    except (AssessmentError, OSError, ValueError):
        return False


def due_task():
    if not TASKS.exists():
        return None
    ready = []
    for path in TASKS.glob("*.json"):
        if not re.fullmatch("[0-9a-f]{64}\\.json", path.name):
            continue
        try:
            item = read_task(path.stem)
            if item.get("phase") in ("hold", "retired") or not active_task(item):
                continue
            assisted = item.get("assistedStatus", "")
            if assisted in ("pending_answer", "pending_grade"):
                additional = dict(item)
                additional["phase"] = ("assisted_question_ready" if assisted == "pending_answer"
                                       else "assisted_answer_ready")
                additional["nextDueUtc"] = item.get("assistedNextDueUtc") or iso()
                if parse_date(additional["nextDueUtc"]) <= NOW():
                    ready.append(additional)
                continue
            if parse_date(item["nextDueUtc"]) <= NOW():
                ready.append(item)
        except (OSError, ValueError, AssessmentError):
            # Corrupted records are never converted into apparent passes.
            continue
    ready.sort(key=lambda x: (x["nextDueUtc"], x["createdUtc"], x["taskId"]))
    return ready[0] if ready else None


def normalize_question(value):
    return re.sub(r"\s+", " ", value).casefold().strip()


def parse_question(text, previous):
    # Accept common Markdown and semantic label variants from smaller models,
    # without relaxing the substantive three-part hidden-test requirement.
    aliases = {"CASE": "QUESTION", "SCENARIO": "QUESTION",
               "REFERENCE ANSWER": "REFERENCE", "EXPECTED ANSWER": "REFERENCE",
               "SCORING RUBRIC": "RUBRIC", "SCORING CRITERIA": "RUBRIC",
               "CRITERIA": "RUBRIC"}
    labels = r"QUESTION|CASE|SCENARIO|REFERENCE ANSWER|EXPECTED ANSWER|REFERENCE|SCORING RUBRIC|SCORING CRITERIA|CRITERIA|RUBRIC"
    decorated = r"(?im)^[ \t]*(?:#{1,4}[ \t]*)?(?:\*\*|__|\x60)?[ \t]*(" + labels + r")(?:\*\*|__|\x60)?[ \t]*[:\-][ \t]*(?:\*\*|__|\x60)?"
    text = re.sub(decorated, lambda m: aliases.get(m.group(1).upper(), m.group(1).upper()) + ": ", text)
    chunks = {}
    pattern = r"(?ims)^\s*(QUESTION|REFERENCE|RUBRIC)\s*:\s*(.*?)\s*(?=^\s*(?:QUESTION|REFERENCE|RUBRIC)\s*:|\Z)"
    for match in re.finditer(pattern, text):
        label = match.group(1).upper()
        if label in chunks:
            raise AssessmentError("Question generator repeated label " + label)
        chunks[label] = match.group(2).strip()
    if set(chunks) != {"QUESTION", "REFERENCE", "RUBRIC"}:
        raise AssessmentError("Generator did not return all three named fields")
    question, reference, rubric = (chunks[k] for k in ("QUESTION", "REFERENCE", "RUBRIC"))
    if not (45 <= len(question) <= 1300 and 75 <= len(reference) <= 3700
            and 35 <= len(rubric) <= 1600):
        raise AssessmentError("Generated assessment has invalid bounded field lengths")
    if normalize_question(question) in {normalize_question(x) for x in previous}:
        raise AssessmentError("Generated question duplicates a previous assessment")
    if question == reference or reference[:100] in question:
        raise AssessmentError("Reference answer leaked directly into the prompt")
    return question, reference, rubric


def parse_grade(text):
    # Tolerate compact one-line, clearly labeled grades from small models.
    # A grade still needs one explicit verdict, one score, substantive feedback,
    # and agreement between PASS/FAIL and the numerical threshold.
    text = re.sub(
        r"[ \t]+\|[ \t]+(?=(?:VERDICT|DECISION|RESULT|SCORE|GRADE|POINTS|FEEDBACK|REASONING|RATIONALE|EXPLANATION|COMMENTS?|MISCONCEPTION|GAP)[ \t]*[:=])",
        "\n", text, flags=re.IGNORECASE)
    start = r"[ \t]*(?:#{1,4}[ \t]*)?(?:[-*][ \t]*)?(?:\*\*|__|\x60)?"
    after = r"(?:\*\*|__|\x60)?[ \t]*[:=][ \t]*(?:\*\*|__|\x60)?[ \t]*"
    verdicts = re.findall(r"(?im)^" + start + "(?:VERDICT|DECISION|RESULT)" + after + r"(PASS|FAIL)(?:\*\*|__|\x60)?[ \t]*[.!]?[ \t]*$", text)
    scores = re.findall(r"(?im)^" + start + "(?:SCORE|GRADE|POINTS)" + after + r"(\d{1,3})(?:[ \t]*/[ \t]*100)?(?:\*\*|__|\x60)?[ \t]*$", text)
    feedback = re.findall(r"(?ims)^" + start + "(?:FEEDBACK|REASONING|RATIONALE|EXPLANATION|COMMENTS?)" + after + r"(.+?)(?=^" + start + "(?:MISCONCEPTION|GAP|VERDICT|DECISION|RESULT|SCORE|GRADE|POINTS)" + after + r"|\Z)", text)
    misconception = re.findall(r"(?im)^" + start + "(?:MISCONCEPTION|GAP)" + after + r"(.*?)[ \t]*$", text)
    if len(verdicts) != 1 or len(scores) != 1 or len(feedback) != 1:
        raise AssessmentError("Grade lacks a single explicit verdict, score and feedback")
    score = int(scores[0])
    if not 0 <= score <= 100 or not (30 <= len(feedback[0].strip()) <= 2000):
        raise AssessmentError("Grade outside bounded score/feedback requirements")
    verdict = verdicts[0].upper() == "PASS"
    if verdict != (score >= 80):
        raise AssessmentError("Inconsistent grade and score; fail closed")
    return verdict, score, feedback[0].strip(), (misconception[0].strip() if misconception else "")[:1000]


def record_event(task_id, event, content):
    task = read_task(task_id)
    if not active_task(task):
        raise AssessmentError("Source capsule changed or lost eligibility; cannot record score")
    phase = task["phase"]
    if not isinstance(content, str) or len(content) > 14_000:
        raise AssessmentError("Invalid or excessive model response")
    if event == "question" and phase in ("queued", "retest_queued", "passed"):
        question, reference, rubric = parse_question(content, task.get("questionHistory", []))
        task.update({"question": question, "reference": reference,
                     "rubric": rubric, "answer": "", "phase": "question_ready",
                     "correction": "", "lastError": "", "consecutiveErrors": 0,
                     "assistedStatus": "", "assistedAnswer": "",
                     "assistedNextDueUtc": ""})
        task["questionHistory"] = (task.get("questionHistory", []) + [question])[-100:]
    elif event == "answer" and phase == "question_ready":
        if not 60 <= len(content.strip()) <= 10_000:
            raise AssessmentError("Unusable answer length; no grade was recorded")
        task["answer"] = content.strip()
        task["phase"] = "answer_ready"
    elif event == "grade" and phase == "answer_ready":
        passed, score, feedback, misconception = parse_grade(content)
        task["lastScore"] = score
        task["lastTestUtc"] = iso()
        task["attempts"] += 1
        task["feedback"] = feedback
        task["misconception"] = misconception
        task["history"] = (task.get("history", []) + [{
            "timestampUtc": iso(), "question": task["question"],
            "answer": task["answer"], "score": score, "passed": passed,
            "feedback": feedback, "misconception": misconception,
            "gradeBasis": "separately_generated_reference_and_rubric",
            "testMode": "closed_book_no_retrieval",
        }])[-100:]
        if passed:
            task["successes"] += 1
            level = min(task["intervalLevel"], len(INTERVAL_DAYS)-1)
            delay = INTERVAL_DAYS[level]
            task["intervalLevel"] = min(level+1, len(INTERVAL_DAYS)-1)
            task["phase"] = "passed"
            task["nextDueUtc"] = iso(NOW()+dt.timedelta(days=delay))
        else:
            task["failures"] += 1
            task["intervalLevel"] = 0
            task["phase"] = "remediate"
            task["nextDueUtc"] = iso()
        # Schedule a second, separate mode against the SAME unseen question.
        # It never alters closed-book mastery, passes, failures, or spaced intervals.
        task["assistedStatus"] = "pending_answer"
        task["assistedAnswer"] = ""
        task["assistedLastScore"] = None
        task["assistedNextDueUtc"] = iso()
        task["lastError"] = ""
        task["consecutiveErrors"] = 0
    elif event == "assisted_answer" and phase in ("passed", "remediate") and task.get("assistedStatus") == "pending_answer":
        if not 60 <= len(content.strip()) <= 10_000:
            raise AssessmentError("Memory-assisted answer missing or oversized")
        task["assistedAnswer"] = content.strip()
        task["assistedStatus"] = "pending_grade"
    elif event == "assisted_grade" and phase in ("passed", "remediate") and task.get("assistedStatus") == "pending_grade":
        passed, score, feedback, misconception = parse_grade(content)
        task["assistedAttempts"] = int(task.get("assistedAttempts", 0)) + 1
        task["assistedPasses"] = int(task.get("assistedPasses", 0)) + int(passed)
        task["assistedLastScore"] = score
        task["assistedHistory"] = (task.get("assistedHistory", []) + [{
            "timestampUtc": iso(), "question": task["question"],
            "answer": task["assistedAnswer"], "score": score, "passed": passed,
            "feedback": feedback, "misconception": misconception,
            "gradeBasis": "same_hidden_reference_and_rubric",
            "testMode": "memory_assisted_application_not_fact_verification",
        }])[-100:]
        task["assistedStatus"] = "complete"
    elif event == "remediation" and phase == "remediate":
        if not (60 <= len(content.strip()) <= 7500):
            raise AssessmentError("Correction report missing or too long")
        task["correction"] = content.strip()
        task["phase"] = "retest_queued"
        task["nextDueUtc"] = iso(NOW()+dt.timedelta(minutes=20))
        task["lastError"] = ""
        task["consecutiveErrors"] = 0
    else:
        raise AssessmentError("Invalid event " + event + " for phase " + str(phase))
    task["updatedUtc"] = iso()
    write_json(task_file(task_id), task)
    ledger(event, task_id, {"phase": task["phase"],
                            "score": task.get("lastScore"),
                            "nextDueUtc": task["nextDueUtc"]})
    return {"event": event, "phase": task["phase"], "taskId": task_id,
            "lastScore": task.get("lastScore"), "nextDueUtc": task["nextDueUtc"]}


def defer(task_id, reason):
    task = read_task(task_id)
    reason = re.sub(r"(?i)(token|password|secret|api.?key)\s*[:=]\s*\S+", r"\1=[redacted]", str(reason))[:300]
    task["lastError"] = reason
    task["consecutiveErrors"] = min(100, int(task.get("consecutiveErrors", 0)) + 1)
    hours = 6 if task["consecutiveErrors"] >= 2 else 1
    if task.get("assistedStatus") in ("pending_answer", "pending_grade"):
        task["assistedNextDueUtc"] = iso(NOW()+dt.timedelta(hours=hours))
    else:
        task["nextDueUtc"] = iso(NOW()+dt.timedelta(hours=hours))
    task["updatedUtc"] = iso()
    write_json(task_file(task_id), task)
    ledger("deferred", task_id, {"reason": reason, "retryHours": hours})
    return {"deferred": True, "hours": hours, "taskId": task_id}


def stats():
    tasks = []
    if TASKS.is_dir():
        for file in TASKS.glob("*.json"):
            try:
                t = read_task(file.stem)
                if active_task(t):
                    tasks.append(t)
            except (AssessmentError, ValueError, OSError):
                continue
    attempted = [t for t in tasks if t["lastScore"] is not None]
    scores = [int(t["lastScore"]) for t in attempted]
    due = [t for t in tasks if parse_date(t["nextDueUtc"]) <= NOW() or
           (t.get("assistedStatus") in ("pending_answer", "pending_grade") and
            parse_date(t.get("assistedNextDueUtc") or iso()) <= NOW())]
    upcoming = sorted((t["nextDueUtc"] for t in tasks if parse_date(t["nextDueUtc"]) > NOW()))
    return {
        "schemaVersion": 1,
        "activeTasks": len(tasks),
        "dueNow": len(due),
        "attemptedTasks": len(attempted),
        "totalAttempts": sum(t.get("attempts", 0) for t in tasks),
        "passedAttempts": sum(t.get("successes", 0) for t in tasks),
        "failedAttempts": sum(t.get("failures", 0) for t in tasks),
        "lastScore": (max((t for t in attempted), key=lambda t:t["lastTestUtc"])["lastScore"] if attempted else None),
        "averageLastScore": round(sum(scores)/len(scores), 1) if scores else None,
        "nextDueUtc": upcoming[0] if upcoming else None,
        "remediationPending": sum(t.get("phase") == "remediate" for t in tasks),
        "assistedPending": sum(t.get("assistedStatus") in ("pending_answer", "pending_grade") for t in tasks),
        "assistedAttempts": sum(int(t.get("assistedAttempts", 0)) for t in tasks),
        "assistedPasses": sum(int(t.get("assistedPasses", 0)) for t in tasks),
        "assistedAverageScore": (round(sum(scores2) / len(scores2), 1) if (scores2 := [int(t["assistedLastScore"]) for t in tasks if t.get("assistedLastScore") is not None]) else None),
        "trustLabel": "ai_graded_retention_not_external_fact_verification",
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("queue", "seed", "due", "record", "defer", "stats"))
    parser.add_argument("--root", required=True)
    parser.add_argument("--capsule")
    parser.add_argument("--limit", type=int, default=4)
    parser.add_argument("--task-id")
    parser.add_argument("--event")
    parser.add_argument("--input-file")
    parser.add_argument("--reason")
    opt = parser.parse_args()
    verify_root(opt.root)
    if opt.action == "queue":
        if not opt.capsule:
            raise AssessmentError("queue requires --capsule")
        result = queue_one(Path(opt.capsule))
    elif opt.action == "seed":
        if not 1 <= opt.limit <= 12:
            raise AssessmentError("Seed limit must be 1..12")
        rows = []
        for item in sorted(BANK.glob("*.json"), key=lambda x:x.stat().st_mtime, reverse=True):
            if len(rows) >= opt.limit:
                break
            try:
                result = queue_one(item)
                if result["queued"]:
                    rows.append(result["taskId"])
            except (AssessmentError, ValueError, OSError):
                continue
        result = {"seeded": len(rows), "taskIds": rows}
    elif opt.action == "due":
        result = {"task": due_task()}
    elif opt.action == "record":
        if not opt.task_id or not opt.event or not opt.input_file:
            raise AssessmentError("record requires --task-id --event --input-file")
        input_path = Path(opt.input_file).resolve()
        if input_path.parent != (ASSESS / "transports").resolve() or input_path.stat().st_size > 18000:
            raise AssessmentError("Unsafe temporary model artifact path")
        content = input_path.read_text(encoding="utf-8")
        result = record_event(opt.task_id, opt.event, content)
    elif opt.action == "defer":
        if not opt.task_id:
            raise AssessmentError("defer requires task id")
        result = defer(opt.task_id, opt.reason or "unspecified_transient_transport")
    else:
        result = stats()
    print(json.dumps({"ok": True, **result}, ensure_ascii=False, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except (AssessmentError, OSError, ValueError, json.JSONDecodeError, KeyError) as exc:
        print(json.dumps({"ok": False, "error": type(exc).__name__,
                          "detail": str(exc)[:400]}, separators=(",", ":")))
        sys.exit(2)
