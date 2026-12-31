using System.IO.Compression;
using System.Text;

// Probe: is the Zen store index stored with zlib (deflate) blocks?
// Tries raw-inflate at every zlib-header candidate and prints anything readable.
public static class ZenProbe
{
    public static void Run(string path, int maxHits)
    {
        byte[] b = File.ReadAllBytes(path);
        Console.WriteLine($"{Path.GetFileName(path)}: {b.Length} bytes");
        int hits = 0;
        for (int i = 0; i < b.Length - 2 && hits < maxHits; i++)
        {
            if (b[i] != 0x78) continue;
            int flg = b[i + 1];
            if (flg != 0x01 && flg != 0x9C && flg != 0xDA) continue;
            if ((b[i] * 256 + flg) % 31 != 0) continue;   // zlib header checksum

            using var ms = new MemoryStream(b, i + 2, b.Length - i - 2);
            using var d = new DeflateStream(ms, CompressionMode.Decompress);
            var outMs = new MemoryStream();
            byte[] buf = new byte[8192];
            int n = d.Read(buf, 0, buf.Length);
            if (n <= 0) continue;
            outMs.Write(buf, 0, n);
            string s = Encoding.ASCII.GetString(outMs.ToArray());
            int printable = s.Count(c => c >= 32 && c <= 126);
            if (printable > n * 0.6)
            {
                hits++;
                Console.WriteLine($"  inflate ok at {i}: {n} bytes, readable: {s.Substring(0, Math.Min(120, n))}");
            }
        }
        Console.WriteLine($"zlib blocks decoded: {hits}");
    }

    // Raw-deflate variant (Zen blocks may have no zlib header): scan every offset.
    public static void RunRaw(string path, int maxHits)
    {
        byte[] b = File.ReadAllBytes(path);
        Console.WriteLine($"{Path.GetFileName(path)}: {b.Length} bytes (raw-deflate scan)");
        int hits = 0;
        for (int i = 0; i < b.Length && hits < maxHits; i++)
        {
            try
            {
                using var ms = new MemoryStream(b, i, b.Length - i);
                using var d = new DeflateStream(ms, CompressionMode.Decompress);
                byte[] buf = new byte[4096];
                int n = d.Read(buf, 0, buf.Length);
                if (n < 40) continue;
                string s = Encoding.ASCII.GetString(buf, 0, n);
                int printable = s.Count(c => c >= 32 && c <= 126);
                if (printable > n * 0.7)
                {
                    hits++;
                    Console.WriteLine($"  raw inflate ok at {i}: {n} bytes -> {s.Substring(0, Math.Min(160, n))}");
                }
            }
            catch { }
        }
        Console.WriteLine($"raw-deflate blocks decoded: {hits}");
    }
}
