# Compiled durable-state inventory used by the upgrade rehearsal.
# Preserves the existing durable/excluded path semantics while removing PowerShell per-file overhead.
function Get-StreetUpgradeDurableInventoryCompiled {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope
    )
    if(-not('StreetUpgradeDurableInventoryV1' -as [type])){
        Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using System.Collections.Generic;
using System.Threading.Tasks;

public sealed class StreetUpgradeDurableEntryV1 {
    public string path { get; set; }
    public string sha256 { get; set; }
    public long length { get; set; }
    internal string fullPath;
}
public sealed class StreetUpgradeDurableResultV1 {
    public int count { get; set; }
    public string aggregateSha256 { get; set; }
    public StreetUpgradeDurableEntryV1[] entries { get; set; }
}
public static class StreetUpgradeDurableInventoryV1 {
    static readonly Regex EphemeralLeaf = new Regex(@"\.(pid|lock|sock)$", RegexOptions.IgnoreCase | RegexOptions.Compiled);
    static bool Skip(string relative, string scope) {
        string rel=(relative ?? "").Replace('\\','/').Trim('/');
        string[] segments=rel.Split('/');
        for(int i=0;i<segments.Length;i++) {
            string name=segments[i].ToLowerInvariant();
            if(scope=="street" && (name=="dashboard" || name=="runtime" || name=="tmp" || name=="temp")) return true;
            if(scope=="openclaw" && (name=="logs" || name=="log" || name=="tmp" || name=="temp" || name=="cache" || name=="caches" || name=="runtime" || name=="sessions" || name=="node_modules")) return true;
        }
        if(scope=="openclaw" && segments.Length>0) {
            string top=segments[0].ToLowerInvariant();
            if(top=="npm" || top=="plugin-skills") return true;
        }
        string leaf=segments.Length>0 ? segments[segments.Length-1] : "";
        if(scope=="street") {
            string low=leaf.ToLowerInvariant();
            if(low=="unattended.lock.json" || low=="stop-unattended.txt") return true;
        }
        return EphemeralLeaf.IsMatch(leaf);
    }
    static string Hex(byte[] hash) {
        StringBuilder sb=new StringBuilder(64);
        foreach(byte b in hash) sb.Append(b.ToString("x2"));
        return sb.ToString();
    }
    static string HashFile(string path) {
        using(SHA256 sha=SHA256.Create())
        using(FileStream fs=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite,1024*1024,FileOptions.SequentialScan))
            return Hex(sha.ComputeHash(fs));
    }
    static string HashText(string text) {
        using(SHA256 sha=SHA256.Create()) return Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(text ?? "")));
    }
    public static StreetUpgradeDurableResultV1 Build(string root, string scope) {
        string full=Path.GetFullPath(root).TrimEnd('\\','/');
        if(!Directory.Exists(full)) throw new DirectoryNotFoundException("Required state root does not exist: "+full);
        if((File.GetAttributes(full) & FileAttributes.ReparsePoint)!=0)
            throw new IOException("Certification refuses a reparse-point state root: "+full);
        List<StreetUpgradeDurableEntryV1> rows=new List<StreetUpgradeDurableEntryV1>();
        Stack<string> pending=new Stack<string>();
        pending.Push(full);
        while(pending.Count>0) {
            string current=pending.Pop();
            foreach(string itemPath in Directory.EnumerateFileSystemEntries(current)) {
                string relative=itemPath.Substring(full.Length).TrimStart('\\','/').Replace('\\','/');
                if(Skip(relative,scope)) continue;
                FileAttributes attrs=File.GetAttributes(itemPath);
                if((attrs & FileAttributes.ReparsePoint)!=0)
                    throw new IOException("Certification refuses durable state containing a reparse point: "+itemPath);
                if((attrs & FileAttributes.Directory)!=0) {
                    pending.Push(itemPath);
                } else {
                    FileInfo fi=new FileInfo(itemPath);
                    rows.Add(new StreetUpgradeDurableEntryV1{
                        path=relative,
                        length=fi.Length,
                        fullPath=itemPath
                    });
                }
            }
        }
        rows.Sort((a,b)=>StringComparer.Ordinal.Compare(a.path,b.path));
        List<StreetUpgradeDurableEntryV1> large=new List<StreetUpgradeDurableEntryV1>();
        List<StreetUpgradeDurableEntryV1> small=new List<StreetUpgradeDurableEntryV1>();
        foreach(var row in rows) {
            if(row.length<=1048576) small.Add(row);
            else large.Add(row);
        }
        foreach(var row in large) row.sha256=HashFile(row.fullPath);
        Parallel.ForEach(
            small,
            new ParallelOptions{MaxDegreeOfParallelism=Math.Max(1,Math.Min(4,Environment.ProcessorCount))},
            row=>{ row.sha256=HashFile(row.fullPath); }
        );
        StringBuilder aggregate=new StringBuilder();
        for(int i=0;i<rows.Count;i++) {
            if(i>0) aggregate.Append('\n');
            aggregate.Append(rows[i].path)
                     .Append('=')
                     .Append(rows[i].sha256)
                     .Append('=')
                     .Append(rows[i].length);
        }
        return new StreetUpgradeDurableResultV1{
            count=rows.Count,
            aggregateSha256=HashText(aggregate.ToString()),
            entries=rows.ToArray()
        };
    }
}
'@
    }
    $full=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    try{
        $compiled=[StreetUpgradeDurableInventoryV1]::Build($full,$Scope)
    }catch{
        throw ('UPGRADE_DURABLE_INVENTORY_FAILED: '+$_.Exception.Message)
    }
    return [pscustomobject]@{
        root=$full
        scope=$Scope
        count=[int]$compiled.count
        aggregateSha256=[string]$compiled.aggregateSha256
        entries=@($compiled.entries)
    }
}
