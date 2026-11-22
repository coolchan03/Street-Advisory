"""Street memory / dual-mode exam regressions. All fixtures remain on P:."""
from __future__ import annotations
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
sys.dont_write_bytecode = True
APP = Path(__file__).resolve().parents[1]
ROOT = APP.parent
assert str(ROOT).upper().startswith("P:\\")
DIAG = ROOT / "PortableDiagnostics"
DIAG.mkdir(exist_ok=True)

def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, APP / rel)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

mem = load("street_memory_upgrade", "tools/street_learning_memory.py")
asm = load("street_assessment_upgrade", "tools/street_learning_assessment.py")
ID = "a" * 64
SCOPE = "street--law-firm-pricing-profita--babe7d44b0ad5d1d"
OBJ = "law-firm-pricing-profitability"
QUESTION = "How should a multiyear law-firm quote manage a client's annual increase cap and changing staffing costs?"

def record():
    return {"capsuleId": ID, "status": "accepted", "objectiveId": OBJ,
            "learnerScope": SCOPE, "createdAt": "2026-11-17T00:00:00Z",
            "review": {"louisDecision": "ACCEPT"},
            "core": {"question": QUESTION,
                     "finding": "Use a pricing model for costs, staffing, rate caps and engagement scope changes.",
                     "uncertainty": "This historical reviewed finding is not current source truth.",
                     "evidence": [{"url": "https://example.org/"}]}}

def lifecycle(classification="CURRENT", state="ACTIVE"):
    return {"schemaVersion": 1, "objectiveId": OBJ, "learnerScope": SCOPE,
            "entries": [{"capsuleId": ID, "classification": classification,
                         "retrievalState": state}]}

class MemoryTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=DIAG, prefix="sa-memory-test-")
        self.root = Path(self.tmp.name)
        self.bank, self.life, self.index = mem.local_paths(self.root)
        self.bank.mkdir(parents=True)
    def tearDown(self):
        self.tmp.cleanup()
    def write(self, cls="CURRENT", state="ACTIVE", louis="ACCEPT"):
        obj = record()
        obj["review"]["louisDecision"] = louis
        (self.bank / (ID + ".json")).write_text(json.dumps(obj))
        self.life.write_text(json.dumps(lifecycle(cls, state)))
    def test_hot_index_and_exact_retrieval(self):
        self.write()
        before = (self.bank / (ID + ".json")).read_bytes()
        self.assertEqual(mem.refresh(self.root)["cardCount"], 1)
        self.assertTrue(mem.refresh(self.root)["reused"])
        result = mem.search(self.root, QUESTION, OBJ, SCOPE, 4, "planning")
        self.assertTrue(result["nearDuplicate"])
        self.assertEqual(len(result["cards"]), 1)
        self.assertFalse(result["sourceEvidence"])
        self.assertEqual((self.bank / (ID + ".json")).read_bytes(), before)
    def test_no_unrelated_fallback_and_namespace_isolation(self):
        self.write()
        self.assertFalse(mem.search(self.root, "Geothermal electricity turbines", OBJ, SCOPE, 3, "planning")["cards"])
        self.assertFalse(mem.search(self.root, QUESTION, OBJ, "other-scope", 3, "planning")["cards"])
    def test_hypothesis_and_rejected_never_application_authority(self):
        self.write("HYPOTHESIS")
        self.assertTrue(mem.search(self.root, QUESTION, OBJ, SCOPE, 3, "planning")["cards"])
        self.assertFalse(mem.search(self.root, QUESTION, OBJ, SCOPE, 3, "application")["cards"])
    def test_retired_and_unaccepted_are_excluded(self):
        self.write(state="RETIRED")
        self.assertEqual(mem.refresh(self.root)["cardCount"], 0)
    def test_wrong_root_refused(self):
        with self.assertRaises(mem.MemoryErrorSafe):
            mem.require_local_root(self.root)

class AssessmentTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=DIAG, prefix="sa-assessment-test-")
        self.orig = [getattr(asm, x) for x in ("ROOT","STATE","BANK","LIFECYCLE","ASSESS","TASKS","LOG")]
        asm.ROOT = Path(self.tmp.name)
        asm.STATE = asm.ROOT / "StreetAdvisoryData" / "learning"
        asm.BANK = asm.STATE / "knowledge" / "records"
        asm.LIFECYCLE = asm.STATE / "knowledge" / "lifecycle-index.json"
        asm.ASSESS = asm.STATE / "assessments"
        asm.TASKS = asm.ASSESS / "tasks"
        asm.LOG = asm.ASSESS / "events.jsonl"
        asm.BANK.mkdir(parents=True)
        asm.LIFECYCLE.write_text(json.dumps(lifecycle()))
        f = asm.BANK / (ID + ".json")
        f.write_text(json.dumps(record()))
        self.assertTrue(asm.queue_one(f)["queued"])
    def tearDown(self):
        for name, value in zip(("ROOT","STATE","BANK","LIFECYCLE","ASSESS","TASKS","LOG"), self.orig):
            setattr(asm, name, value)
        self.tmp.cleanup()
    def closed(self, score=92):
        q = ("A client proposes a cap on fee increases during a multiyear engagement. "
             "How should the firm assess the resulting economic and scope risks?")
        ref = ("Analyze capacity, escalation, scope changes, margins, and an express review mechanism. " * 2)
        rub = ("Reward measured reasoning, sensitivity testing and stated source limits. " * 2)
        asm.record_event(ID, "question", "QUESTION: "+q+"\nREFERENCE: "+ref+"\nRUBRIC: "+rub)
        asm.record_event(ID, "answer", "I would model scope and staffing sensitivity, "
                         "and make the assumptions explicit to the client. " * 3)
        verdict = "PASS" if score >= 80 else "FAIL"
        asm.record_event(ID, "grade", "VERDICT: "+verdict+"\nSCORE: "+str(score)+
                         "\nFEEDBACK: This response addresses the economic exposure. "
                         "It should also name uncertainties in cost estimates.\nMISCONCEPTION: none")
    def test_scores_are_separate_and_checkpointed(self):
        self.closed()
        self.assertEqual(asm.due_task()["phase"], "assisted_question_ready")
        asm.record_event(ID, "assisted_answer", "I would use relevant retrieved memory to "
                         "identify scope and escalation risk, but validate evidence separately. " * 2)
        self.assertEqual(asm.due_task()["phase"], "assisted_answer_ready")
        asm.record_event(ID, "assisted_grade", "VERDICT: PASS\nSCORE: 85\nFEEDBACK: "
                         "Reasoning is specific to the scenario. Further validation is still needed.\nMISCONCEPTION: none")
        t = asm.read_task(ID)
        self.assertEqual((t["lastScore"], t["assistedLastScore"]), (92,85))
        self.assertEqual((t["attempts"], t["assistedAttempts"]), (1,1))
        self.assertEqual(t["phase"], "passed")
        self.assertEqual(asm.stats()["assistedAttempts"], 1)
        self.assertIsNone(asm.due_task())
    def test_assisted_pass_cannot_erase_closed_book_failure(self):
        self.closed(50)
        asm.record_event(ID, "assisted_answer", "I would check risk against retrieved "
                         "source context and identify unsupported assumptions. " * 2)
        asm.record_event(ID, "assisted_grade", "VERDICT: PASS\nSCORE: 90\nFEEDBACK: "
                         "The response uses memory well. Facts remain unconfirmed.\nMISCONCEPTION: none")
        t = asm.read_task(ID)
        self.assertEqual(t["phase"], "remediate")
        self.assertEqual((t["failures"], t["lastScore"], t["assistedLastScore"]), (1,50,90))
    def test_no_forged_assisted_grade(self):
        self.closed()
        with self.assertRaises(asm.AssessmentError):
            asm.record_event(ID, "assisted_grade", "VERDICT: PASS\nSCORE: 90\nFEEDBACK: forgery")
        self.assertEqual(asm.read_task(ID)["assistedStatus"], "pending_answer")

class SmallModelFormatTests(unittest.TestCase):
    def test_alternative_grade_labels_keep_same_safety(self):
        grade = ("### Decision: PASS\nGrade: 85 / 100\n"
                 "Reasoning: The answer identifies staffing risk, scope limits, and uncertainty.\n"
                 "Gap: none")
        passed, score, feedback, gap = asm.parse_grade(grade)
        self.assertEqual((passed, score, gap), (True, 85, "none"))
        self.assertIn("staffing risk", feedback)
        with self.assertRaises(asm.AssessmentError):
            asm.parse_grade("Decision: PASS\nGrade: 45/100\n"
                            "Reasoning: The answer was weak and omitted multiple assumptions.")
    def test_markdown_question_aliases_are_normalized(self):
        text = ("**Case:** " + QUESTION + "\n"
                "**Expected answer:** Analyze staffing leverage, cost escalation, margin "
                "risk, and negotiated contract changes under several assumptions.\n"
                "**Criteria:** Reward a clear plan, caveats, source attribution, and "
                "correct economic reasoning.")
        question, reference, rubric = asm.parse_question(text, [])
        self.assertEqual(question, QUESTION)
        self.assertIn("staffing leverage", reference)
        self.assertIn("economic reasoning", rubric)


if __name__ == "__main__":
    unittest.main(verbosity=2)
