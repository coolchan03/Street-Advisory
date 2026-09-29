# Street Advisory compiled full-integrity verifier.
# Keeps the original PowerShell verifier available as a compatibility fallback.
function Test-StreetPortableIntegrityInventoryCompiled {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$InventoryPath,
        [switch]$ShowProgress,
        [switch]$StructureOnly
    )
    if(-not('StreetPortableCompiledIntegrityVerifier' -as [type])){
        Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;

public sealed class StreetPortableCompiledIntegrityResult {
    public bool Success { get; set; }
    public int FileCount { get; set; }
    public long CheckedBytes { get; set; }
    public string[] Errors { get; set; }
}
internal sealed class StreetPortableCompiledIntegrityRecord {
    public string Path;
    public long Length;
    public string Sha;
}
public static class StreetPortableCompiledIntegrityVerifier {
    static readonly Regex RecordRx = new Regex(
        @"\{\s*""relativePath""\s*:\s*""([^""]*)""\s*,\s*""length""\s*:\s*([0-9]+)\s*,\s*""sha256""\s*:\s*""([0-9a-fA-F]{64})""\s*\}",
        RegexOptions.Compiled | RegexOptions.CultureInvariant);
    static readonly Regex AtomicRx = new Regex(
        @"(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$",
        RegexOptions.Compiled | RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);

    static bool Excluded(string relative) {
        string rel = relative.Replace('\\','/');
        if (AtomicRx.IsMatch(rel)) return true;
        string lower = rel.ToLowerInvariant();
        if (lower == "sync-baseline.json" ||
            lower == "portable-integrity.sha256" ||
            lower == "portable-integrity.json" ||
            lower == "export-complete.txt") return true;
        int slash = lower.IndexOf('/');
        string top = slash < 0 ? lower : lower.Substring(0, slash);
        return top == "streetadvisorydata" ||
               top == "openclawstate" ||
               top == "portablediagnostics" ||
               top == "syncconflicts" ||
               top == "sync-reports" ||
               top == "hostarchive" ||
               top == ".portable-runtime";
    }
    static string ResolveContained(string root, string prefix, string relative) {
        if (String.IsNullOrWhiteSpace(relative)) throw new InvalidDataException("Empty portable relative path.");
        if (Path.IsPathRooted(relative)) throw new InvalidDataException("Rooted portable relative path: " + relative);
        string rel = relative.Replace('\\','/');
        if (rel.IndexOf(':') >= 0) throw new InvalidDataException("Portable relative path contains a colon: " + relative);
        string[] segments = rel.Split('/');
        foreach (string segment in segments) {
            if (String.IsNullOrEmpty(segment) || segment == "." || segment == "..")
                throw new InvalidDataException("Portable relative path escapes or aliases the root: " + relative);
        }
        string full = Path.GetFullPath(Path.Combine(root, rel.Replace('/', Path.DirectorySeparatorChar)));
        if (!full.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("Portable relative path escapes root: " + relative);
        return full;
    }

    static string Sha256(string path, long expectedLength, string relative) {
        using (SHA256 sha = SHA256.Create())
        using (FileStream stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read,
                                                   1024 * 1024, FileOptions.SequentialScan)) {
            if (stream.Length != expectedLength)
                throw new InvalidDataException("Length mismatch: " + relative);
            byte[] hash = sha.ComputeHash(stream);
            StringBuilder sb = new StringBuilder(64);
            foreach (byte b in hash) sb.Append(b.ToString("x2"));
            return sb.ToString();
        }
    }
    static void EnsureNoReparse(string root, string fullPath, HashSet<string> safeDirs) {
        FileAttributes fileAttrs = File.GetAttributes(fullPath);
        if ((fileAttrs & FileAttributes.ReparsePoint) != 0)
            throw new IOException("Portable payload file is a reparse point: " + fullPath);
        string directory = Path.GetDirectoryName(fullPath);
        lock (safeDirs) {
            List<string> pending = new List<string>();
            while (!String.Equals(directory, root, StringComparison.OrdinalIgnoreCase)) {
                if (String.IsNullOrEmpty(directory))
                    throw new IOException("Portable payload parent escaped root: " + fullPath);
                if (safeDirs.Contains(directory)) break;
                pending.Add(directory);
                DirectoryInfo parent = Directory.GetParent(directory);
                directory = parent == null ? null : parent.FullName;
            }
            for (int i = pending.Count - 1; i >= 0; i--) {
                FileAttributes attrs = File.GetAttributes(pending[i]);
                if ((attrs & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("Portable payload parent is a reparse point: " + pending[i]);
                safeDirs.Add(pending[i]);
            }
        }
    }

    static void AddError(List<string> errors, string message) {
        lock (errors) {
            if (errors.Count < 100) errors.Add(message);
        }
    }
    static long VerifyOne(StreetPortableCompiledIntegrityRecord record, string rootFull, string prefix,
                          HashSet<string> safeDirs, List<string> errors) {
        try {
            string full = ResolveContained(rootFull, prefix, record.Path);
            if (!File.Exists(full)) {
                AddError(errors, "Missing portable payload file: " + record.Path);
                return 0;
            }
            EnsureNoReparse(rootFull, full, safeDirs);
            string actual = Sha256(full, record.Length, record.Path);
            if (!String.Equals(actual, record.Sha, StringComparison.Ordinal))
                AddError(errors, "SHA256 mismatch: " + record.Path);
            return record.Length;
        } catch (Exception ex) {
            AddError(errors, "Portable payload verification failed: " + record.Path + " | " + ex.Message);
            return 0;
        }
    }
    static void WriteProgress(int checkedCount, int totalCount, long checkedBytes, long totalBytes, Stopwatch clock) {
        double pct = totalBytes > 0 ? Math.Min(100.0, 100.0 * checkedBytes / totalBytes) :
                     (totalCount > 0 ? 100.0 * checkedCount / totalCount : 100.0);
        Console.WriteLine("Portable verification (compiled): " + checkedCount + "/" + totalCount +
            " files | " + (checkedBytes / 1073741824.0).ToString("0.00") + "/" +
            (totalBytes / 1073741824.0).ToString("0.00") + " GB | " +
            pct.ToString("0.0") + "% | elapsed " + clock.Elapsed.ToString(@"hh\:mm\:ss"));
    }
    public static StreetPortableCompiledIntegrityResult VerifyStructure(string root, string inventoryPath) {
        List<string> errors = new List<string>();
        string rootFull = Path.GetFullPath(root).TrimEnd('\\','/');
        string prefix = rootFull + Path.DirectorySeparatorChar;
        FileInfo inventoryInfo = new FileInfo(inventoryPath);
        if (!inventoryInfo.Exists) throw new FileNotFoundException("Portable integrity inventory is missing.", inventoryPath);
        if (inventoryInfo.Length > 67108864)
            throw new InvalidDataException("Portable integrity inventory exceeds 64 MiB.");
        string json = File.ReadAllText(inventoryPath, Encoding.UTF8);
        Match schemaMatch = Regex.Match(json, @"""schemaVersion""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        Match algorithmMatch = Regex.Match(json, @"""algorithm""\s*:\s*""([^""]+)""", RegexOptions.CultureInvariant);
        Match countMatch = Regex.Match(json, @"""fileCount""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        if (!schemaMatch.Success || !algorithmMatch.Success || !countMatch.Success)
            throw new InvalidDataException("Portable integrity inventory header is incomplete.");
        int schema = Int32.Parse(schemaMatch.Groups[1].Value);
        if (schema != 1 && schema != 2) AddError(errors, "Unsupported portable integrity schema: " + schema);
        if (!String.Equals(algorithmMatch.Groups[1].Value, "SHA256", StringComparison.Ordinal))
            AddError(errors, "Portable integrity algorithm must be SHA256.");
        int declaredCount = Int32.Parse(countMatch.Groups[1].Value);
        HashSet<string> expected = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        int parsedCount = 0;
        foreach (Match match in RecordRx.Matches(json)) {
            parsedCount++;
            string relative = match.Groups[1].Value;
            if (!expected.Add(relative)) AddError(errors, "Duplicate/case-colliding portable inventory record: " + relative);
            if (Excluded(relative)) AddError(errors, "Portable inventory contains excluded mutable/control path: " + relative);
            try { ResolveContained(rootFull, prefix, relative); }
            catch (Exception ex) { AddError(errors, ex.Message); }
        }
        if (parsedCount != declaredCount)
            AddError(errors, "Portable inventory fileCount mismatch: declared " + declaredCount + " parsed " + parsedCount);
        FileAttributes rootAttrs = File.GetAttributes(rootFull);
        if ((rootAttrs & FileAttributes.ReparsePoint) != 0)
            AddError(errors, "Portable root is a reparse point: " + rootFull);
        HashSet<string> actual = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        try {
            Stack<DirectoryInfo> pending = new Stack<DirectoryInfo>();
            pending.Push(new DirectoryInfo(rootFull));
            while (pending.Count > 0) {
                DirectoryInfo directory = pending.Pop();
                foreach (FileSystemInfo item in directory.GetFileSystemInfos()) {
                    string relative = item.FullName.Substring(rootFull.Length).TrimStart('\\','/').Replace('\\','/');
                    if (Excluded(relative)) continue;
                    if ((item.Attributes & FileAttributes.ReparsePoint) != 0) {
                        AddError(errors, "Immutable payload contains a reparse point: " + relative);
                        continue;
                    }
                    DirectoryInfo child = item as DirectoryInfo;
                    if (child != null) {
                        pending.Push(child);
                    } else {
                        actual.Add(relative);
                        if (!expected.Contains(relative)) AddError(errors, "Uninventoried immutable payload: " + relative);
                    }
                }
            }
        } catch (Exception ex) {
            AddError(errors, "Portable inventory completeness check failed: " + ex.Message);
        }
        foreach (string relative in expected) {
            if (!actual.Contains(relative)) AddError(errors, "Missing portable payload file: " + relative);
        }
        return new StreetPortableCompiledIntegrityResult {
            Success = errors.Count == 0,
            FileCount = declaredCount,
            CheckedBytes = 0,
            Errors = errors.ToArray()
        };
    }

    public static StreetPortableCompiledIntegrityResult Verify(string root, string inventoryPath, bool showProgress) {
        List<string> errors = new List<string>();
        string rootFull = Path.GetFullPath(root).TrimEnd('\\','/');
        string prefix = rootFull + Path.DirectorySeparatorChar;
        FileInfo inventoryInfo = new FileInfo(inventoryPath);
        if (!inventoryInfo.Exists) throw new FileNotFoundException("Portable integrity inventory is missing.", inventoryPath);
        if (inventoryInfo.Length > 67108864)
            throw new InvalidDataException("Portable integrity inventory exceeds 64 MiB.");
        string json = File.ReadAllText(inventoryPath, Encoding.UTF8);
        Match schemaMatch = Regex.Match(json, @"""schemaVersion""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        Match algorithmMatch = Regex.Match(json, @"""algorithm""\s*:\s*""([^""]+)""", RegexOptions.CultureInvariant);
        Match countMatch = Regex.Match(json, @"""fileCount""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        if (!schemaMatch.Success || !algorithmMatch.Success || !countMatch.Success)
            throw new InvalidDataException("Portable integrity inventory header is incomplete.");
        int schema = Int32.Parse(schemaMatch.Groups[1].Value);
        if (schema != 1 && schema != 2) throw new InvalidDataException("Unsupported portable integrity schema: " + schema);
        if (!String.Equals(algorithmMatch.Groups[1].Value, "SHA256", StringComparison.Ordinal))
            throw new InvalidDataException("Portable integrity algorithm must be SHA256.");
        int declaredCount = Int32.Parse(countMatch.Groups[1].Value);
        List<StreetPortableCompiledIntegrityRecord> records = new List<StreetPortableCompiledIntegrityRecord>(declaredCount);
        HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long totalBytes = 0;
        foreach (Match match in RecordRx.Matches(json)) {
            string relative = match.Groups[1].Value;
            long length = Int64.Parse(match.Groups[2].Value);
            string sha = match.Groups[3].Value.ToLowerInvariant();
            if (!seen.Add(relative)) AddError(errors, "Duplicate/case-colliding portable inventory record: " + relative);
            if (Excluded(relative)) AddError(errors, "Portable inventory contains excluded mutable/control path: " + relative);
            try { ResolveContained(rootFull, prefix, relative); }
            catch (Exception ex) { AddError(errors, ex.Message); }
            records.Add(new StreetPortableCompiledIntegrityRecord { Path = relative, Length = length, Sha = sha });
            totalBytes += length;
        }
        if (records.Count != declaredCount)
            AddError(errors, "Portable inventory fileCount mismatch: declared " + declaredCount + " parsed " + records.Count);
        if (errors.Count > 0)
            return new StreetPortableCompiledIntegrityResult {
                Success = false, FileCount = records.Count, CheckedBytes = 0, Errors = errors.ToArray()
            };

        HashSet<string> safeDirs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        FileAttributes rootAttrs = File.GetAttributes(rootFull);
        if ((rootAttrs & FileAttributes.ReparsePoint) != 0)
            throw new IOException("Portable root is a reparse point: " + rootFull);
        safeDirs.Add(rootFull);
        long checkedBytes = 0;
        int checkedCount = 0;
        Stopwatch clock = Stopwatch.StartNew();
        DateTime lastProgress = DateTime.UtcNow;
        List<StreetPortableCompiledIntegrityRecord> largeRecords = new List<StreetPortableCompiledIntegrityRecord>();
        List<StreetPortableCompiledIntegrityRecord> smallRecords = new List<StreetPortableCompiledIntegrityRecord>();
        foreach (StreetPortableCompiledIntegrityRecord record in records) {
            if (record.Length <= 1048576) smallRecords.Add(record);
            else largeRecords.Add(record);
        }

        foreach (StreetPortableCompiledIntegrityRecord record in largeRecords) {
            checkedBytes += VerifyOne(record, rootFull, prefix, safeDirs, errors);
            checkedCount++;
            if (showProgress &&
                (checkedCount == largeRecords.Count || checkedCount % 100 == 0 ||
                 (DateTime.UtcNow - lastProgress).TotalSeconds >= 15)) {
                WriteProgress(checkedCount, records.Count, checkedBytes, totalBytes, clock);
                lastProgress = DateTime.UtcNow;
            }
        }

        object progressGate = new object();
        int lastReportedCount = checkedCount;
        Parallel.ForEach(
            smallRecords,
            new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, Math.Min(4, Environment.ProcessorCount)) },
            record => {
                long verifiedBytes = VerifyOne(record, rootFull, prefix, safeDirs, errors);
                if (verifiedBytes > 0) Interlocked.Add(ref checkedBytes, verifiedBytes);
                int done = Interlocked.Increment(ref checkedCount);
                if (showProgress && (done == records.Count || done % 1000 == 0)) {
                    lock (progressGate) {
                        if (done > lastReportedCount) {
                            WriteProgress(done, records.Count, Interlocked.Read(ref checkedBytes), totalBytes, clock);
                            lastReportedCount = done;
                        }
                    }
                }
            });

        if (showProgress) Console.WriteLine("Portable verification (compiled): checking inventory completeness...");
        try {
            Stack<DirectoryInfo> pending = new Stack<DirectoryInfo>();
            pending.Push(new DirectoryInfo(rootFull));
            while (pending.Count > 0) {
                DirectoryInfo directory = pending.Pop();
                foreach (FileSystemInfo item in directory.GetFileSystemInfos()) {
                    string relative = item.FullName.Substring(rootFull.Length).TrimStart('\\','/').Replace('\\','/');
                    if (Excluded(relative)) continue;
                    if ((item.Attributes & FileAttributes.ReparsePoint) != 0) {
                        AddError(errors, "Immutable payload contains a reparse point: " + relative);
                        continue;
                    }
                    DirectoryInfo child = item as DirectoryInfo;
                    if (child != null) pending.Push(child);
                    else if (!seen.Contains(relative)) AddError(errors, "Uninventoried immutable payload: " + relative);
                }
            }
        } catch (Exception ex) {
            AddError(errors, "Portable inventory completeness check failed: " + ex.Message);
        }
        return new StreetPortableCompiledIntegrityResult {
            Success = errors.Count == 0,
            FileCount = records.Count,
            CheckedBytes = checkedBytes,
            Errors = errors.ToArray()
        };
    }
}
'@
    }

    $rootFull=[IO.Path]::GetFullPath($Root)
    $inventoryFull=[IO.Path]::GetFullPath($InventoryPath)
    try {
        if($StructureOnly){
            $result=[StreetPortableCompiledIntegrityVerifier]::VerifyStructure($rootFull,$inventoryFull)
        }else{
            $result=[StreetPortableCompiledIntegrityVerifier]::Verify($rootFull,$inventoryFull,[bool]$ShowProgress)
        }
    } catch {
        throw ('COMPILED_PORTABLE_INTEGRITY_VERIFIER_FAILED: '+$_.Exception.Message)
    }
    return [pscustomobject][ordered]@{
        Success=[bool]$result.Success
        FileCount=[int]$result.FileCount
        CheckedBytes=[int64]$result.CheckedBytes
        Errors=@($result.Errors | ForEach-Object {[string]$_})
    }
}
