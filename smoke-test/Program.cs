// Smoke tests for both built assets of GHL.NET:
//  1. the net11.0 asset (via project reference),
//  2. the netstandard2.0 asset (loaded from bin\Debug\netstandard2.0).
// Every concrete client must derive from HighLevelClientBase (by full name —
// the two assets are separate type universes) and instantiate with the
// expected base URL. A DTO serialization round-trip proves the JSON
// attribute wiring (System.Text.Json) actually maps wire names.
using System;
using System.Reflection;

// smoke-test/bin/<tfm>/ -> repo root is four levels up.
var repoRoot = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", ".."));
var ns20Dir = new[] { "Debug", "Release" }
    .Select(c => Path.Combine(repoRoot, "bin", c, "netstandard2.0"))
    .FirstOrDefault(d => File.Exists(Path.Combine(d, "GHL.NET.dll")));
var ns20Dll = ns20Dir == null ? null : Path.Combine(ns20Dir, "GHL.NET.dll");
var allOk = true;

if (ns20Dll == null)
{
    Console.WriteLine($"SKIP netstandard2.0 asset: {ns20Dll} not found (build it first)");
}
else
{
    // Resolve the ns2.0 asset's dependencies (System.Text.Json) from its own folder.
    AppDomain.CurrentDomain.AssemblyResolve += ResolveFromNs20Dir;
    var ns20 = Assembly.LoadFrom(ns20Dll);
    CheckAsset("netstandard2.0", ns20);
    CheckSerialization("netstandard2.0", ns20);
    AppDomain.CurrentDomain.AssemblyResolve -= ResolveFromNs20Dir;
}

CheckAsset("net11.0", typeof(GHL.NET.HighLevelClientBase).Assembly);
CheckSerialization("net11.0", typeof(GHL.NET.HighLevelClientBase).Assembly);
Console.WriteLine(allOk ? "ALL-ASSETS-OK" : "FAILURES");
return allOk ? 0 : 1;

System.Reflection.Assembly? ResolveFromNs20Dir(object? sender, System.ResolveEventArgs e)
{
    var candidate = Path.Combine(ns20Dir, new AssemblyName(e.Name).Name + ".dll");
    return File.Exists(candidate) ? Assembly.LoadFrom(candidate) : null;
}

void CheckSerialization(string label, Assembly asm)
{
    var nameAttr = typeof(System.Text.Json.Serialization.JsonPropertyNameAttribute);
    var dto = asm.GetTypes().FirstOrDefault(t =>
        t.IsClass && t.IsPublic && t.Namespace?.StartsWith("GHL.NET.") == true
        && t.GetConstructor(Type.EmptyTypes) != null
        && t.GetProperties().Count(p => p.GetCustomAttributes(nameAttr, true).Any()) >= 2);
    if (dto == null) { Console.WriteLine($"  SERIALIZE {label}: no DTO found"); allOk = false; return; }

    try
    {
    var inst = Activator.CreateInstance(dto)!;
    var props = dto.GetProperties();
    foreach (var p in props)
    {
        if (p.PropertyType == typeof(string) && p.CanWrite) p.SetValue(inst, "rt-" + p.Name);
        else if (p.PropertyType.IsEnum && p.CanWrite) p.SetValue(inst, Enum.GetValues(p.PropertyType).GetValue(0));
    }
    var opts = new System.Text.Json.JsonSerializerOptions();
    opts.Converters.Add(new System.Text.Json.Serialization.JsonStringEnumConverter());
    var json = System.Text.Json.JsonSerializer.Serialize(inst, opts);
    var back = System.Text.Json.JsonSerializer.Deserialize(json, dto, opts);

    var stringProps = props.Where(p => p.PropertyType == typeof(string)).ToList();
    var roundtrip = stringProps.All(p => Equals(p.GetValue(inst), p.GetValue(back)));
    var wireNames = props
        .Select(p => p.GetCustomAttributes(nameAttr, true).FirstOrDefault() as System.Text.Json.Serialization.JsonPropertyNameAttribute)
        .Where(a => a != null)
        .All(a => json.Contains("\"" + a!.Name + "\""));
    Console.WriteLine($"  SERIALIZE {label}: {dto.Name} roundtrip={(roundtrip ? "OK" : "MISMATCH")} wireNames={(wireNames ? "OK" : "MISSING")} json={json[..Math.Min(100, json.Length)]}");
    if (!roundtrip || !wireNames) allOk = false;
    }
    catch (Exception ex)
    {
        Console.WriteLine($"  SERIALIZE {label}: EXCEPTION on {dto.Name}: {ex.GetType().Name}: {ex.Message}");
        allOk = false;
    }
}

void CheckAsset(string label, Assembly asm)
{
    var types = asm.GetTypes();
    var clients = types.Where(t => t.IsClass && !t.IsAbstract && t.Name.EndsWith("Client")).ToList();
    var bad = clients.Where(c => c.BaseType?.FullName != "GHL.NET.HighLevelClientBase").ToList();
    Console.WriteLine($"{label}: types={types.Length} concreteClientTypes={clients.Count} wrongBase={bad.Count}");
    foreach (var b in bad.Take(5)) { Console.WriteLine($"  BAD: {b.FullName} base={b.BaseType?.FullName}"); allOk = false; }

    foreach (var name in new[] { "AdManagerClient", "AgentStudioClient", "WalletClient" })
    {
        var t = types.FirstOrDefault(x => x.Name == name);
        if (t == null) { Console.WriteLine($"  MISSING: {name}"); allOk = false; continue; }
        using var http = new HttpClient();
        var inst = Activator.CreateInstance(t, http);
        var baseUrl = (string?)t.GetProperty("BaseUrl")?.GetValue(inst);
        if (baseUrl != "https://services.leadconnectorhq.com/")
        {
            Console.WriteLine($"  BAD BaseUrl on {name}: {baseUrl}");
            allOk = false;
        }
        else Console.WriteLine($"  {name}: OK (BaseUrl={baseUrl})");
    }
}