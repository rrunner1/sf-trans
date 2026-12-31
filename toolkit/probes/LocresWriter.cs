// Writes a UE .locres from (namespace, key, value) rows so it can replace a language slot.
// Layout verified against CUE4Parse source (UE4/Localization/FTextLocalizationResource.cs,
// Objects/Core/i18N/FTextKey.cs, FTextLocalizationResourceString.cs, FEntry.cs).
using System.Text;

public static class LocresWriter
{
    // FTextLocalizationResource magic GUID, four little-endian u32.
    static readonly uint[] Magic = { 0x7574140Eu, 0xFC034A67u, 0x9D90154Au, 0x1B7F37C3u };

    public record Row(string Namespace, string Key, string Value, string Source);

    public static byte[] Build(IReadOnlyList<Row> rows, byte version, bool cityHash)
    {
        var namespaces = new List<string>();
        var byNs = new Dictionary<string, List<Row>>();
        foreach (var r in rows)
        {
            if (!byNs.TryGetValue(r.Namespace, out var list))
            {
                byNs[r.Namespace] = list = new List<Row>();
                namespaces.Add(r.Namespace);
            }
            list.Add(r);
        }

        // Shared string array: identical translations stored once, referenced by index.
        var stringIndex = new Dictionary<string, int>();
        var strings = new List<string>();
        foreach (var r in rows)
        {
            if (!stringIndex.ContainsKey(r.Value))
            {
                stringIndex[r.Value] = strings.Count;
                strings.Add(r.Value);
            }
        }
        var refCount = new int[strings.Count];
        foreach (var r in rows) refCount[stringIndex[r.Value]]++;

        int FsSize(string s) => s.Length == 0 ? 4 : 4 + 2 * (s.Length + 1);   // i32 len + UTF-16 bytes
        int hashSize = version >= 2 ? 4 : 0;

        long tableSize = 4;                                  // namespace count
        foreach (var ns in namespaces)
        {
            tableSize += hashSize + FsSize(ns) + 4;          // hash + namespace + key count
            foreach (var r in byNs[ns])
            {
                tableSize += hashSize + FsSize(r.Key) + 4;   // key hash + key + source hash
                tableSize += version >= 1 ? 4 : FsSize(r.Value);
            }
        }
        long arrayOffset = 16 + 1 + 8 + (version >= 2 ? 4 : 0) + tableSize;
        long arraySize = 4;
        foreach (var s in strings) arraySize += FsSize(s) + (version >= 2 ? 4 : 0);

        using var ms = new MemoryStream();
        using var w = new BinaryWriter(ms, new UTF8Encoding(false), true);

        uint Hash(string s) => cityHash
            ? (uint)(CityHash.Utf16(s) & 0xFFFFFFFFu)
            : Crc32(s);

        for (var i = 0; i < 4; i++) w.Write(Magic[i]);
        w.Write(version);
        w.Write(arrayOffset);
        if (version >= 2) w.Write(rows.Count);
        w.Write(namespaces.Count);

        foreach (var ns in namespaces)
        {
            if (version >= 2) w.Write(Hash(ns));
            WriteFString(w, ns);
            w.Write(byNs[ns].Count);
            foreach (var r in byNs[ns])
            {
                if (version >= 2) w.Write(Hash(r.Key));
                WriteFString(w, r.Key);
                w.Write(Hash(r.Source));
                if (version >= 1) w.Write(stringIndex[r.Value]);
                else WriteFString(w, r.Value);
            }
        }

        w.Write(strings.Count);
        for (int i = 0; i < strings.Count; i++)
        {
            WriteFString(w, strings[i]);
            if (version >= 2) w.Write(refCount[i]);
        }
        return ms.ToArray();
    }

    static void WriteFString(BinaryWriter w, string s)
    {
        if (s.Length == 0) { w.Write(0); return; }
        w.Write(-(s.Length + 1));                    // negative length = UTF-16
        foreach (char c in s) w.Write((ushort)c);
        w.Write((ushort)0);
    }

    static uint Crc32(string s)
    {
        uint crc = 0xFFFFFFFFu;
        foreach (byte b in new UTF8Encoding(false).GetBytes(s))
        {
            crc ^= b;
            for (int i = 0; i < 8; i++)
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320u : crc >> 1;
        }
        return ~crc;
    }

    static void SelfTest()
    {
        uint crc = Crc32("123456789");
        Console.WriteLine($"crc32 self-test: {crc:X8} (expected CBF43926) -> {(crc == 0xCBF43926 ? "ok" : "FAIL")}");
        Console.WriteLine($"cityhash64(\"\") = {CityHash.Utf16(""):X16} (expected BF480DECB0F2C9F1?) - reference check only");
    }
}

// CityHash v1.0.3 (reference port, MIT) - UE's FCityHash64 basis. Hashes UTF-16 bytes, as UE does.
static class CityHash
{
    const ulong K0 = 0xc3a5c85c97cb3127, K1 = 0xb492b66fbe98f273, K2 = 0x9ae16a3b2f90404f, K3 = 0xc949d7c7509e6557;

    public static ulong Utf16(string s)
    {
        var b = new byte[s.Length * 2];
        for (int i = 0; i < s.Length; i++)
        {
            b[i * 2] = (byte)(s[i] & 0xFF);
            b[i * 2 + 1] = (byte)(s[i] >> 8);
        }
        return Hash(b);
    }

    static ulong Hash128To64(ulong lo, ulong hi)
    {
        const ulong kMul = 0x9ddfea08eb382d69;
        ulong a = (lo ^ hi) * kMul; a ^= a >> 47;
        ulong b = (hi ^ a) * kMul; b ^= b >> 47;
        return b * kMul;
    }

    static ulong HashLen16(ulong u, ulong v) => Hash128To64(u, v);
    static ulong Rotate(ulong v, int s) => s == 0 ? v : (v >> s) | (v << (64 - s));
    static ulong RotateAtLeast1(ulong v, int s) => (v >> s) | (v << (64 - s));
    static ulong ShiftMix(ulong v) => v ^ (v >> 47);
    static ulong F64(byte[] p, int i) => BitConverter.ToUInt64(p, i);
    static uint F32(byte[] p, int i) => BitConverter.ToUInt32(p, i);

    static ulong HashLen0To16(byte[] s, int off)
    {
        int len = s.Length - off;
        if (len > 8)
        {
            ulong a = F64(s, off), b = F64(s, off + len - 8);
            return HashLen16(a, RotateAtLeast1(b + (ulong)len, len)) ^ b;
        }
        if (len >= 4)
        {
            ulong a = F32(s, off);
            return HashLen16((uint)len + (a << 3), F32(s, off + len - 4));
        }
        if (len > 0)
        {
            uint a = s[off], b = s[off + (len >> 1)], c = s[off + len - 1];
            uint y = a + (b << 8), z = (uint)len + (c << 2);
            return ShiftMix(y * K2 ^ z * K3) * K2;
        }
        return K2;
    }

    static ulong HashLen17To32(byte[] s)
    {
        uint len = (uint)s.Length;
        ulong a = F64(s, 0) * K1, b = F64(s, 8), c = F64(s, (int)len - 8) * K2, d = F64(s, (int)len - 16) * K0;
        return HashLen16(Rotate(a - b, 43) + Rotate(c, 30) + d,
                         a + Rotate(b ^ K3, 20) - c + len);
    }

    static (ulong, ulong) WeakHashLen32(ulong w, ulong x, ulong y, ulong z, ulong a, ulong b)
    {
        a += w;
        b = Rotate(b + a + z, 21);
        ulong c = a;
        a += x; a += y;
        b += Rotate(a, 44);
        return (a + z, b + c);
    }

    static (ulong, ulong) WeakHashLen32(byte[] s, int off, ulong a, ulong b)
        => WeakHashLen32(F64(s, off), F64(s, off + 8), F64(s, off + 16), F64(s, off + 24), a, b);

    static ulong HashLen33To64(byte[] s)
    {
        uint len = (uint)s.Length;
        ulong z = F64(s, 24);
        ulong a = F64(s, 0) + ((ulong)len + F64(s, (int)len - 16)) * K0;
        ulong b = Rotate(a + z, 52), c = Rotate(a, 37);
        a += F64(s, 8); c += Rotate(a, 7); a += F64(s, 16);
        ulong vf = a + z, vs = b + Rotate(a, 31) + c;
        a = F64(s, 16) + F64(s, (int)len - 32);
        z = F64(s, (int)len - 8);
        b = Rotate(a + z, 52); c = Rotate(a, 37);
        a += F64(s, (int)len - 24); c += Rotate(a, 7); a += F64(s, (int)len - 16);
        ulong wf = a + z, ws = b + Rotate(a, 31) + c;
        ulong r = ShiftMix((vf + ws) * K2 + (wf + vs) * K0);
        return ShiftMix(r * K0 + vs) * K2;
    }

    public static ulong Hash(byte[] s)
    {
        int len = s.Length;
        if (len <= 32) return len <= 16 ? HashLen0To16(s, 0) : HashLen17To32(s);
        if (len <= 64) return HashLen33To64(s);

        ulong x = F64(s, len - 40);
        ulong y = F64(s, len - 16) + F64(s, len - 56);
        ulong z = HashLen16(F64(s, len - 48) + (ulong)len, F64(s, len - 24));
        var v = WeakHashLen32(s, len - 64, (ulong)len, z);
        var w = WeakHashLen32(s, len - 32, y + K1, x);
        x = x * K1 + F64(s, 0);

        len = (s.Length - 1) & ~63;
        int off = 0;
        do
        {
            x = Rotate(x + y + v.Item1 + F64(s, off + 8), 37) * K1;
            y = Rotate(y + v.Item2 + F64(s, off + 48), 42) * K1;
            x ^= w.Item2;
            y += v.Item1 + F64(s, off + 40);
            z = Rotate(z + w.Item1, 33) * K1;
            v = WeakHashLen32(s, off, v.Item2 * K1, x + w.Item1);
            w = WeakHashLen32(s, off + 32, z + w.Item2, y + F64(s, off + 16));
            (z, x) = (x, z);
            off += 64;
            len -= 64;
        } while (len != 0);
        return HashLen16(HashLen16(v.Item1, w.Item1) + ShiftMix(y) * K1 + z,
                         HashLen16(v.Item2, w.Item2) + x);
    }
}
