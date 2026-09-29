"""Street Advisory: one-time copy of this PC's Ollama app chat history onto the drive.

Read-only on the PC. The Ollama desktop app keeps its chats in a SQLite database
(normally %LOCALAPPDATA%\\Ollama\\db.sqlite). This tool:
  * finds Ollama's SQLite database files under %LOCALAPPDATA%\\Ollama and
    %APPDATA%\\Ollama (skipping logs, updates and browser caches);
  * copies each one with SQLite's own backup API, which gives a consistent copy
    even while the Ollama app is open;
  * writes a readable export next to it: one Markdown file per chat plus a full
    JSON dump of every table, so nothing depends on Ollama's internal format.

Output: <drive>\\HostArchive\\<COMPUTERNAME>\\OllamaChats\\<timestamp>\\
Standard library only; runs with the drive's bundled Runtime\\Python.
"""
import json, os, pathlib, re, sqlite3, sys, time

SKIP_DIRS = {"logs", "updates", "updates_v2", "ebwebview", "cache", "code cache", "gpucache",
             "blob_storage", "crashpad", "models", "lib", "node_modules"}
DB_EXT = (".sqlite", ".sqlite3", ".db")
MAX_DB_BYTES = 2 * 1024 * 1024 * 1024


def candidate_roots():
    roots = []
    for var in ("LOCALAPPDATA", "APPDATA"):
        base = os.environ.get(var, "")
        if not base:
            continue
        for name in ("Ollama", "ollama"):
            p = os.path.join(base, name)
            if os.path.isdir(p) and os.path.normcase(p) not in [os.path.normcase(r) for r in roots]:
                roots.append(p)
    return roots


def find_databases(root):
    found = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d.lower() not in SKIP_DIRS]
        for name in filenames:
            if name.lower().endswith(DB_EXT):
                path = os.path.join(dirpath, name)
                try:
                    if 0 < os.path.getsize(path) <= MAX_DB_BYTES:
                        with open(path, "rb") as f:
                            if f.read(16).startswith(b"SQLite format 3"):
                                found.append(path)
                except OSError:
                    pass
    return found


def safe_name(text, fallback):
    text = re.sub(r"[^A-Za-z0-9 _.-]+", "", str(text or "")).strip()[:60]
    return text or fallback


def columns(con, table):
    return [r[1] for r in con.execute('PRAGMA table_info("%s")' % table.replace('"', '""'))]


def dump_tables(con, out_path):
    data = {}
    tables = [r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")]
    for t in tables:
        cols = columns(con, t)
        rows = []
        for r in con.execute('SELECT * FROM "%s"' % t.replace('"', '""')):
            row = {}
            for c, v in zip(cols, r):
                if isinstance(v, bytes):
                    v = "<%d bytes of binary data>" % len(v)
                row[c] = v
            rows.append(row)
        data[t] = rows
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False, default=str)
    return data


def pick(cols, *names):
    low = {c.lower(): c for c in cols}
    for n in names:
        if n in low:
            return low[n]
    return None


def export_chats(data, out_dir):
    """Render chats as Markdown when the database has a recognisable messages table."""
    msg_table = next((t for t in data if t.lower() in ("messages", "message", "chat_messages")), None)
    if not msg_table or not data[msg_table]:
        return 0
    cols = list(data[msg_table][0].keys())
    chat_col = pick(cols, "chat_id", "chatid", "conversation_id", "session_id")
    role_col = pick(cols, "role", "author", "sender")
    text_col = pick(cols, "content", "text", "message", "body")
    time_col = pick(cols, "created_at", "createdat", "timestamp", "time", "id")
    model_col = pick(cols, "model_name", "model")
    if not (chat_col and role_col and text_col):
        return 0
    titles = {}
    chat_table = next((t for t in data if t.lower() in ("chats", "chat", "conversations")), None)
    if chat_table and data[chat_table]:
        ccols = list(data[chat_table][0].keys())
        id_col = pick(ccols, "id", "chat_id")
        title_col = pick(ccols, "title", "name", "summary")
        if id_col:
            for row in data[chat_table]:
                titles[str(row.get(id_col))] = row.get(title_col) if title_col else None
    groups = {}
    for row in data[msg_table]:
        groups.setdefault(str(row.get(chat_col)), []).append(row)
    count = 0
    for n, (chat_id, rows) in enumerate(sorted(groups.items()), 1):
        if time_col:
            rows.sort(key=lambda r: str(r.get(time_col)))
        title = titles.get(chat_id) or "Chat %s" % chat_id
        name = "%03d - %s.md" % (n, safe_name(title, "chat-%s" % chat_id))
        lines = ["# " + str(title), "", "Chat id: %s" % chat_id, ""]
        for r in rows:
            who = str(r.get(role_col) or "unknown")
            meta = []
            if model_col and r.get(model_col):
                meta.append(str(r.get(model_col)))
            if time_col and time_col.lower() != "id" and r.get(time_col):
                meta.append(str(r.get(time_col)))
            lines.append("## %s%s" % (who, (" (" + ", ".join(meta) + ")") if meta else ""))
            lines.append("")
            lines.append(str(r.get(text_col) or ""))
            lines.append("")
        with open(os.path.join(out_dir, name), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
        count += 1
    return count


def main():
    drive_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if not os.path.isfile(os.path.join(drive_root, "portable-runtime.json")):
        print("ERROR: run this from the Street Advisory drive root.")
        return 2
    computer = os.environ.get("COMPUTERNAME", "this-pc")
    stamp = time.strftime("%Y%m%d-%H%M%S")
    dest_root = os.path.join(drive_root, "HostArchive", computer, "OllamaChats", stamp)
    roots = candidate_roots()
    if not roots:
        print("No Ollama app folder was found on this PC (%LOCALAPPDATA%\\Ollama or %APPDATA%\\Ollama).")
        print("Nothing was copied.")
        return 1
    dbs = []
    for r in roots:
        dbs += find_databases(r)
    if not dbs:
        print("Ollama app folders were found, but they contain no chat database:")
        for r in roots:
            print("  " + r)
        print("Nothing was copied. (Chats typed in a terminal with 'ollama run' are not saved by Ollama.)")
        return 1
    os.makedirs(dest_root, exist_ok=True)
    total_chats = 0
    report = ["Ollama chat copy from %s at %s" % (computer, stamp), ""]
    for i, src in enumerate(dbs, 1):
        sub = os.path.join(dest_root, "%02d-%s" % (i, safe_name(os.path.basename(src), "db")))
        os.makedirs(sub, exist_ok=True)
        dst_db = os.path.join(sub, os.path.basename(src))
        try:
            s = sqlite3.connect(pathlib.Path(os.path.abspath(src)).as_uri() + "?mode=ro", uri=True, timeout=30)
            d = sqlite3.connect(dst_db)
            s.backup(d)
            d.close()
            s.close()
            con = sqlite3.connect(dst_db)
            if con.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
                raise ValueError("copied database failed its integrity check")
            data = dump_tables(con, os.path.join(sub, "all-tables.json"))
            con.close()
            chats_dir = os.path.join(sub, "chats")
            os.makedirs(chats_dir, exist_ok=True)
            n = export_chats(data, chats_dir)
            total_chats += n
            rows = sum(len(v) for v in data.values())
            report.append("COPIED  %s  (tables=%d rows=%d chats=%d)" % (src, len(data), rows, n))
        except Exception as e:
            report.append("FAILED  %s  (%s)" % (src, e))
    with open(os.path.join(dest_root, "COPY-REPORT.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(report) + "\n")
    print("\n".join(report))
    print("")
    print("Readable chats: %d  ->  %s" % (total_chats, dest_root))
    return 0 if not any(l.startswith("FAILED") for l in report) else 1


if __name__ == "__main__":
    sys.exit(main())
