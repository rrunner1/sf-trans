using System.Runtime.InteropServices;
using System.Text;

// Attempt: use the Oodle core DLL found on this machine to decode candidate blocks
// inside the game's Zen store (.utoc), looking for path strings.
public static class OodleProbe
{
    const string OodleDll = @"C:\Games\Mass Effect - LE\Game\ME2\Binaries\Win64\oo2core_8_win64.dll";

    [DllImport(OodleDll, CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    static extern int OodleLZ_Decompress(byte[] compBuffer, int compLen, byte[] decompBuffer, int decompLen,
        int fuzziness, int codec, int fuse, int phaseStart, int phaseEnd, int phaseMask,
        IntPtr basePtr, IntPtr dictionaryPtr, IntPtr scratchBuffer, IntPtr scratchSize,
        IntPtr spBase, IntPtr spLimit);

    public static void Run(string utocPath, int maxHits)
    {
        if (!File.Exists(OodleDll)) { Console.WriteLine("oodle dll not found"); return; }
        byte[] b = File.ReadAllBytes(utocPath);
        Console.WriteLine($"{Path.GetFileName(utocPath)}: {b.Length} bytes, probing with {Path.GetFileName(OodleDll)}");

        byte[] outBuf = new byte[262144];
        int hits = 0;
        // Try every plausible block start, with a range of declared output sizes.
        for (int i = 0; i < b.Length && hits < maxHits; i++)
        {
            foreach (int outLen in new[] { 16384, 8192, 4096, 1024, 256, 128 })
            {
                int r;
                try
                {
                    r = OodleLZ_Decompress(b, b.Length - i, outBuf, outLen, 0, 0, 0, 0, 0, 0,
                        IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
                }
                catch { continue; }
                if (r <= 0) continue;
                string s = Encoding.ASCII.GetString(outBuf, 0, r);
                int printable = s.Count(c => c >= 32 && c <= 126);
                if (printable > r * 0.6 && s.Contains("Content") || (printable > r * 0.8 && r > 64))
                {
                    hits++;
                    Console.WriteLine($"  decoded at {i} -> {r} bytes: {s.Substring(0, Math.Min(200, r))}");
                    break;
                }
            }
        }
        Console.WriteLine($"oodle blocks decoded: {hits}");
    }
}
