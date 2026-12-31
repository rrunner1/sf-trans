// Probe: locres + legacy pak binary layout via reflection on CUE4Parse.dll.
using System.Reflection;

public static class Probe
{
    static readonly string[] Targets =
    {
        "FEntry",
        "FTextKey",
        "FTextLocalizationResourceString",
        "FPakInfo",
        "FPakEntry",
        "FGuid",
        "ELocResVersion"
    };

    public static void Run()
    {
        var asm = Assembly.LoadFrom(AppContext.BaseDirectory + "CUE4Parse.dll");
        Type[] types;
        try { types = asm.GetTypes(); }
        catch (ReflectionTypeLoadException e) { types = e.Types.Where(t => t != null).ToArray()!; }

        foreach (var name in Targets)
        {
            var t = types.FirstOrDefault(x => x!.Name == name);
            Console.WriteLine($"\n=== {name} ===");
            if (t == null) { Console.WriteLine("  (not found)"); continue; }
            if (t.IsEnum)
            {
                foreach (var v in Enum.GetValues(t))
                    Console.WriteLine($"  {v} = {Convert.ChangeType(v, Enum.GetUnderlyingType(t))}");
                continue;
            }
            foreach (var f in t.GetFields(BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance))
                Console.WriteLine($"  field: {f.Name} : {f.FieldType.Name}");
            foreach (var m in t.GetMethods(BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance | BindingFlags.Static)
                         .Where(m => !m.Name.StartsWith("get_") && !m.Name.StartsWith("set_")))
                Console.WriteLine($"  method: {m.Name}({string.Join(", ", m.GetParameters().Select(p => p.ParameterType.Name))})");
        }
    }
}
