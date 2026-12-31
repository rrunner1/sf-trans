using CUE4Parse.FileProvider;
using CUE4Parse.UE4.Readers;
using CUE4Parse.UE4.Localization;
using CUE4Parse.UE4.Versions;
using System.Text;

const string Workspace = @"C:\Users\erik\Documents\Strata\Workspace";
const string OutDir = Workspace + @"\sfloc\out";
const string PakDir = Workspace + @"\sfloc\out\paktest";
// Chosen in-pak path (UE convention for a compiled localization resource).
const string LocresPath = "Split/Content/Localization/Game/Polish/Game_Projection_pl-PL.locres";

var mode = args.Length > 0 ? args[0] : "build";

if (mode == "readerprobe")
{
    ReaderProbe.Run();
    return;
}

if (mode == "zenprobe")
{
    const string GamePaks = @"C:\Games\Split Fiction\Split\Content\Paks";
    ZenProbe.Run(Path.Combine(GamePaks, "global.utoc"), 20);
    ZenProbe.RunRaw(Path.Combine(GamePaks, "global.utoc"), 10);
    return;
}

if (mode == "multipath")
{
    const string GamePaks = @"C:\Games\Split Fiction\Split\Content\Paks";
    // Candidate paths, relative to the pak mount point. The game stores the language as "pl"
    // in Settings.Split, so the short-code file name is as likely as the pl-PL form.
    string[] candidates =
    {
        "Content/Localization/Game/Polish/Game_pl.locres",
        "Content/Localization/Game/Polish/Game_pl-PL.locres",
        "Content/Localization/Game/Polish/Game_Projection_pl-PL.locres",
        "Content/Localization/Game/pl/Game_pl.locres",
        "Content/Localization/Game/Polish/Game_Projection_pl.locres",
    };
    var data2 = File.ReadAllBytes(OutDir + @"\Game_Projection_pl-PL.locres");
    var entries = candidates.Select(p => new PakWriter.Entry(p, data2)).ToList();
    byte[] pak2 = PakWriter.Build(entries, "Split");
    File.WriteAllBytes(PakDir + @"\pakchunk100-Windows.pak", pak2);
    Console.WriteLine($"multi-path pak: {pak2.Length} bytes, {entries.Count} entries, mount 'Split'");
    foreach (var e in entries) Console.WriteLine("  " + e.Path);
    return;
}

if (mode == "oodleprobe")
{
    const string GamePaks = @"C:\Games\Split Fiction\Split\Content\Paks";
    OodleProbe.Run(Path.Combine(GamePaks, "global.utoc"), 15);
    return;
}

// 1) rows: namespace + key from the English table, Dutch text from the translation table
List<(string Ns, string Key, string En, string Nl)> rows = new();
var enLines = File.ReadAllLines(Workspace + @"\sf_seq_en.tsv", new UTF8Encoding(false));
var nlLines = File.ReadAllLines(Workspace + @"\sf_seq_nl.tsv", new UTF8Encoding(false));
if (enLines.Length != nlLines.Length)
{
    Console.WriteLine($"row count mismatch: en={enLines.Length} nl={nlLines.Length}");
    return;
}
for (int i = 0; i < enLines.Length; i++)
{
    var a = enLines[i].Split('\t');
    var b = nlLines[i].Split('\t');
    if (a.Length != 3 || b.Length != 3 || a[0] != b[0] || a[1] != b[1])
    {
        Console.WriteLine($"mismatch at row {i + 1}");
        return;
    }
    rows.Add((a[0], a[1], a[2], b[2]));
}

byte locresVersion = 3;                       // Optimized_CityHash64_UTF16 (UE5 default)
bool cityHash = args.Length > 1 && args[1] == "crc32" ? false : true;
var data = rows.Select(r => new LocresWriter.Row(r.Ns, r.Key, r.Nl, r.En)).ToList();
byte[] locres = LocresWriter.Build(data, locresVersion, cityHash);

Directory.CreateDirectory(OutDir);
Directory.CreateDirectory(PakDir);
File.WriteAllBytes(OutDir + @"\Game_Projection_pl-PL.locres", locres);
Console.WriteLine($"locres: {locres.Length} bytes, version {locresVersion}, hash={(cityHash ? "CityHash64 low32" : "CRC32")}, entries={rows.Count}, namespaces={data.Select(d => d.Namespace).Distinct().Count()}");

// 2) the override pak containing it
byte[] pak = PakWriter.Build(new[] { new PakWriter.Entry(LocresPath, locres) });
File.WriteAllBytes(PakDir + @"\pakchunk100-Windows.pak", pak);
Console.WriteLine($"pak: {pak.Length} bytes at {Path.Combine(PakDir, "pakchunk100-Windows.pak")}");

// 3) verify: parse the written locres back with CUE4Parse
var parsed = new FTextLocalizationResource(new FByteArchive("Game_Projection_pl-PL.locres", locres, new VersionContainer()));
int parsedEntries = parsed.Entries.Sum(n => n.Value.Count);
Console.WriteLine($"parsed namespaces: {parsed.Entries.Count}, parsed entries: {parsedEntries}");

int bad = 0, checkedRows = 0;
foreach (var ns in parsed.Entries)
{
    foreach (var kv in ns.Value)
    {
        checkedRows++;
        var expected = rows.First(r => r.Ns == ns.Key.Str && r.Key == kv.Key.Str);
        if (kv.Value.LocalizedString != expected.Nl) bad++;
    }
}
Console.WriteLine($"round-trip string check: {checkedRows} entries, mismatches={bad}");

// 4) verify: mount the produced pak with CUE4Parse's own pak reader and read the file back
var pakPath = Path.Combine(PakDir, "pakchunk100-Windows.pak");
var reader = new CUE4Parse.UE4.Pak.PakFileReader(pakPath, new VersionContainer());
reader.Mount(StringComparer.OrdinalIgnoreCase);
Console.WriteLine($"pak version: {reader.Info.Version}, encrypted index: {reader.Info.EncryptedIndex}");
Console.WriteLine($"index offset: {reader.Info.IndexOffset}, index size: {reader.Info.IndexSize}, methods: {string.Join(",", reader.Info.CompressionMethods)}");
Console.WriteLine($"entries mounted: {reader.Files.Count}");
foreach (var kv in reader.Files)
{
    byte[] back = kv.Value.Read();
    Console.WriteLine($"  entry: {kv.Key} ({back.Length} bytes) -> {(back.SequenceEqual(locres) ? "identical" : "DIFFERENT")}");
}
