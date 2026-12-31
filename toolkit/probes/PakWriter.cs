// Minimal legacy pak (.pak) writer - version 8 footer, uncompressed entries, unencrypted index.
// Version 8 (< PathHashIndex = 10) makes CUE4Parse use the legacy index reader, which stores the
// mount point + file count + path strings, so no path hash / directory index tables are needed.
using System.Security.Cryptography;

public static class PakWriter
{
    const uint Magic = 0x5A6F12E1;               // PAK_FILE_MAGIC
    const int MethodNameLen = 32;
    const int Version = 8;                       // PakFile_Version_FNameBasedCompressionMethod (UE4.23 layout)
    const int EntryDataSize = 53;                // 3 longs + 2 ints + 1 byte + 20-byte hash
    static readonly string[] MethodNames = { "None", "Zlib", "Gzip", "Oodle", "LZ4" }; // 5 slots -> 213-byte footer

    public record Entry(string Path, byte[] Data);

    public static byte[] Build(IReadOnlyList<Entry> files, string mountPoint = "")
    {
        // 1) data section: FPakEntry header + content
        var data = new MemoryStream();
        using (var w = new BinaryWriter(data, new System.Text.UTF8Encoding(false), true))
        {
            for (int i = 0; i < files.Count; i++)
            {
                long entryStart = data.Position;
                WriteEntryHeader(w, entryStart, files[i].Data);   // Offset points at the entry header; data follows it
                if (data.Position != entryStart + EntryDataSize)
                    throw new Exception($"entry header size mismatch ({data.Position} != {entryStart + EntryDataSize})");
                w.Write(files[i].Data);
            }
        }

        // 2) index section: mount point, file count, then path + entry header per file
        var index = new MemoryStream();
        using (var w = new BinaryWriter(index, new System.Text.UTF8Encoding(false), true))
        {
            WriteFString(w, mountPoint);          // mount point
            w.Write(files.Count);             // file count
            for (int i = 0; i < files.Count; i++)
            {
                long entryStart = 0;
                for (int j = 0; j < i; j++) entryStart += EntryDataSize + files[j].Data.Length;
                WriteFString(w, files[i].Path);
                WriteEntryHeader(w, entryStart, files[i].Data);
            }
        }

        // 3) footer, read from the end: guid, encryptedIndex, magic, version, indexOffset, indexSize, hash, method names
        using var outMs = new MemoryStream();
        using (var w = new BinaryWriter(outMs, new System.Text.UTF8Encoding(false), true))
        {
            outMs.Write(data.ToArray(), 0, (int)data.Length);
            outMs.Write(index.ToArray(), 0, (int)index.Length);

            w.Write(new byte[16]);                     // EncryptionKeyGuid (zero = invalid)
            w.Write((byte)0);                          // EncryptedIndex = false
            w.Write(Magic);
            w.Write(Version);
            w.Write(data.Length);                      // IndexOffset
            w.Write(index.Length);                     // IndexSize
            w.Write(SHA1.HashData(index.ToArray()));   // IndexHash
            foreach (var n in MethodNames)
                for (int i = 0; i < MethodNameLen; i++)
                    w.Write(i < n.Length ? (byte)n[i] : (byte)0);
        }
        return outMs.ToArray();
    }

    // CUE4Parse read order for a pak entry: offset, compressed size, uncompressed size,
    // compression method index (int32 in the UE4.23 layout), SHA1 hash, flags, block size.
    // The block-count int is only read when the entry is compressed, so an uncompressed
    // entry header is 53 bytes (which is what CUE4Parse's StructSize reports).
    static void WriteEntryHeader(BinaryWriter w, long contentOffset, byte[] content)
    {
        w.Write(contentOffset);
        w.Write((long)content.Length);           // CompressedSize (method None -> same as uncompressed)
        w.Write((long)content.Length);           // UncompressedSize
        w.Write(0);                              // compression method index = None
        w.Write(SHA1.HashData(content));         // FSHAHash (20)
        w.Write((byte)0);                        // Flags
        w.Write(0u);                             // CompressionBlockSize
    }

    static void WriteFString(BinaryWriter w, string s)
    {
        if (s.Length == 0) { w.Write(0); return; }
        w.Write(-(s.Length + 1));                // negative length = UTF-16
        foreach (char c in s) w.Write((ushort)c);
        w.Write((ushort)0);
    }
}
