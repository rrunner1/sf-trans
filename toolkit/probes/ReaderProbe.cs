using System.Reflection;

// Finds the pak file reader type in the referenced CUE4Parse assembly.
public static class ReaderProbe
{
    public static void Run()
    {
        var asm = typeof(CUE4Parse.UE4.Objects.Core.i18N.FTextKey).Assembly;
        Type[] types;
        try { types = asm.GetTypes(); }
        catch (ReflectionTypeLoadException e) { types = e.Types.Where(t => t != null).ToArray(); }

        Console.WriteLine($"assembly: {asm.GetName().Name}, types: {types.Length}");
        foreach (var t in types.Where(t => t.Name.Contains("FileReader") || t.Name.Contains("VfsFile")))
            Console.WriteLine($"  {t.FullName}");

        var pr = types.FirstOrDefault(t => t.Name == "PakFileReader");
        if (pr == null) { Console.WriteLine("PakFileReader type not found"); return; }
        Console.WriteLine($"ctor: {pr.FullName}");
        foreach (var c in pr.GetConstructors())
            Console.WriteLine($"  ({string.Join(", ", c.GetParameters().Select(p => p.ParameterType.Name + " " + p.Name))})");
    }
}
